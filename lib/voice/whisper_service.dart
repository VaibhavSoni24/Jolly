import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

/// Offline speech-to-text powered by the embedded `whisper.cpp` quantized
/// `ggml-base.en-q5_1.bin` model bundled inside `assets/models/`.
class WhisperService {
  static const String modelAssetPath = 'assets/models/ggml-base.en-q5_1.bin';
  static const String modelFileName = 'ggml-base.en-q5_1.bin';

  final WhisperController _controller = WhisperController();
  String? _resolvedModelPath;
  bool _initialized = false;

  bool get isInitialized => _initialized;

  /// Extracts the embedded Whisper GGML model from Flutter assets to local
  /// app storage on first launch so `whisper.cpp` can mmap/read it offline.
  Future<void> initialize() async {
    if (_initialized || kIsWeb) return;
    try {
      final supportDir = await getApplicationSupportDirectory();
      final modelFile = File(p.join(supportDir.path, modelFileName));
      if (!await modelFile.exists()) {
        final data = await rootBundle.load(modelAssetPath);
        await modelFile.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true,
        );
      }
      _resolvedModelPath = modelFile.path;
      _initialized = true;
    } catch (_) {
      _initialized = false;
    }
  }

  /// Transcribes a recorded 16kHz mono WAV file completely offline.
  Future<String> transcribeWav(String wavPath) async {
    if (kIsWeb) return '';
    if (!_initialized) {
      await initialize();
    }
    final modelPath = _resolvedModelPath;
    if (modelPath == null) return '';

    final result = await _controller.transcribe(
      model: WhisperModel.base,
      audioPath: wavPath,
      lang: 'en',
      modelPath: modelPath,
    );
    return (result?.transcription.text ?? '').trim();
  }
}
