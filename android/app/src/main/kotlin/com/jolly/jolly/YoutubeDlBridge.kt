package com.jolly.jolly

import android.content.Context
import android.util.Log
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import java.io.File

object YoutubeDlBridge {
    @Volatile
    private var initialized = false

    fun ensureInit(context: Context) {
        if (initialized) return
        synchronized(this) {
            if (initialized) return
            YoutubeDL.getInstance().init(context.applicationContext)
            try {
                FFmpeg.getInstance().init(context.applicationContext)
            } catch (e: Exception) {
                Log.w("YoutubeDlBridge", "FFmpeg init warning: ${e.message}")
            }
            initialized = true
        }
    }

    /**
     * Downloads audio via yt-dlp (youtubedl-android) in .m4a (or .mp3 fallback),
     * embedding thumbnail cover art & metadata into outputDir.
     * Returns a map with filePath, format, sizeBytes.
     */
    fun downloadAudio(
        context: Context,
        url: String,
        outputDir: String,
        safeTitle: String
    ): Map<String, Any?> {
        ensureInit(context)
        val dir = File(outputDir)
        if (!dir.exists()) dir.mkdirs()

        // Try .m4a first
        val m4aTemplate = File(dir, "$safeTitle.%(ext)s").absolutePath
        val req = YoutubeDLRequest(url).apply {
            addOption("--no-playlist")
            addOption("-x")
            addOption("--audio-format", "m4a")
            addOption("--audio-quality", "0")
            addOption("--embed-thumbnail")
            addOption("--add-metadata")
            addOption("-o", m4aTemplate)
        }

        try {
            YoutubeDL.getInstance().execute(req, null, null)
        } catch (e: Exception) {
            // Fallback to .mp3 if .m4a conversion/muxing fails
            val mp3Req = YoutubeDLRequest(url).apply {
                addOption("--no-playlist")
                addOption("-x")
                addOption("--audio-format", "mp3")
                addOption("--audio-quality", "0")
                addOption("--embed-thumbnail")
                addOption("--add-metadata")
                addOption("-o", m4aTemplate)
            }
            YoutubeDL.getInstance().execute(mp3Req, null, null)
        }

        val m4aFile = File(dir, "$safeTitle.m4a")
        val mp3File = File(dir, "$safeTitle.mp3")
        val finalFile = when {
            m4aFile.exists() && m4aFile.length() > 0 -> m4aFile
            mp3File.exists() && mp3File.length() > 0 -> mp3File
            else -> dir.listFiles()?.firstOrNull {
                it.name.startsWith(safeTitle) && it.length() > 0
            } ?: throw Exception("Downloaded audio file was not created")
        }

        return mapOf(
            "filePath" to finalFile.absolutePath,
            "format" to ".${finalFile.extension.lowercase()}",
            "sizeBytes" to finalFile.length()
        )
    }
}
