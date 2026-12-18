import '../core/models/jolly_intent.dart';

/// Rule-based offline command parser shared by both Jolly's voice pipeline
/// and the built-in text chat engine.
class IntentParser {
  static final RegExp _wakePrefix = RegExp(
    r'^(hey\s+jolly|hi\s+jolly|ok\s+jolly|jolly)[,:\s]+',
    caseSensitive: false,
  );

  /// Parses a single utterance that may contain chained commands
  /// (e.g. "turn on shuffle and skip this song").
  static List<JollyIntent> parseMulti(
    String rawText, {
    bool awaitingConfirmation = false,
  }) {
    final cleaned = rawText.trim().replaceFirst(_wakePrefix, '').trim();
    if (cleaned.isEmpty) {
      return [JollyIntent(type: JollyIntentType.unknown, rawText: rawText)];
    }

    if (awaitingConfirmation) {
      final confirm = _parseConfirmation(cleaned, rawText);
      if (confirm != null) return [confirm];
    }

    // Split compound commands on " and then ", " and ", or ","
    final parts = cleaned
        .split(RegExp(r'\s+(?:and\s+then|and)\s+|,\s*', caseSensitive: false))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    if (parts.length > 1) {
      final results = <JollyIntent>[];
      for (final part in parts) {
        final intent = parseSingle(part, originalRaw: rawText);
        if (intent.type != JollyIntentType.unknown) {
          results.add(intent);
        }
      }
      if (results.isNotEmpty) return results;
    }

    return [parseSingle(cleaned, originalRaw: rawText)];
  }

  static JollyIntent? _parseConfirmation(String lowerOrRaw, String rawText) {
    final lower = lowerOrRaw.toLowerCase();
    if (RegExp(r'^(yes|yeah|yep|yup|sure|ok|okay|do it|download it|please|go ahead)\b')
        .hasMatch(lower)) {
      return JollyIntent(type: JollyIntentType.confirmYes, rawText: rawText);
    }
    if (RegExp(r'^(no|nope|nah|cancel|stop|don\x27?t|never mind)\b')
        .hasMatch(lower)) {
      return JollyIntent(type: JollyIntentType.confirmNo, rawText: rawText);
    }
    return null;
  }

  static JollyIntent parseSingle(String text, {String? originalRaw}) {
    final raw = originalRaw ?? text;
    final cleaned = text.trim().replaceFirst(_wakePrefix, '').trim();
    final lower = cleaned.toLowerCase();

    if (lower.isEmpty) {
      return JollyIntent(type: JollyIntentType.unknown, rawText: raw);
    }

    // Shuffle on / off
    if (RegExp(r'\bshuffle\b').hasMatch(lower)) {
      if (RegExp(r'\b(off|disable|stop)\b').hasMatch(lower)) {
        return JollyIntent(type: JollyIntentType.shuffleOff, rawText: raw);
      }
      return JollyIntent(type: JollyIntentType.shuffleOn, rawText: raw);
    }

    // Next / Skip
    if (RegExp(r'\b(skip|next)\b').hasMatch(lower)) {
      return JollyIntent(type: JollyIntentType.next, rawText: raw);
    }

    // Previous / Back
    if (RegExp(r'\b(previous|prev|last song|go back|back)\b').hasMatch(lower)) {
      return JollyIntent(type: JollyIntentType.previous, rawText: raw);
    }

    // Volume set (e.g. "set volume to 60%")
    final volMatch = RegExp(
      r'(?:set\s+)?volume\s+(?:to\s+)?(\d{1,3})\s*%?',
      caseSensitive: false,
    ).firstMatch(lower);
    if (volMatch != null) {
      final pct = int.tryParse(volMatch.group(1)!) ?? 50;
      return JollyIntent(
        type: JollyIntentType.volumeSet,
        value: (pct.clamp(0, 100)) / 100.0,
        rawText: raw,
      );
    }

    // Volume up
    if (RegExp(r'\b(volume up|increase(?: the)? volume|louder|turn(?: it)? up|raise(?: the)? volume)\b')
        .hasMatch(lower)) {
      return JollyIntent(type: JollyIntentType.volumeUp, rawText: raw);
    }

    // Volume down
    if (RegExp(r'\b(volume down|decrease(?: the)? volume|quieter|lower(?: the)? volume|turn(?: it)? down)\b')
        .hasMatch(lower)) {
      return JollyIntent(type: JollyIntentType.volumeDown, rawText: raw);
    }

    // Pause / Stop
    if (RegExp(r'^(pause|stop|hold on|be quiet)(?:\s+(?:the\s+)?(?:music|song|playback))?$')
        .hasMatch(lower)) {
      return JollyIntent(type: JollyIntentType.pause, rawText: raw);
    }

    // Resume
    if (RegExp(r'^(resume|continue|unpause|play)$').hasMatch(lower)) {
      return JollyIntent(type: JollyIntentType.resume, rawText: raw);
    }

    // Explicit download
    final dlMatch = RegExp(
      r'^(?:download|install|save|get)\s+(?:the\s+)?(?:song|track|music)?\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (dlMatch != null) {
      final query = _stripTrailingFiller(dlMatch.group(1)!);
      if (query.isNotEmpty) {
        return JollyIntent(
          type: JollyIntentType.downloadSong,
          query: query,
          rawText: raw,
        );
      }
    }

    // Play <song>
    final playMatch = RegExp(
      r'^(?:play|listen to|put on)\s+(?:the\s+)?(?:song|track|music)?\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(cleaned);
    if (playMatch != null) {
      final query = _stripTrailingFiller(playMatch.group(1)!);
      if (query.isNotEmpty) {
        return JollyIntent(
          type: JollyIntentType.playSong,
          query: query,
          rawText: raw,
        );
      }
    }

    // Help
    if (RegExp(r'\b(help|what can you do|commands)\b').hasMatch(lower)) {
      return JollyIntent(type: JollyIntentType.help, rawText: raw);
    }

    return JollyIntent(type: JollyIntentType.unknown, rawText: raw);
  }

  static String _stripTrailingFiller(String query) {
    return query
        .replaceAll(RegExp(r'\b(please|for me|right now|now)\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'''^["']|["']$'''), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
