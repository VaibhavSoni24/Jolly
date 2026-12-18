import 'package:flutter_test/flutter_test.dart';
import 'package:jolly/core/models/song.dart';
import 'package:jolly/library/fuzzy_song_matcher.dart';

void main() {
  final sampleLibrary = [
    Song(
      id: '1',
      title: 'Flower in a Hurricane',
      artist: 'GTA 6 Soundtrack',
      album: 'OST',
      filePath: '/music/flower.mp3',
      durationMs: 210000,
      addedAt: DateTime(2026),
    ),
    Song(
      id: '2',
      title: 'Glorious Purpose',
      artist: 'Natalie Holt',
      album: 'Loki Season 2',
      filePath: '/music/glorious.mp3',
      durationMs: 185000,
      addedAt: DateTime(2026),
    ),
  ];

  test('matches exact and slightly misheard Whisper titles', () {
    final m1 = FuzzySongMatcher.findBestMatch(
      'flower in hurricane',
      sampleLibrary,
    );
    expect(m1?.song.id, '1');

    final m2 = FuzzySongMatcher.findBestMatch(
      'purpose glorious',
      sampleLibrary,
    );
    expect(m2?.song.id, '2');
  });

  test('returns null when song is not in local library', () {
    final miss = FuzzySongMatcher.findBestMatch(
      'Bohemian Rhapsody Queen',
      sampleLibrary,
    );
    expect(miss, isNull);
  });
}
