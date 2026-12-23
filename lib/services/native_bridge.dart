import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:jolly/src/rust/db.dart';

class NativeBridge {
  static const MethodChannel _method = MethodChannel('com.jolly.jolly/native');
  static const EventChannel _events = EventChannel('com.jolly.jolly/events');

  static Stream<Map<dynamic, dynamic>> get eventStream =>
      _events.receiveBroadcastStream().map((e) => Map<dynamic, dynamic>.from(e as Map));

  static Future<bool> requestRequiredPermissions() async {
    if (!Platform.isAndroid) return true;
    final statuses = await [
      Permission.audio,
      Permission.storage,
      Permission.microphone,
      Permission.notification,
    ].request();
    final hasAudio = (statuses[Permission.audio]?.isGranted ?? false) ||
        (statuses[Permission.storage]?.isGranted ?? false);
    return hasAudio;
  }

  static Future<void> startForegroundService() async {
    if (!Platform.isAndroid) return;
    try {
      await _method.invokeMethod('startForegroundService');
    } catch (_) {}
  }

  static Future<void> stopForegroundService() async {
    if (!Platform.isAndroid) return;
    try {
      await _method.invokeMethod('stopForegroundService');
    } catch (_) {}
  }

  static Future<void> captureCommand() async {
    if (!Platform.isAndroid) return;
    try {
      await _method.invokeMethod('captureCommand');
    } catch (_) {}
  }

  static Future<void> enrollWakeWord() async {
    if (!Platform.isAndroid) return;
    try {
      await _method.invokeMethod('enrollWakeWord');
    } catch (_) {}
  }

  static Future<bool> isWakeWordCalibrated() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _method.invokeMethod<bool>('isWakeWordCalibrated') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> downloadYoutubeAudio({
    required String url,
    required String outputDir,
    required String safeTitle,
  }) async {
    final res = await _method.invokeMethod<Map<dynamic, dynamic>>(
      'downloadYoutubeAudio',
      {
        'url': url,
        'outputDir': outputDir,
        'safeTitle': safeTitle,
      },
    );
    return Map<String, dynamic>.from(res ?? {});
  }

  static Future<String?> consumeInitialShare() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _method.invokeMethod<String>('consumeInitialShare');
    } catch (_) {
      return null;
    }
  }

  static Future<void> scanFile(String path) async {
    if (!Platform.isAndroid) return;
    try {
      await _method.invokeMethod('scanFile', {'path': path});
    } catch (_) {}
  }

  static Future<List<TrackRecord>> scanMediaStore() async {
    if (!Platform.isAndroid) return [];
    final raw = await _method.invokeMethod<List<dynamic>>('scanMediaStore');
    if (raw == null) return [];
    return raw.map((item) {
      final m = Map<String, dynamic>.from(item as Map);
      return TrackRecord(
        id: 0,
        path: m['path'] as String? ?? '',
        title: m['title'] as String? ?? 'Unknown Title',
        artist: m['artist'] as String? ?? 'Unknown Artist',
        album: m['album'] as String? ?? '',
        format: m['format'] as String? ?? '.m4a',
        durationMs: (m['durationMs'] as num?)?.toInt() ?? 0,
        sizeBytes: (m['sizeBytes'] as num?)?.toInt() ?? 0,
        dateAdded: (m['dateAdded'] as num?)?.toInt() ?? 0,
        artPath: m['artPath'] as String?,
        sourceLabel: m['sourceLabel'] as String? ?? 'Local Audio',
      );
    }).where((t) => t.path.isNotEmpty).toList();
  }
}
