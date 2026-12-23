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
    private var speechService: SystemSpeechService? = null

    private val serviceReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val sink = eventSink ?: return
            when (intent?.action) {
                JollyForegroundService.BROADCAST_WAKE_WORD -> {
                    sink.success(mapOf("type" to "wakeWord"))
                    runOnUiThread {
                        speechService?.startListening()
                    }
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

    private fun resumeWakeListener() {
        val i = Intent(this, JollyForegroundService::class.java).apply {
            action = JollyForegroundService.ACTION_RESUME_WAKE
        }
        startService(i)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractShareIntent(intent)
        val filter = IntentFilter().apply {
            addAction(JollyForegroundService.BROADCAST_WAKE_WORD)
            addAction(JollyForegroundService.BROADCAST_ENROLL_RESULT)
            addAction(JollyForegroundService.BROADCAST_TASK_REMOVED)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(serviceReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("DEPRECATION")
            registerReceiver(serviceReceiver, filter)
        }

        speechService = SystemSpeechService(
            context = this,
            onResult = { text ->
                runOnUiThread {
                    eventSink?.success(mapOf("type" to "speechResult", "text" to text))
                    resumeWakeListener()
                }
            },
            onNoSpeech = {
                runOnUiThread {
                    eventSink?.success(mapOf("type" to "noSpeech"))
                    resumeWakeListener()
                }
            },
            onAudioLevel = { level ->
                runOnUiThread {
                    eventSink?.success(mapOf("type" to "audioLevel", "level" to level))
                }
            }
        )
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
                        val pauseIntent = Intent(this, JollyForegroundService::class.java).apply {
                            action = JollyForegroundService.ACTION_PAUSE_WAKE
                        }
                        startService(pauseIntent)
                        runOnUiThread {
                            speechService?.startListening()
                        }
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
        speechService?.cleanup()
        try { unregisterReceiver(serviceReceiver) } catch (_: Exception) {}
        super.onDestroy()
    }
}
