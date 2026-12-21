package com.jolly.jolly

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.util.Log
import java.io.File
import java.nio.FloatBuffer
import kotlin.math.min

/**
 * Lightweight on-device openWakeWord ONNX Runtime pipeline:
 * 16kHz PCM -> melspectrogram.onnx -> embedding_model.onnx -> hey_jolly.onnx
 */
class OpenWakeWordEngine(private val context: Context) {

    private var env: OrtEnvironment? = null
    private var melSession: OrtSession? = null
    private var embSession: OrtSession? = null
    private var wakeSession: OrtSession? = null

    private val melBuffer = ArrayList<FloatArray>()
    private val embBuffer = ArrayList<FloatArray>()
    private var lastTriggerMs = 0L
    private var ready = false

    fun init(): Boolean {
        return try {
            val modelsDir = File(context.filesDir, "models")
            if (!modelsDir.exists()) modelsDir.mkdirs()

            copyAssetIfNeeded("flutter_assets/assets/models/melspectrogram.onnx", File(modelsDir, "melspectrogram.onnx"))
            copyAssetIfNeeded("flutter_assets/assets/models/embedding_model.onnx", File(modelsDir, "embedding_model.onnx"))

            val wakeFile = File(modelsDir, "hey_jolly.onnx")
            if (!copyAssetIfNeeded("flutter_assets/assets/models/hey_jolly.onnx", wakeFile)) {
                copyAssetIfNeeded("flutter_assets/assets/models/hey_jarvis_v0.1.onnx", wakeFile)
            }

            val melFile = File(modelsDir, "melspectrogram.onnx")
            val embFile = File(modelsDir, "embedding_model.onnx")
            if (!melFile.exists() || !embFile.exists() || !wakeFile.exists()) {
                Log.w("OpenWakeWord", "ONNX models not yet present in ${modelsDir.absolutePath}")
                ready = false
                return false
            }

            val ortEnv = OrtEnvironment.getEnvironment()
            env = ortEnv
            melSession = ortEnv.createSession(melFile.absolutePath, OrtSession.SessionOptions())
            embSession = ortEnv.createSession(embFile.absolutePath, OrtSession.SessionOptions())
            wakeSession = ortEnv.createSession(wakeFile.absolutePath, OrtSession.SessionOptions())
            ready = true
            Log.i("OpenWakeWord", "ONNX openWakeWord pipeline initialized")
            true
        } catch (e: Exception) {
            Log.e("OpenWakeWord", "Failed to initialize ONNX wake word engine", e)
            ready = false
            false
        }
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

    /**
     * Processes a 1280-sample (80ms @ 16kHz) float PCM chunk.
     * Returns true if "Hey Jolly" wake word is detected.
     */
    fun processChunk(samples: FloatArray): Boolean {
        if (!ready || env == null || melSession == null || embSession == null || wakeSession == null) {
            return false
        }
        return try {
            val ortEnv = env!!
            val inputTensor = OnnxTensor.createTensor(
                ortEnv,
                FloatBuffer.wrap(samples),
                longArrayOf(1, samples.size.toLong())
            )
            val melInputName = melSession!!.inputNames.first()
            val melRes = melSession!!.run(mapOf(melInputName to inputTensor))
            inputTensor.close()

            val melOut = extractFlatFloats(melRes[0].value)
            melRes.close()

            // Transform mel output: x / 10 + 2 (openWakeWord standard normalization)
            for (i in melOut.indices) {
                melOut[i] = melOut[i] / 10.0f + 2.0f
            }

            // Accumulate 32-bin frames into 76-frame window for embedding_model
            val frameWidth = 32
            val numFrames = melOut.size / frameWidth
            for (f in 0 until numFrames) {
                val slice = melOut.copyOfRange(f * frameWidth, (f + 1) * frameWidth)
                melBuffer.add(slice)
            }
            while (melBuffer.size > 76) {
                melBuffer.removeAt(0)
            }
            if (melBuffer.size < 76) return false

            val embInputFlat = FloatArray(76 * 32)
            for (i in 0 until 76) {
                System.arraycopy(melBuffer[i], 0, embInputFlat, i * 32, 32)
            }
            val embTensor = OnnxTensor.createTensor(
                ortEnv,
                FloatBuffer.wrap(embInputFlat),
                longArrayOf(1, 76, 32, 1)
            )
            val embInputName = embSession!!.inputNames.first()
            val embRes = embSession!!.run(mapOf(embInputName to embTensor))
            embTensor.close()

            val embOut = extractFlatFloats(embRes[0].value)
            embRes.close()

            val embVec = if (embOut.size >= 96) embOut.copyOfRange(0, 96) else return false
            embBuffer.add(embVec)
            while (embBuffer.size > 16) {
                embBuffer.removeAt(0)
            }
            if (embBuffer.size < 16) return false

            val wakeInputFlat = FloatArray(16 * 96)
            for (i in 0 until 16) {
                System.arraycopy(embBuffer[i], 0, wakeInputFlat, i * 96, 96)
            }
            val wakeTensor = OnnxTensor.createTensor(
                ortEnv,
                FloatBuffer.wrap(wakeInputFlat),
                longArrayOf(1, 16, 96)
            )
            val wakeInputName = wakeSession!!.inputNames.first()
            val wakeRes = wakeSession!!.run(mapOf(wakeInputName to wakeTensor))
            wakeTensor.close()

            val scoreArr = extractFlatFloats(wakeRes[0].value)
            wakeRes.close()
            val score = if (scoreArr.isNotEmpty()) scoreArr[0] else 0f

            val now = System.currentTimeMillis()
            if (score > 0.50f && (now - lastTriggerMs) > 2200L) {
                lastTriggerMs = now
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
