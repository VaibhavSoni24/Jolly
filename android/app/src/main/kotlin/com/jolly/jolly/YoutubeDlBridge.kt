package com.jolly.jolly

import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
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
            try {
                YoutubeDL.getInstance().updateYoutubeDL(
                    context.applicationContext,
                    YoutubeDL.UpdateChannel.NIGHTLY
                )
            } catch (e: Exception) {
                Log.w("YoutubeDlBridge", "yt-dlp update skipped: ${e.message}")
            }
            initialized = true
        }
    }

    /**
     * Downloads audio into app cacheDir (never blocked by Scoped Storage),
     * then publishes into MediaStore (Music/Jolly/Music) and returns filePath, format, sizeBytes.
     */
    fun downloadAudio(
        context: Context,
        url: String,
        outputDir: String,
        safeTitle: String
    ): Map<String, Any?> {
        ensureInit(context)

        val tempDir = File(context.cacheDir, "yt_dl_tmp")
        if (!tempDir.exists()) tempDir.mkdirs()
        tempDir.listFiles()?.forEach { it.delete() }

        val template = File(tempDir, "$safeTitle.%(ext)s").absolutePath
        val req = YoutubeDLRequest(url).apply {
            addOption("--no-playlist")
            addOption("-f", "bestaudio[ext=m4a]/bestaudio/best")
            addOption("-x")
            addOption("--audio-format", "m4a")
            addOption("--audio-quality", "0")
            addOption("--embed-thumbnail")
            addOption("--add-metadata")
            addOption("-o", template)
        }

        try {
            YoutubeDL.getInstance().execute(req, null, null)
        } catch (e: Exception) {
            Log.w("YoutubeDlBridge", "m4a attempt failed (${e.message}), trying mp3...")
            val mp3Req = YoutubeDLRequest(url).apply {
                addOption("--no-playlist")
                addOption("-f", "bestaudio/best")
                addOption("-x")
                addOption("--audio-format", "mp3")
                addOption("--audio-quality", "0")
                addOption("-o", template)
            }
            YoutubeDL.getInstance().execute(mp3Req, null, null)
        }

        val downloaded = tempDir.listFiles()?.firstOrNull {
            it.isFile && it.length() > 0 &&
                (it.extension.equals("m4a", true) || it.extension.equals("mp3", true))
        } ?: tempDir.listFiles()?.firstOrNull { it.isFile && it.length() > 0 }
            ?: throw Exception("Downloaded audio file was not created")

        val ext = ".${downloaded.extension.lowercase()}"
        val mime = if (ext == ".mp3") "audio/mpeg" else "audio/mp4"
        val sizeBytes = downloaded.length()
        val finalPath = publishToMusicFolder(context, downloaded, "$safeTitle$ext", mime, outputDir)
        downloaded.delete()

        return mapOf(
            "filePath" to finalPath,
            "format" to ext,
            "sizeBytes" to sizeBytes
        )
    }

    private fun publishToMusicFolder(
        context: Context,
        src: File,
        displayName: String,
        mimeType: String,
        fallbackDir: String
    ): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Audio.Media.DISPLAY_NAME, displayName)
                put(MediaStore.Audio.Media.MIME_TYPE, mimeType)
                put(
                    MediaStore.Audio.Media.RELATIVE_PATH,
                    "${Environment.DIRECTORY_MUSIC}/Jolly/Music"
                )
                put(MediaStore.Audio.Media.IS_MUSIC, 1)
                put(MediaStore.Audio.Media.IS_PENDING, 1)
            }
            val resolver = context.contentResolver
            val uri = resolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values)
            if (uri != null) {
                resolver.openOutputStream(uri)?.use { out ->
                    src.inputStream().use { inp -> inp.copyTo(out) }
                }
                values.clear()
                values.put(MediaStore.Audio.Media.IS_PENDING, 0)
                resolver.update(uri, values, null, null)

                resolver.query(
                    uri,
                    arrayOf(MediaStore.Audio.Media.DATA),
                    null,
                    null,
                    null
                )?.use { c ->
                    if (c.moveToFirst()) {
                        val p = c.getString(0)
                        if (!p.isNullOrBlank()) return p
                    }
                }
            }
        }

        val destDir = File(fallbackDir)
        if (!destDir.exists()) destDir.mkdirs()
        val destFile = File(destDir, displayName)
        src.copyTo(destFile, overwrite = true)
        return destFile.absolutePath
    }
}
