package com.jolly.jolly

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecordingConfiguration
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.AutomaticGainControl
import android.media.audiofx.NoiseSuppressor
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.sqrt

class JollyForegroundService : Service() {

    companion object {
        const val CHANNEL_ID = "jolly_active_channel"
        const val NOTIF_ID = 4201
        const val ACTION_START = "com.jolly.jolly.START_SERVICE"
        const val ACTION_STOP = "com.jolly.jolly.STOP_SERVICE"
        const val ACTION_PAUSE_WAKE = "com.jolly.jolly.PAUSE_WAKE"
        const val ACTION_RESUME_WAKE = "com.jolly.jolly.RESUME_WAKE"
        const val ACTION_ENROLL_WAKE = "com.jolly.jolly.ENROLL_WAKE"
        const val BROADCAST_WAKE_WORD = "com.jolly.jolly.WAKE_WORD"
        const val BROADCAST_ENROLL_RESULT = "com.jolly.jolly.ENROLL_RESULT"
        const val BROADCAST_TASK_REMOVED = "com.jolly.jolly.TASK_REMOVED"
        const val EXTRA_SUCCESS = "success"
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private var audioRecord: AudioRecord? = null
    private var aec: AcousticEchoCanceler? = null
    private var ns: NoiseSuppressor? = null
    private var agc: AutomaticGainControl? = null
    private var wakeWordEngine: OpenWakeWordEngine? = null

    private val running = AtomicBoolean(false)
    private val pausedByApp = AtomicBoolean(false)
    private val yieldedToOtherApp = AtomicBoolean(false)
    private val enrollingWake = AtomicBoolean(false)
    private var workerThread: Thread? = null
    private var ourAudioSessionId: Int = -1
    private var recordingCallback: AudioManager.AudioRecordingCallback? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        registerMicSharingCallback()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                shutdownCleanly()
                return START_NOT_STICKY
            }
            ACTION_PAUSE_WAKE -> {
                pausedByApp.set(true)
                stopMicOnly()
                return START_STICKY
            }
            ACTION_RESUME_WAKE -> {
                pausedByApp.set(false)
                if (!yieldedToOtherApp.get()) startListeningLoop()
                return START_STICKY
            }
            ACTION_ENROLL_WAKE -> {
                pausedByApp.set(false)
                enrollingWake.set(true)
                if (!running.get()) startListeningLoop()
                return START_STICKY
            }
        }

        startForegroundNotification()
        acquireWakeLock()
        if (hasMicPermission() && !pausedByApp.get() && !yieldedToOtherApp.get()) {
            startListeningLoop()
        }
        return START_STICKY
    }

    private fun hasMicPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }

    /**
     * Automatically yields the mic the instant ANY other app (Camera, WhatsApp, Recorder, Call)
     * requests audio recording, and restores "Hey Jolly" listening once that app finishes.
     */
    private fun registerMicSharingCallback() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val cb = object : AudioManager.AudioRecordingCallback() {
            override fun onRecordingConfigChanged(configs: MutableList<AudioRecordingConfiguration>?) {
                val otherAppRecording = configs?.any {
                    it.clientAudioSessionId != ourAudioSessionId
                } ?: false

                if (otherAppRecording && running.get()) {
                    yieldedToOtherApp.set(true)
                    stopMicOnly()
                    Log.i("JollyService", "Yielded microphone to another app")
                } else if (!otherAppRecording && yieldedToOtherApp.getAndSet(false)) {
                    if (!pausedByApp.get() && hasMicPermission()) {
                        mainHandler.postDelayed({
                            if (!pausedByApp.get() && !yieldedToOtherApp.get()) {
                                startListeningLoop()
                                Log.i("JollyService", "Restored Hey Jolly microphone")
                            }
                        }, 450L)
                    }
                }
            }
        }
        recordingCallback = cb
        am.registerAudioRecordingCallback(cb, mainHandler)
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
            .setContentText("Offline playback & \"Hey Jolly\" ready")
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentIntent(openIntent)
            .setOngoing(true)
            .setSilent(true)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val type = if (hasMicPermission()) {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK or
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            } else {
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            }
            startForeground(NOTIF_ID, notif, type)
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
        if (!hasMicPermission()) return
        if (running.getAndSet(true)) return

        workerThread = Thread {
            val sampleRate = 16000
            val chunkSamples = 1280
            val minBuf = AudioRecord.getMinBufferSize(
                sampleRate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            )
            val bufBytes = maxOf(minBuf, chunkSamples * 2 * 4)

            val record = try {
                AudioRecord(
                    MediaRecorder.AudioSource.VOICE_RECOGNITION,
                    sampleRate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    bufBytes
                )
            } catch (e: Exception) {
                running.set(false)
                return@Thread
            }

            if (record.state != AudioRecord.STATE_INITIALIZED) {
                record.release()
                running.set(false)
                return@Thread
            }

            audioRecord = record
            ourAudioSessionId = record.audioSessionId
            if (AcousticEchoCanceler.isAvailable()) {
                aec = AcousticEchoCanceler.create(ourAudioSessionId)?.apply { enabled = true }
            }
            if (NoiseSuppressor.isAvailable()) {
                ns = NoiseSuppressor.create(ourAudioSessionId)?.apply { enabled = true }
            }
            if (AutomaticGainControl.isAvailable()) {
                agc = AutomaticGainControl.create(ourAudioSessionId)?.apply { enabled = true }
            }

            val engine = OpenWakeWordEngine(applicationContext)
            engine.init()
            wakeWordEngine = engine

            record.startRecording()
            val shortBuf = ShortArray(chunkSamples)
            val pcmInt16Float = FloatArray(chunkSamples)
            val enrollBuffer = ArrayList<Float>()
            var enrollSpeechFrames = 0

            while (running.get()) {
                val read = record.read(shortBuf, 0, chunkSamples)
                if (read <= 0) continue

                var sumSq = 0.0
                for (i in 0 until read) {
                    val s = shortBuf[i].toFloat()
                    pcmInt16Float[i] = s
                    val norm = s / 32768.0f
                    sumSq += norm * norm
                }
                val rms = sqrt(sumSq / read).toFloat().coerceIn(0f, 1f)

                if (enrollingWake.get()) {
                    for (i in 0 until read) enrollBuffer.add(pcmInt16Float[i])
                    if (rms >= 0.015f) enrollSpeechFrames++
                    if (enrollBuffer.size >= sampleRate * 3.0) {
                        val pcm = enrollBuffer.toFloatArray()
                        enrollBuffer.clear()
                        enrollingWake.set(false)
                        val ok = enrollSpeechFrames >= 1 && engine.enrollHeyJolly(pcm)
                        enrollSpeechFrames = 0
                        sendBroadcast(Intent(BROADCAST_ENROLL_RESULT).apply {
                            setPackage(packageName)
                            putExtra(EXTRA_SUCCESS, ok)
                        })
                    }
                } else if (read == chunkSamples && engine.processChunk(pcmInt16Float, rms)) {
                    // Release mic immediately so SystemSpeechService (Android SpeechRecognizer) can take over cleanly
                    pausedByApp.set(true)
                    running.set(false)
                    sendBroadcast(Intent(BROADCAST_WAKE_WORD).apply {
                        setPackage(packageName)
                    })
                    break
                }
            }
            releaseMicResources()
        }.apply {
            name = "JollyWakeThread"
            start()
        }
    }

    private fun stopMicOnly() {
        running.set(false)
        try { workerThread?.join(350) } catch (_: Exception) {}
        workerThread = null
        releaseMicResources()
    }

    private fun releaseMicResources() {
        try { audioRecord?.stop() } catch (_: Exception) {}
        try { audioRecord?.release() } catch (_: Exception) {}
        audioRecord = null
        ourAudioSessionId = -1

        try { aec?.release() } catch (_: Exception) {}
        try { ns?.release() } catch (_: Exception) {}
        try { agc?.release() } catch (_: Exception) {}
        aec = null
        ns = null
        agc = null

        wakeWordEngine?.close()
        wakeWordEngine = null
    }

    private fun shutdownCleanly() {
        stopMicOnly()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            recordingCallback?.let { am.unregisterAudioRecordingCallback(it) }
            recordingCallback = null
        }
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
        sendBroadcast(Intent(BROADCAST_TASK_REMOVED).apply { setPackage(packageName) })
        shutdownCleanly()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        shutdownCleanly()
        super.onDestroy()
    }
}
