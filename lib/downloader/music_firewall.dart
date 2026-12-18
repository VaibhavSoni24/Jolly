class MusicFirewallVerdict {
  final bool allowed;
  final String reason;
  final double confidence;

  const MusicFirewallVerdict({
    required this.allowed,
    required this.reason,
    required this.confidence,
  });
}

/// Strict music-only firewall that prevents Jolly from downloading non-music
/// YouTube videos such as Minecraft gameplay, tutorials, vlogs, or long podcasts.
class MusicFirewall {
  static const Duration minMusicDuration = Duration(seconds: 45);
  static const Duration maxMusicDuration = Duration(minutes: 12);

  static final RegExp _blockedKeywords = RegExp(
    r'\b(gameplay|let\x27?s play|walkthrough|playthrough|speedrun|tutorial|how to|unboxing|review|podcast|full episode|stream vod|livestream|live stream|reaction|reacts to|trailer|teaser|highlights|compilation|minecraft ep|episode \d+|part \d+)\b',
    caseSensitive: false,
  );

  static final RegExp _musicSignals = RegExp(
    r'\b(official audio|official music video|official video|lyrics|lyric video|audio|topic|vevo|soundtrack|ost|theme|remix|acoustic|cover|instrumental|feat\.|ft\.)\b',
    caseSensitive: false,
  );

  static MusicFirewallVerdict evaluate({
    required String title,
    required String author,
    required Duration? duration,
    String description = '',
  }) {
    if (duration != null) {
      if (duration < minMusicDuration) {
        return const MusicFirewallVerdict(
          allowed: false,
          reason: 'Rejected: clip is shorter than 45 seconds (likely a short/SFX).',
          confidence: 0.9,
        );
      }
      if (duration > maxMusicDuration) {
        return const MusicFirewallVerdict(
          allowed: false,
          reason: 'Rejected: video exceeds 12 minutes (likely gameplay, podcast, or mix).',
          confidence: 0.9,
        );
      }
    }

    final combined = '$title $author';
    if (_blockedKeywords.hasMatch(combined)) {
      return MusicFirewallVerdict(
        allowed: false,
        reason: 'Rejected by Music Firewall: "$title" looks like non-music content.',
        confidence: 0.95,
      );
    }

    double score = 0.55;
    if (author.toLowerCase().endsWith('- topic') ||
        author.toLowerCase().contains('vevo') ||
        author.toLowerCase().contains('records')) {
      score += 0.3;
    }
    if (_musicSignals.hasMatch(title) || _musicSignals.hasMatch(description)) {
      score += 0.2;
    }
    if (duration != null &&
        duration >= const Duration(minutes: 1, seconds: 30) &&
        duration <= const Duration(minutes: 7)) {
      score += 0.1;
    }

    return MusicFirewallVerdict(
      allowed: true,
      reason: 'Verified as music audio.',
      confidence: score.clamp(0.0, 1.0),
    );
  }
}
