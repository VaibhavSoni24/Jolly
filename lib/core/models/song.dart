import 'dart:typed_data';

class Song {
  final String id;
  final String title;
  final String artist;
  final String album;
  final String filePath;
  final int durationMs;
  final DateTime addedAt;
  final Uint8List? artworkBytes;

  const Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.filePath,
    required this.durationMs,
    required this.addedAt,
    this.artworkBytes,
  });

  Duration get duration => Duration(milliseconds: durationMs);

  Song copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    String? filePath,
    int? durationMs,
    DateTime? addedAt,
    Uint8List? artworkBytes,
  }) {
    return Song(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      filePath: filePath ?? this.filePath,
      durationMs: durationMs ?? this.durationMs,
      addedAt: addedAt ?? this.addedAt,
      artworkBytes: artworkBytes ?? this.artworkBytes,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'artist': artist,
      'album': album,
      'file_path': filePath,
      'duration_ms': durationMs,
      'added_at': addedAt.millisecondsSinceEpoch,
      'artwork': artworkBytes,
    };
  }

  factory Song.fromMap(Map<String, dynamic> map) {
    return Song(
      id: map['id'] as String,
      title: map['title'] as String,
      artist: map['artist'] as String,
      album: map['album'] as String,
      filePath: map['file_path'] as String,
      durationMs: map['duration_ms'] as int,
      addedAt: DateTime.fromMillisecondsSinceEpoch(map['added_at'] as int),
      artworkBytes: map['artwork'] as Uint8List?,
    );
  }
}
