package com.jolly.jolly

import android.content.ContentUris
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import java.io.File
import java.io.FileOutputStream

object MediaStoreScanner {

    fun scanDeviceAudio(context: Context): List<Map<String, Any?>> {
        val results = ArrayList<Map<String, Any?>>()
        val artCacheDir = File(context.cacheDir, "art")
        if (!artCacheDir.exists()) artCacheDir.mkdirs()

        val uri = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.DATA,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.DATE_ADDED,
            MediaStore.Audio.Media.MIME_TYPE
        )
        val selection = "${MediaStore.Audio.Media.DURATION} > 2000"

        context.contentResolver.query(
            uri,
            projection,
            selection,
            null,
            "${MediaStore.Audio.Media.DATE_ADDED} DESC"
        )?.use { cursor ->
            val colData = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATA)
            val colTitle = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val colArtist = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val colAlbum = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val colAlbumId = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
            val colDuration = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val colSize = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.SIZE)
            val colDateAdded = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_ADDED)

            while (cursor.moveToNext()) {
                val path = cursor.getString(colData) ?: continue
                val file = File(path)
                if (!file.exists()) continue

                val ext = file.extension.lowercase()
                val format = if (ext.isNotEmpty()) ".$ext" else ".m4a"
                val title = file.nameWithoutExtension.ifBlank {
                    cursor.getString(colTitle) ?: "Unknown Track"
                }
                val artist = cursor.getString(colArtist)?.takeIf { it.isNotBlank() && it != "<unknown>" }
                    ?: "Unknown Artist"
                val album = cursor.getString(colAlbum) ?: ""
                val albumId = cursor.getLong(colAlbumId)
                val durationMs = cursor.getLong(colDuration)
                val sizeBytes = cursor.getLong(colSize)
                val dateAdded = cursor.getLong(colDateAdded)
                val artPath = resolveAlbumArt(context, artCacheDir, albumId)

                results.add(
                    mapOf(
                        "path" to path,
                        "title" to title,
                        "artist" to artist,
                        "album" to album,
                        "format" to format,
                        "durationMs" to durationMs,
                        "sizeBytes" to sizeBytes,
                        "dateAdded" to dateAdded,
                        "artPath" to artPath,
                        "sourceLabel" to (file.parentFile?.name ?: "Local Audio")
                    )
                )
            }
        }
        return results
    }

    private fun resolveAlbumArt(context: Context, artDir: File, albumId: Long): String? {
        if (albumId <= 0) return null
        val cached = File(artDir, "album_$albumId.jpg")
        if (cached.exists() && cached.length() > 0) return cached.absolutePath

        return try {
            val albumArtUri = ContentUris.withAppendedId(
                Uri.parse("content://media/external/audio/albumart"),
                albumId
            )
            val bmp = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                context.contentResolver.loadThumbnail(albumArtUri, android.util.Size(320, 320), null)
            } else {
                context.contentResolver.openInputStream(albumArtUri)?.use {
                    BitmapFactory.decodeStream(it)
                }
            }
            if (bmp != null) {
                FileOutputStream(cached).use { out ->
                    bmp.compress(Bitmap.CompressFormat.JPEG, 85, out)
                }
                cached.absolutePath
            } else {
                null
            }
        } catch (_: Exception) {
            null
        }
    }

    fun scanFile(context: Context, path: String, onDone: () -> Unit) {
        MediaScannerConnection.scanFile(context, arrayOf(path), null) { _, _ ->
            onDone()
        }
    }
}
