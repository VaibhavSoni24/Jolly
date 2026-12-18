import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

class TtsService {
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.52);
      await _tts.setPitch(1.06);
      await _tts.awaitSpeakCompletion(true);
      _ready = true;
    } catch (_) {
      // Safe no-op on unsupported test/headless environments.
    }
  }

  Future<void> speak(String text) async {
    if (kIsWeb) {
      try {
        await _tts.speak(text);
      } catch (_) {}
      return;
    }
    if (!_ready) await init();
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
