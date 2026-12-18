import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/models/song.dart';
import 'library_database.dart';

class LibraryScanner {
  static const supportedExtensions = {
    '.mp3',
    '.m4a',
    '.aac',
    '.flac',
    '.ogg',
    '.wav',
    '.opus',
  };

  final LibraryDatabase _db;

  LibraryScanner(this._db);

  /// Returns the primary Jolly local music directory (where downloaded tracks
  /// live) and additional user folders (e.g. Android Downloads / Music).
  Future<Directory> getPrimaryMusicDirectory() async {
    if (kIsWeb) {
      throw UnsupportedError('Local filesystem scanning is unavailable on Web.');
    }
    if (Platform.isAndroid) {
      final downloads = Directory('/storage/emulated/0/Download/Jolly');
      try {
        if (!await downloads.exists()) {
          await downloads.create(recursive: true);
        }
        return downloads;
      } catch (_) {
        // Fall back to app external storage if scoped storage restricts /Download.
      }
    }
    final appDir = await getApplicationDocumentsDirectory();
    final jollyDir = Directory(p.join(appDir.path, 'JollyMusic'));
    if (!await jollyDir.exists()) {
      await jollyDir.create(recursive: true);
    }
    return jollyDir;
  }

  Future<List<Directory>> _getScanDirectories() async {
    final dirs = <Directory>[];
    final primary = await getPrimaryMusicDirectory();
    dirs.add(primary);

    if (Platform.isAndroid) {
      for (final path in const [
        '/storage/emulated/0/Download',
        '/storage/emulated/0/Music',
      ]) {
        final d = Directory(path);
        if (await d.exists()) dirs.add(d);
      }
    }
    return dirs;
  }

  Future<List<Song>> scanAndCache() async {
    if (kIsWeb) return [];

    final dirs = await _getScanDirectories();
    final foundFiles = <File>[];
    final seenPaths = <String>{};

    for (final dir in dirs) {
      try {
        await for (final entity
            in dir.list(recursive: true, followLinks: false)) {
          if (entity is File) {
            final ext = p.extension(entity.path).toLowerCase();
            if (supportedExtensions.contains(ext) &&
                seenPaths.add(entity.path)) {
              foundFiles.add(entity);
            }
          }
        }
      } catch (_) {
        // Ignore folders without permission.
      }
    }

    final existing = {for (final s in await _db.getAllSongs()) s.filePath: s};
    final toUpsert = <Song>[];

    for (final file in foundFiles) {
      if (existing.containsKey(file.path)) continue;
      toUpsert.add(await _extractSong(file));
    }

    await _db.upsertSongs(toUpsert);
    await _db.deleteMissingPaths(seenPaths);
    return _db.getAllSongs();
  }

  Future<Song> _extractSong(File file) async {
    final fallbackTitle = _cleanFilename(p.basenameWithoutExtension(file.path));
    String title = fallbackTitle;
    String artist = 'Unknown Artist';
    String album = 'Local Library';
    int durationMs = 0;
    Uint8List? artwork;

    try {
      final meta = readMetadata(file, getImage: true);
      if (meta.title != null && meta.title!.trim().isNotEmpty) {
        title = meta.title!.trim();
      }
      if (meta.artist != null && meta.artist!.trim().isNotEmpty) {
        artist = meta.artist!.trim();
      }
      if (meta.album != null && meta.album!.trim().isNotEmpty) {
        album = meta.album!.trim();
      }
      if (meta.duration != null) {
        durationMs = meta.duration!.inMilliseconds;
      }
      if (meta.pictures.isNotEmpty) {
        artwork = meta.pictures.first.bytes;
      }
    } catch (_) {
      // Keep filename fallback if ID3 parsing fails.
    }

    final stat = await file.stat();
    final id = file.path.hashCode.abs().toString();

    return Song(
      id: id,
      title: title,
      artist: artist,
      album: album,
      filePath: file.path,
      durationMs: durationMs,
      addedAt: stat.modified,
      artworkBytes: artwork,
    );
  }

  String _cleanFilename(String raw) {
    return raw
        .replaceAll('_', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
