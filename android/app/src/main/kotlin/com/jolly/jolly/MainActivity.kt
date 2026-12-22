package com.jolly.jolly

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Bundle
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {

    private val methodChannelName = "com.jolly.jolly/native"
    private val eventChannelName = "com.jolly.jolly/events"

    private var eventSink: EventChannel.EventSink? = null
    private var pendingShareText: String? = null

    private val serviceReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val sink = eventSink ?: return
            when (intent?.action) {
                JollyForegroundService.BROADCAST_WAKE_WORD -> {
                    sink.success(mapOf("type" to "wakeWord"))
                }
                JollyForegroundService.BROADCAST_AUDIO_LEVEL -> {
                    val lvl = intent.getFloatExtra(JollyForegroundService.EXTRA_LEVEL, 0f)
                    sink.success(mapOf("type" to "audioLevel", "level" to lvl.toDouble()))
                }
                JollyForegroundService.BROADCAST_COMMAND_PCM -> {
                    val pcm = intent.getFloatArrayExtra(JollyForegroundService.EXTRA_PCM)
                    if (pcm != null) {
                        sink.success(mapOf("type" to "commandPcm", "samples" to pcm.map { it.toDouble() }))
                    }
                }
                JollyForegroundService.BROADCAST_NO_SPEECH -> {
                    sink.success(mapOf("type" to "noSpeech"))
                }
                JollyForegroundService.BROADCAST_ENROLL_RESULT -> {
                    val ok = intent.getBooleanExtra(JollyForegroundService.EXTRA_SUCCESS, false)
                    sink.success(mapOf("type" to "enrollResult", "success" to ok))
                }
                JollyForegroundService.BROADCAST_TASK_REMOVED -> {
                    sink.success(mapOf("type" to "taskRemoved"))
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractShareIntent(intent)
        val filter = IntentFilter().apply {
            addAction(JollyForegroundService.BROADCAST_WAKE_WORD)
            addAction(JollyForegroundService.BROADCAST_AUDIO_LEVEL)
            addAction(JollyForegroundService.BROADCAST_COMMAND_PCM)
            addAction(JollyForegroundService.BROADCAST_NO_SPEECH)
            addAction(JollyForegroundService.BROADCAST_ENROLL_RESULT)
            addAction(JollyForegroundService.BROADCAST_TASK_REMOVED)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(serviceReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("DEPRECATION")
            registerReceiver(serviceReceiver, filter)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        extractShareIntent(intent)
        pendingShareText?.let { text ->
            eventSink?.success(mapOf("type" to "sharedUrl", "url" to text))
            pendingShareText = null
        }
    }

    private fun extractShareIntent(intent: Intent?) {
        if (intent?.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            val shared = intent.getStringExtra(Intent.EXTRA_TEXT)
            if (!shared.isNullOrBlank()) {
                pendingShareText = shared
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    pendingShareText?.let { text ->
                        events?.success(mapOf("type" to "sharedUrl", "url" to text))
                        pendingShareText = null
                    }
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startForegroundService" -> {
                        val i = Intent(this, JollyForegroundService::class.java).apply {
                            action = JollyForegroundService.ACTION_START
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(i)
                        } else {
                            startService(i)
                        }
                        result.success(true)
                    }
                    "stopForegroundService" -> {
                        val i = Intent(this, JollyForegroundService::class.java).apply {
                            action = JollyForegroundService.ACTION_STOP
                        }
                        startService(i)
                        result.success(true)
                    }
                    "captureCommand" -> {
                        val i = Intent(this, JollyForegroundService::class.java).apply {
                            action = JollyForegroundService.ACTION_CAPTURE_COMMAND
                        }
                        startService(i)
                        result.success(true)
                    }
                    "enrollWakeWord" -> {
                        val i = Intent(this, JollyForegroundService::class.java).apply {
                            action = JollyForegroundService.ACTION_ENROLL_WAKE
                        }
                        startService(i)
                        result.success(true)
                    }
                    "isWakeWordCalibrated" -> {
                        result.success(OpenWakeWordEngine.isEnrolled(applicationContext))
                    }
                    "downloadYoutubeAudio" -> {
                        val url = call.argument<String>("url") ?: ""
                        val outputDir = call.argument<String>("outputDir") ?: ""
                        val safeTitle = call.argument<String>("safeTitle") ?: "jolly_track"
                        Thread {
                            try {
                                val res = YoutubeDlBridge.downloadAudio(applicationContext, url, outputDir, safeTitle)
                                runOnUiThread { result.success(res) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("YT_DL_ERROR", e.message ?: "Download failed", null) }
                            }
                        }.start()
                    }
                    "scanMediaStore" -> {
                        Thread {
                            val items = MediaStoreScanner.scanDeviceAudio(applicationContext)
                            runOnUiThread { result.success(items) }
                        }.start()
                    }
                    "scanFile" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Path is required", null)
                        } else {
                            MediaStoreScanner.scanFile(applicationContext, path) {
                                runOnUiThread { result.success(true) }
                            }
                        }
                    }
                    "consumeInitialShare" -> {
                        val url = pendingShareText
                        pendingShareText = null
                        result.success(url)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        try { unregisterReceiver(serviceReceiver) } catch (_: Exception) {}
        super.onDestroy()
    }
}
