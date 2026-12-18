import 'package:flutter_test/flutter_test.dart';
import 'package:jolly/downloader/music_firewall.dart';

void main() {
  group('MusicFirewall', () {
    test('blocks Minecraft gameplay videos', () {
      final verdict = MusicFirewall.evaluate(
        title: 'Minecraft Survival Gameplay Episode 12',
        author: 'GamerChannel',
        duration: const Duration(minutes: 25),
      );
      expect(verdict.allowed, isFalse);
    });

    test('blocks short SFX clips under 45 seconds', () {
      final verdict = MusicFirewall.evaluate(
        title: 'Vine Boom Sound Effect',
        author: 'SFX Hub',
        duration: const Duration(seconds: 4),
      );
      expect(verdict.allowed, isFalse);
    });

    test('allows official music audio', () {
      final verdict = MusicFirewall.evaluate(
        title: 'Glorious Purpose (Official Audio)',
        author: 'Natalie Holt - Topic',
        duration: const Duration(minutes: 3, seconds: 12),
      );
      expect(verdict.allowed, isTrue);
      expect(verdict.confidence, greaterThan(0.8));
    });
  });
}
