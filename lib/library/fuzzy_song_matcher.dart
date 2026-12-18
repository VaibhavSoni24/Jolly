import 'dart:math' as math;

import '../core/models/song.dart';

class SongMatchResult {
  final Song song;
  final double score; // 0.0 to 1.0

  const SongMatchResult({required this.song, required this.score});
}

/// Fuzzy-matches spoken/typed song queries against 300+ local tracks using
/// normalized token overlap + Levenshtein similarity so slight Whisper
/// mishearings still resolve accurately.
class FuzzySongMatcher {
  static String normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static SongMatchResult? findBestMatch(
    String query,
    List<Song> library, {
    double minThreshold = 0.48,
  }) {
    final normQuery = normalize(query);
    if (normQuery.isEmpty || library.isEmpty) return null;

    SongMatchResult? best;
    for (final song in library) {
      final score = scoreQuery(normQuery, song);
      if (best == null || score > best.score) {
        best = SongMatchResult(song: song, score: score);
      }
    }

    if (best == null || best.score < minThreshold) return null;
    return best;
  }

  static double scoreQuery(String normalizedQuery, Song song) {
    final title = normalize(song.title);
    final artist = normalize(song.artist);
    final combined = '$title $artist'.trim();

    if (title == normalizedQuery) return 1.0;
    if (title.contains(normalizedQuery) && normalizedQuery.length >= 3) {
      return 0.92;
    }

    final titleSim = _similarity(normalizedQuery, title);
    final combinedSim = _similarity(normalizedQuery, combined);
    final tokenScore = _tokenOverlap(normalizedQuery, '$title $artist');

    return math.max(titleSim, math.max(combinedSim * 0.95, tokenScore * 0.94));
  }

  static double _tokenOverlap(String a, String b) {
    final aTokens = a.split(' ').where((t) => t.isNotEmpty).toSet();
    final bTokens = b.split(' ').where((t) => t.isNotEmpty).toSet();
    if (aTokens.isEmpty || bTokens.isEmpty) return 0.0;

    int hits = 0;
    for (final t in aTokens) {
      if (bTokens.contains(t)) {
        hits++;
      } else if (bTokens.any((bt) => _similarity(t, bt) >= 0.78)) {
        hits++;
      }
    }
    return hits / aTokens.length;
  }

  static double _similarity(String a, String b) {
    if (a.isEmpty && b.isEmpty) return 1.0;
    if (a.isEmpty || b.isEmpty) return 0.0;
    final maxLen = math.max(a.length, b.length);
    final dist = levenshtein(a, b);
    return (1.0 - dist / maxLen).clamp(0.0, 1.0);
  }

  static int levenshtein(String s, String t) {
    if (s == t) return 0;
    if (s.isEmpty) return t.length;
    if (t.isEmpty) return s.length;

    var v0 = List<int>.generate(t.length + 1, (i) => i);
    var v1 = List<int>.filled(t.length + 1, 0);

    for (var i = 0; i < s.length; i++) {
      v1[0] = i + 1;
      for (var j = 0; j < t.length; j++) {
        final cost = s.codeUnitAt(i) == t.codeUnitAt(j) ? 0 : 1;
        v1[j + 1] = math.min(
          v1[j] + 1,
          math.min(v0[j + 1] + 1, v0[j] + cost),
        );
      }
      final tmp = v0;
      v0 = v1;
      v1 = tmp;
    }
    return v0[t.length];
  }
}
