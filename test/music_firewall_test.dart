import 'package:flutter_test/flutter_test.dart';
import 'package:jolly/services/youtube_downloader.dart';

void main() {
  group('MusicFirewall', () {
    test('allows Topic / official audio music tracks with no duration cap', () {
      final res = MusicFirewall.evaluate(
        title: '1 Hour Lofi Hip Hop Mix - Beats to Study',
        author: 'Lofi Girl - Topic',
        description: 'Provided to YouTube by Lofi Records',
      );
      expect(res.allowed, isTrue);
    });

    test('blocks gameplay and vlog videos', () {
      final gameplay = MusicFirewall.evaluate(
        title: 'Elden Ring Boss Fight Gameplay Walkthrough Part 4',
        author: 'GamerChannel',
        description: 'Full playthrough on PC',
      );
      expect(gameplay.allowed, isFalse);

      final vlog = MusicFirewall.evaluate(
        title: 'My Morning Routine Vlog in Tokyo',
        author: 'TravelDaily',
        description: 'Subscribe to my vlog!',
      );
      expect(vlog.allowed, isFalse);
    });
  });
}
