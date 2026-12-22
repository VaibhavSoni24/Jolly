package com.jolly.jolly

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.AutomaticGainControl
import android.media.audiofx.NoiseSuppressor
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.sqrt

class JollyForegroundService : Service() {

    companion object {
        const val CHANNEL_ID = "jolly_active_channel"
        const val NOTIF_ID = 4201
        const val ACTION_START = "com.jolly.jolly.START_SERVICE"
        const val ACTION_STOP = "com.jolly.jolly.STOP_SERVICE"
        const val ACTION_CAPTURE_COMMAND = "com.jolly.jolly.CAPTURE_COMMAND"
        const val ACTION_ENROLL_WAKE = "com.jolly.jolly.ENROLL_WAKE"
        const val BROADCAST_WAKE_WORD = "com.jolly.jolly.WAKE_WORD"
        const val BROADCAST_AUDIO_LEVEL = "com.jolly.jolly.AUDIO_LEVEL"
        const val BROADCAST_COMMAND_PCM = "com.jolly.jolly.COMMAND_PCM"
        const val BROADCAST_NO_SPEECH = "com.jolly.jolly.NO_SPEECH"
        const val BROADCAST_ENROLL_RESULT = "com.jolly.jolly.ENROLL_RESULT"
        const val BROADCAST_TASK_REMOVED = "com.jolly.jolly.TASK_REMOVED"
        const val EXTRA_LEVEL = "level"
        const val EXTRA_PCM = "pcm"
        const val EXTRA_SUCCESS = "success"
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private var audioRecord: AudioRecord? = null
    private var aec: AcousticEchoCanceler? = null
    private var ns: NoiseSuppressor? = null
    private var agc: AutomaticGainControl? = null
    private var wakeWordEngine: OpenWakeWordEngine? = null
    private var audioFocusRequest: AudioFocusRequest? = null

    private val running = AtomicBoolean(false)
    private val capturingCommand = AtomicBoolean(false)
    private val enrollingWake = AtomicBoolean(false)
    private var workerThread: Thread? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                shutdownCleanly()
                return START_NOT_STICKY
            }
            ACTION_CAPTURE_COMMAND -> {
                if (!capturingCommand.getAndSet(true)) {
                    requestDucking()
                }
                return START_STICKY
            }
            ACTION_ENROLL_WAKE -> {
                if (!enrollingWake.getAndSet(true)) {
                    requestDucking()
                }
                return START_STICKY
            }
        }

        startForegroundNotification()
        acquireWakeLock()
        startListeningLoop()
        return START_STICKY
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Jolly Music & Voice",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Keeps offline music playback and Hey Jolly listening active"
                setShowBadge(false)
            }
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.createNotificationChannel(channel)
        }
    }

    private fun startForegroundNotification() {
        val openIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val notif: Notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Jolly is active")
            .setContentText("Offline playback & \"Hey Jolly\" listening")
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentIntent(openIntent)
            .setOngoing(true)
            .setSilent(true)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIF_ID,
                notif,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK or
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            )
        } else {
            startForeground(NOTIF_ID, notif)
        }
    }

    @SuppressLint("WakelockTimeout")
    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "jolly:wake_lock").apply {
            acquire()
        }
    }

    @SuppressLint("MissingPermission")
    private fun startListeningLoop() {
        if (running.getAndSet(true)) return

        workerThread = Thread {
            val sampleRate = 16000
            val chunkSamples = 1280 // 80ms frame for openWakeWord
            val minBuf = AudioRecord.getMinBufferSize(
                sampleRate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            )
            val bufBytes = maxOf(minBuf, chunkSamples * 2 * 4)

            val record = try {
                AudioRecord(
                    MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                    sampleRate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    bufBytes
                )
            } catch (e: Exception) {
                Log.e("JollyService", "AudioRecord init failed: ${e.message}")
                running.set(false)
                return@Thread
            }

            if (record.state != AudioRecord.STATE_INITIALIZED) {
                Log.e("JollyService", "AudioRecord not initialized (mic permission missing?)")
                record.release()
                running.set(false)
                return@Thread
            }

            audioRecord = record
            val sessionId = record.audioSessionId
            if (AcousticEchoCanceler.isAvailable()) {
                aec = AcousticEchoCanceler.create(sessionId)?.apply { enabled = true }
            }
            if (NoiseSuppressor.isAvailable()) {
                ns = NoiseSuppressor.create(sessionId)?.apply { enabled = true }
            }
            if (AutomaticGainControl.isAvailable()) {
                agc = AutomaticGainControl.create(sessionId)?.apply { enabled = true }
            }

            val engine = OpenWakeWordEngine(applicationContext)
            engine.init()
            wakeWordEngine = engine

            record.startRecording()
            val shortBuf = ShortArray(chunkSamples)
            val floatBuf = FloatArray(chunkSamples)
            val commandBuffer = ArrayList<Float>()
            var silentFrames = 0
            var speechFrames = 0
            var wasCapturing = false
            var lastLevelSentMs = 0L

            while (running.get()) {
                val read = record.read(shortBuf, 0, chunkSamples)
                if (read <= 0) continue

                var sumSq = 0.0
                for (i in 0 until read) {
                    val f = shortBuf[i] / 32768.0f
                    floatBuf[i] = f
                    sumSq += f * f
                }
                val rms = sqrt(sumSq / read).toFloat().coerceIn(0f, 1f)
                val level = (rms * 5.0f).coerceIn(0f, 1f)

                val now = System.currentTimeMillis()
                if (now - lastLevelSentMs > 60L) {
                    lastLevelSentMs = now
                    sendBroadcast(Intent(BROADCAST_AUDIO_LEVEL).apply {
                        setPackage(packageName)
                        putExtra(EXTRA_LEVEL, level)
                    })
                }

                val isCap = capturingCommand.get() || enrollingWake.get()
                if (isCap && !wasCapturing) {
                    commandBuffer.clear()
                    silentFrames = 0
                    speechFrames = 0
                }
                wasCapturing = isCap

                if (enrollingWake.get()) {
                    for (i in 0 until read) commandBuffer.add(floatBuf[i])
                    if (rms >= 0.010f) speechFrames++
                    if (commandBuffer.size >= sampleRate * 3.0) {
                        val pcmOut = commandBuffer.toFloatArray()
                        commandBuffer.clear()
                        enrollingWake.set(false)
                        wasCapturing = false
                        abandonDucking()
                        val ok = speechFrames >= 1 && engine.enrollHeyJolly(pcmOut)
                        sendBroadcast(Intent(BROADCAST_ENROLL_RESULT).apply {
                            setPackage(packageName)
                            putExtra(EXTRA_SUCCESS, ok)
                        })
                    }
                } else if (capturingCommand.get()) {
                    for (i in 0 until read) commandBuffer.add(floatBuf[i])
                    if (rms >= 0.020f) {
                        speechFrames++
                        silentFrames = 0
                    } else {
                        silentFrames++
                    }

                    // Listen for at least 3.0s; stop after 1.1s trailing silence once speech occurred, or max 5.0s
                    val elapsedSamples = commandBuffer.size
                    val noSpeechTimeout = elapsedSamples >= sampleRate * 3 && speechFrames < 3
                    val speechDone = speechFrames >= 3 && elapsedSamples >= sampleRate * 1.5 && silentFrames >= 14
                    val maxCap = elapsedSamples >= sampleRate * 5

                    if (noSpeechTimeout) {
                        commandBuffer.clear()
                        capturingCommand.set(false)
                        wasCapturing = false
                        abandonDucking()
                        sendBroadcast(Intent(BROADCAST_NO_SPEECH).apply { setPackage(packageName) })
                    } else if (speechDone || maxCap) {
                        val pcmOut = commandBuffer.toFloatArray()
                        commandBuffer.clear()
                        capturingCommand.set(false)
                        wasCapturing = false
                        abandonDucking()
                        sendBroadcast(Intent(BROADCAST_COMMAND_PCM).apply {
                            setPackage(packageName)
                            putExtra(EXTRA_PCM, pcmOut)
                        })
                    }
                } else if (read == chunkSamples && engine.processChunk(floatBuf, rms)) {
                    requestDucking()
                    capturingCommand.set(true)
                    wasCapturing = true
                    commandBuffer.clear()
                    silentFrames = 0
                    speechFrames = 0
                    sendBroadcast(Intent(BROADCAST_WAKE_WORD).apply {
                        setPackage(packageName)
                    })
                }
            }
        }.apply {
            name = "JollyVoiceThread"
            start()
        }
    }

    private fun requestDucking() {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ASSISTANT)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                .build()
            audioFocusRequest = req
            am.requestAudioFocus(req)
        } else {
            @Suppress("DEPRECATION")
            am.requestAudioFocus(null, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
        }
    }

    private fun abandonDucking() {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            audioFocusRequest?.let { am.abandonAudioFocusRequest(it) }
        } else {
            @Suppress("DEPRECATION")
            am.abandonAudioFocus(null)
        }
    }

    private fun shutdownCleanly() {
        running.set(false)
        capturingCommand.set(false)
        try { workerThread?.join(400) } catch (_: Exception) {}
        workerThread = null

        try { audioRecord?.stop() } catch (_: Exception) {}
        try { audioRecord?.release() } catch (_: Exception) {}
        audioRecord = null

        try { aec?.release() } catch (_: Exception) {}
        try { ns?.release() } catch (_: Exception) {}
        try { agc?.release() } catch (_: Exception) {}
        aec = null
        ns = null
        agc = null

        wakeWordEngine?.close()
        wakeWordEngine = null
        abandonDucking()

        try {
            if (wakeLock?.isHeld == true) wakeLock?.release()
        } catch (_: Exception) {}
        wakeLock = null

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Notify Flutter/AudioService to stop audio immediately when user swipes Jolly from Recents
        sendBroadcast(Intent(BROADCAST_TASK_REMOVED).apply { setPackage(packageName) })
        shutdownCleanly()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        shutdownCleanly()
        super.onDestroy()
    }
}
