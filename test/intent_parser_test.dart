import 'package:flutter_test/flutter_test.dart';
import 'package:jolly/core/models/jolly_intent.dart';
import 'package:jolly/voice/intent_parser.dart';

void main() {
  group('IntentParser', () {
    test('parses wake-word prefixed play command', () {
      final intents = IntentParser.parseMulti(
        'Hey Jolly, play Flower in a Hurricane from GTA 6',
      );
      expect(intents, hasLength(1));
      expect(intents.first.type, JollyIntentType.playSong);
      expect(intents.first.query, 'Flower in a Hurricane from GTA 6');
    });

    test('parses compound shuffle and skip command', () {
      final intents = IntentParser.parseMulti(
        'Hey Jolly, turn on shuffle and skip this music',
      );
      expect(intents, hasLength(2));
      expect(intents[0].type, JollyIntentType.shuffleOn);
      expect(intents[1].type, JollyIntentType.next);
    });

    test('parses volume adjustments and percentage', () {
      expect(
        IntentParser.parseSingle('increase the volume').type,
        JollyIntentType.volumeUp,
      );
      expect(
        IntentParser.parseSingle('decrease volume').type,
        JollyIntentType.volumeDown,
      );
      final setVol = IntentParser.parseSingle('set volume to 65%');
      expect(setVol.type, JollyIntentType.volumeSet);
      expect(setVol.value, closeTo(0.65, 0.001));
    });

    test('parses download confirmation when awaiting', () {
      final yes = IntentParser.parseMulti('yes please', awaitingConfirmation: true);
      expect(yes.first.type, JollyIntentType.confirmYes);

      final no = IntentParser.parseMulti('no thanks', awaitingConfirmation: true);
      expect(no.first.type, JollyIntentType.confirmNo);
    });

    test('returns unknown for unrecognized chatter', () {
      final intents = IntentParser.parseMulti('open youtube app');
      expect(intents.first.type, JollyIntentType.unknown);
    });
  });
}
