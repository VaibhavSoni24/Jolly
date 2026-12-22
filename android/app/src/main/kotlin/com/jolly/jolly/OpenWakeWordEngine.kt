package com.jolly.jolly

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.util.Log
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.nio.FloatBuffer
import kotlin.math.sqrt

/**
 * On-device openWakeWord ONNX Runtime pipeline for "Hey Jolly":
 * 16kHz PCM -> melspectrogram.onnx -> embedding_model.onnx ->
 *   1) custom hey_jolly.onnx (if present), OR
 *   2) enrolled "Hey Jolly" 16x96 speech-embedding cosine matcher (works on any accent).
 */
class OpenWakeWordEngine(private val context: Context) {

    private var env: OrtEnvironment? = null
    private var melSession: OrtSession? = null
    private var embSession: OrtSession? = null
    private var wakeSession: OrtSession? = null

    private val melBuffer = ArrayList<FloatArray>()
    private val embBuffer = ArrayList<FloatArray>()
    private var enrolledTemplate: FloatArray? = null
    private var consecutiveHits = 0
    private var lastTriggerMs = 0L
    private var ready = false

    fun init(): Boolean {
        return try {
            val modelsDir = File(context.filesDir, "models")
            if (!modelsDir.exists()) modelsDir.mkdirs()

            copyAssetIfNeeded("flutter_assets/assets/models/melspectrogram.onnx", File(modelsDir, "melspectrogram.onnx"))
            copyAssetIfNeeded("flutter_assets/assets/models/embedding_model.onnx", File(modelsDir, "embedding_model.onnx"))

            val customWakeFile = File(modelsDir, "hey_jolly.onnx")
            copyAssetIfNeeded("flutter_assets/assets/models/hey_jolly.onnx", customWakeFile)

            val melFile = File(modelsDir, "melspectrogram.onnx")
            val embFile = File(modelsDir, "embedding_model.onnx")
            if (!melFile.exists() || !embFile.exists()) {
                Log.w("OpenWakeWord", "ONNX feature models not found in ${modelsDir.absolutePath}")
                ready = false
                return false
            }

            val ortEnv = OrtEnvironment.getEnvironment()
            env = ortEnv
            melSession = ortEnv.createSession(melFile.absolutePath, OrtSession.SessionOptions())
            embSession = ortEnv.createSession(embFile.absolutePath, OrtSession.SessionOptions())
            if (customWakeFile.exists() && customWakeFile.length() > 0) {
                wakeSession = ortEnv.createSession(customWakeFile.absolutePath, OrtSession.SessionOptions())
            }
            loadEnrolledTemplate(modelsDir)
            ready = true
            Log.i("OpenWakeWord", "ONNX openWakeWord initialized (customOnnx=${wakeSession != null}, enrolled=${enrolledTemplate != null})")
            true
        } catch (e: Exception) {
            Log.e("OpenWakeWord", "Failed to initialize ONNX wake word engine", e)
            ready = false
            false
        }
    }

    private fun loadEnrolledTemplate(modelsDir: File) {
        val f = File(modelsDir, "hey_jolly_embed.bin")
        if (!f.exists() || f.length() < 16 * 96 * 4) return
        try {
            DataInputStream(f.inputStream().buffered()).use { dis ->
                val arr = FloatArray(16 * 96)
                for (i in arr.indices) arr[i] = dis.readFloat()
                enrolledTemplate = arr
            }
        } catch (_: Exception) {}
    }

    /**
     * Enrolls a ~1.5-2.5s PCM recording of the user saying "Hey Jolly"
     * using openWakeWord's melspectrogram + embedding_model ONNX pipeline.
     */
    companion object {
        fun isEnrolled(context: Context): Boolean {
            val modelsDir = File(context.filesDir, "models")
            val customOnnx = File(modelsDir, "hey_jolly.onnx")
            val embedBin = File(modelsDir, "hey_jolly_embed.bin")
            return (customOnnx.exists() && customOnnx.length() > 0) ||
                (embedBin.exists() && embedBin.length() >= 16 * 96 * 4)
        }
    }

    fun enrollHeyJolly(samples: FloatArray): Boolean {
        if (!ready) return false
        val chunk = 1280
        // Trim leading and trailing silence so we only enroll active speech
        var firstSpeech = -1
        var lastSpeech = -1
        var idx = 0
        while (idx + chunk <= samples.size) {
            var sumSq = 0.0
            for (i in idx until idx + chunk) sumSq += samples[i] * samples[i]
            val rms = sqrt(sumSq / chunk).toFloat()
            if (rms >= 0.022f) {
                if (firstSpeech == -1) firstSpeech = idx
                lastSpeech = idx + chunk
            }
            idx += chunk
        }
        if (firstSpeech == -1 || lastSpeech <= firstSpeech) return false

        val pad = chunk * 2
        val start = maxOf(0, firstSpeech - pad)
        val end = minOf(samples.size, lastSpeech + pad)
        val trimmed = samples.copyOfRange(start, end)

        val tempMel = ArrayList<FloatArray>()
        val tempEmb = ArrayList<FloatArray>()
        var offset = 0
        while (offset + chunk <= trimmed.size) {
            val slice = trimmed.copyOfRange(offset, offset + chunk)
            val emb = computeEmbeddingStep(slice, tempMel)
            if (emb != null) {
                tempEmb.add(emb)
                while (tempEmb.size > 16) tempEmb.removeAt(0)
            }
            offset += chunk
        }
        if (tempEmb.size < 6) return false
        val baseLen = tempEmb.size
        while (tempEmb.size < 16) {
            tempEmb.add(tempEmb[tempEmb.size % baseLen])
        }

        val flat = FloatArray(16 * 96)
        for (i in 0 until 16) {
            System.arraycopy(tempEmb[i], 0, flat, i * 96, 96)
        }
        normalizeInPlace(flat)
        enrolledTemplate = flat

        val modelsDir = File(context.filesDir, "models")
        if (!modelsDir.exists()) modelsDir.mkdirs()
        DataOutputStream(File(modelsDir, "hey_jolly_embed.bin").outputStream().buffered()).use { dos ->
            for (v in flat) dos.writeFloat(v)
        }
        Log.i("OpenWakeWord", "Enrolled custom Hey Jolly embedding template!")
        return true
    }

    private fun copyAssetIfNeeded(assetPath: String, dest: File): Boolean {
        if (dest.exists() && dest.length() > 0) return true
        return try {
            context.assets.open(assetPath).use { input ->
                dest.outputStream().use { output ->
                    input.copyTo(output)
                }
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun computeEmbeddingStep(samples: FloatArray, melBuf: ArrayList<FloatArray>): FloatArray? {
        val ortEnv = env ?: return null
        val mSess = melSession ?: return null
        val eSess = embSession ?: return null

        val inputTensor = OnnxTensor.createTensor(
            ortEnv,
            FloatBuffer.wrap(samples),
            longArrayOf(1, samples.size.toLong())
        )
        val melRes = mSess.run(mapOf(mSess.inputNames.first() to inputTensor))
        inputTensor.close()

        val melOut = extractFlatFloats(melRes[0].value)
        melRes.close()

        for (i in melOut.indices) {
            melOut[i] = melOut[i] / 10.0f + 2.0f
        }

        val frameWidth = 32
        val numFrames = melOut.size / frameWidth
        for (f in 0 until numFrames) {
            melBuf.add(melOut.copyOfRange(f * frameWidth, (f + 1) * frameWidth))
        }
        while (melBuf.size > 76) melBuf.removeAt(0)
        if (melBuf.size < 76) return null

        val embInputFlat = FloatArray(76 * 32)
        for (i in 0 until 76) {
            System.arraycopy(melBuf[i], 0, embInputFlat, i * 32, 32)
        }
        val embTensor = OnnxTensor.createTensor(
            ortEnv,
            FloatBuffer.wrap(embInputFlat),
            longArrayOf(1, 76, 32, 1)
        )
        val embRes = eSess.run(mapOf(eSess.inputNames.first() to embTensor))
        embTensor.close()

        val embOut = extractFlatFloats(embRes[0].value)
        embRes.close()
        return if (embOut.size >= 96) embOut.copyOfRange(0, 96) else null
    }

    /**
     * Processes a 1280-sample (80ms @ 16kHz) float PCM chunk.
     * Returns true if "Hey Jolly" wake word is detected.
     */
    fun processChunk(samples: FloatArray, chunkRms: Float): Boolean {
        if (!ready) return false
        if (wakeSession == null && enrolledTemplate == null) return false

        return try {
            val embVec = computeEmbeddingStep(samples, melBuffer) ?: return false
            embBuffer.add(embVec)
            while (embBuffer.size > 16) embBuffer.removeAt(0)
            if (embBuffer.size < 16) return false

            val wakeInputFlat = FloatArray(16 * 96)
            for (i in 0 until 16) {
                System.arraycopy(embBuffer[i], 0, wakeInputFlat, i * 96, 96)
            }

            var matched = false
            val wSess = wakeSession
            if (wSess != null) {
                val wakeTensor = OnnxTensor.createTensor(
                    env!!,
                    FloatBuffer.wrap(wakeInputFlat),
                    longArrayOf(1, 16, 96)
                )
                val wakeRes = wSess.run(mapOf(wSess.inputNames.first() to wakeTensor))
                wakeTensor.close()
                val scoreArr = extractFlatFloats(wakeRes[0].value)
                wakeRes.close()
                if (scoreArr.isNotEmpty() && scoreArr[0] > 0.55f) {
                    matched = true
                }
            }

            val tmpl = enrolledTemplate
            if (!matched && tmpl != null && chunkRms >= 0.025f) {
                normalizeInPlace(wakeInputFlat)
                var dot = 0.0f
                for (i in wakeInputFlat.indices) {
                    dot += wakeInputFlat[i] * tmpl[i]
                }
                if (dot >= 0.89f) {
                    consecutiveHits++
                    if (consecutiveHits >= 2) matched = true
                } else {
                    consecutiveHits = 0
                }
            } else if (!matched) {
                consecutiveHits = 0
            }

            val now = System.currentTimeMillis()
            if (matched && (now - lastTriggerMs) > 2500L) {
                lastTriggerMs = now
                consecutiveHits = 0
                embBuffer.clear()
                true
            } else {
                false
            }
        } catch (e: Exception) {
            Log.w("OpenWakeWord", "Inference step error: ${e.message}")
            false
        }
    }

    private fun normalizeInPlace(arr: FloatArray) {
        var sumSq = 0.0
        for (v in arr) sumSq += v * v
        val norm = sqrt(sumSq).toFloat()
        if (norm > 1e-6f) {
            for (i in arr.indices) arr[i] /= norm
        }
    }

    private fun extractFlatFloats(value: Any?): FloatArray {
        val out = ArrayList<Float>()
        fun walk(v: Any?) {
            when (v) {
                is FloatArray -> for (x in v) out.add(x)
                is Array<*> -> for (item in v) walk(item)
                is Float -> out.add(v)
                is Double -> out.add(v.toFloat())
            }
        }
        walk(value)
        return out.toFloatArray()
    }

    fun close() {
        ready = false
        try { melSession?.close() } catch (_: Exception) {}
        try { embSession?.close() } catch (_: Exception) {}
        try { wakeSession?.close() } catch (_: Exception) {}
        melSession = null
        embSession = null
        wakeSession = null
        melBuffer.clear()
        embBuffer.clear()
    }
}
