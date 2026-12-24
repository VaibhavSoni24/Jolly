package com.jolly.jolly

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.util.Log
import java.io.File
import java.nio.FloatBuffer

/**
 * Lightweight on-device openWakeWord ONNX pipeline for "Hey Jolly":
 * 16kHz int16-scale PCM (with 480-sample overlap) -> melspectrogram.onnx -> embedding_model.onnx -> hey_jolly.onnx
 */
class OpenWakeWordEngine(private val context: Context) {

    companion object {
        fun isEnrolled(context: Context): Boolean {
            val customOnnx = File(File(context.filesDir, "models"), "hey_jolly.onnx")
            if (customOnnx.exists() && customOnnx.length() > 0) return true
            return try {
                context.assets.open("flutter_assets/assets/models/hey_jolly.onnx").use { true }
            } catch (_: Exception) {
                false
            }
        }
    }

    private var env: OrtEnvironment? = null
    private var melSession: OrtSession? = null
    private var embSession: OrtSession? = null
    private var wakeSession: OrtSession? = null

    private val melBuffer = ArrayList<FloatArray>()
    private val embBuffer = ArrayList<FloatArray>()
    private val prevTail = FloatArray(480)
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
            if (!melFile.exists() || !embFile.exists() || !customWakeFile.exists()) {
                ready = false
                return false
            }

            val ortEnv = OrtEnvironment.getEnvironment()
            env = ortEnv
            melSession = ortEnv.createSession(melFile.absolutePath, OrtSession.SessionOptions())
            embSession = ortEnv.createSession(embFile.absolutePath, OrtSession.SessionOptions())
            wakeSession = ortEnv.createSession(customWakeFile.absolutePath, OrtSession.SessionOptions())
            ready = true
            true
        } catch (e: Exception) {
            Log.e("OpenWakeWord", "Init failed", e)
            ready = false
            false
        }
    }

    private fun copyAssetIfNeeded(assetPath: String, dest: File): Boolean {
        if (dest.exists() && dest.length() > 0) return true
        return try {
            context.assets.open(assetPath).use { input ->
                dest.outputStream().use { output -> input.copyTo(output) }
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun computeEmbeddingStep(samples: FloatArray): FloatArray? {
        val ortEnv = env ?: return null
        val mSess = melSession ?: return null
        val eSess = embSession ?: return null

        val melInputSamples = if (samples.size == 1280) {
            val combined = FloatArray(480 + 1280)
            System.arraycopy(prevTail, 0, combined, 0, 480)
            System.arraycopy(samples, 0, combined, 480, 1280)
            System.arraycopy(samples, 1280 - 480, prevTail, 0, 480)
            combined
        } else {
            samples
        }

        val inputTensor = OnnxTensor.createTensor(ortEnv, FloatBuffer.wrap(melInputSamples), longArrayOf(1, melInputSamples.size.toLong()))
        val melRes = mSess.run(mapOf(mSess.inputNames.first() to inputTensor))
        inputTensor.close()

        val melOut = extractFlatFloats(melRes[0].value)
        melRes.close()
        for (i in melOut.indices) melOut[i] = melOut[i] / 10.0f + 2.0f

        val numFrames = melOut.size / 32
        for (f in 0 until numFrames) melBuffer.add(melOut.copyOfRange(f * 32, (f + 1) * 32))
        while (melBuffer.size > 76) melBuffer.removeAt(0)
        if (melBuffer.size < 76) return null

        val embInputFlat = FloatArray(76 * 32)
        for (i in 0 until 76) System.arraycopy(melBuffer[i], 0, embInputFlat, i * 32, 32)
        val embTensor = OnnxTensor.createTensor(ortEnv, FloatBuffer.wrap(embInputFlat), longArrayOf(1, 76, 32, 1))
        val embRes = eSess.run(mapOf(eSess.inputNames.first() to embTensor))
        embTensor.close()

        val embOut = extractFlatFloats(embRes[0].value)
        embRes.close()
        return if (embOut.size >= 96) embOut.copyOfRange(0, 96) else null
    }

    fun processChunk(samples: FloatArray, chunkRms: Float): Boolean {
        if (!ready || wakeSession == null) return false

        return try {
            val embVec = computeEmbeddingStep(samples) ?: return false
            embBuffer.add(embVec)
            while (embBuffer.size > 16) embBuffer.removeAt(0)
            if (embBuffer.size < 16) return false

            val wakeInputFlat = FloatArray(16 * 96)
            for (i in 0 until 16) System.arraycopy(embBuffer[i], 0, wakeInputFlat, i * 96, 96)

            var matched = false
            val wSess = wakeSession!!
            if (chunkRms >= 0.012f) {
                val wakeTensor = OnnxTensor.createTensor(env!!, FloatBuffer.wrap(wakeInputFlat), longArrayOf(1, 16, 96))
                val wakeRes = wSess.run(mapOf(wSess.inputNames.first() to wakeTensor))
                wakeTensor.close()
                val scoreArr = extractFlatFloats(wakeRes[0].value)
                wakeRes.close()
                val sc = if (scoreArr.isNotEmpty()) scoreArr[0] else 0f
                if (sc > 0.05f) {
                    Log.d("OpenWakeWord", "hey_jolly score=$sc rms=$chunkRms")
                }
                if (sc > 0.40f) matched = true
            }

            val now = System.currentTimeMillis()
            if (matched && (now - lastTriggerMs) > 2500L) {
                lastTriggerMs = now
                embBuffer.clear()
                true
            } else {
                false
            }
        } catch (_: Exception) {
            false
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
