import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/models/song.dart';

class LibraryDatabase {
  static const _dbName = 'jolly_library.db';
  static const _table = 'songs';

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dbPath, _dbName),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_table (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            artist TEXT NOT NULL,
            album TEXT NOT NULL,
            file_path TEXT NOT NULL UNIQUE,
            duration_ms INTEGER NOT NULL,
            added_at INTEGER NOT NULL,
            artwork BLOB
          )
        ''');
        await db.execute('CREATE INDEX idx_songs_title ON $_table(title)');
      },
    );
    return _db!;
  }

  Future<List<Song>> getAllSongs() async {
    final db = await database;
    final rows = await db.query(_table, orderBy: 'added_at DESC');
    return rows.map(Song.fromMap).toList();
  }

  Future<void> upsertSongs(List<Song> songs) async {
    if (songs.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final song in songs) {
      batch.insert(
        _table,
        song.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> deleteMissingPaths(Set<String> existingPaths) async {
    final db = await database;
    final rows = await db.query(_table, columns: ['id', 'file_path']);
    final batch = db.batch();
    for (final row in rows) {
      final path = row['file_path'] as String;
      if (!existingPaths.contains(path)) {
        batch.delete(_table, where: 'id = ?', whereArgs: [row['id']]);
      }
    }
    await batch.commit(noResult: true);
  }
}
