import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Platform-channel bridge to the native Android Foreground Service that runs
/// `openWakeWord` (.tflite) + `AcousticEchoCanceler` + `NoiseSuppressor`
/// continuously while Jolly is active (and shuts down when swiped from Recents).
class WakeWordBridge {
  static const MethodChannel _channel =
      MethodChannel('com.jolly.music/wake_word');
  static const EventChannel _events =
      EventChannel('com.jolly.music/wake_word_events');

  StreamSubscription<dynamic>? _sub;

  Future<bool> startService() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('startWakeWordService');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopService() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('stopWakeWordService');
    } catch (_) {}
  }

  void listen({
    required VoidCallback onWakeWordDetected,
    void Function(double level)? onAudioLevel,
  }) {
    if (kIsWeb || !Platform.isAndroid) return;
    _sub?.cancel();
    _sub = _events.receiveBroadcastStream().listen((event) {
      if (event is Map) {
        final type = event['type'];
        if (type == 'wake_word') {
          onWakeWordDetected();
        } else if (type == 'audio_level') {
          final level = (event['level'] as num?)?.toDouble() ?? 0.0;
          onAudioLevel?.call(level.clamp(0.0, 1.0));
        }
      }
    }, onError: (_) {});
  }

  void dispose() {
    _sub?.cancel();
  }
}
