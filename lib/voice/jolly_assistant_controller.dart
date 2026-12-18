import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../core/models/jolly_intent.dart';
import '../downloader/youtube_downloader.dart';
import '../library/fuzzy_song_matcher.dart';
import '../library/library_scanner.dart';
import '../player/player_controller.dart';
import '../ui/widgets/jolly_orb.dart';
import 'intent_parser.dart';
import 'tts_service.dart';
import 'wake_word_bridge.dart';
import 'whisper_service.dart';

class ChatMessage {
  final bool isUser;
  final String text;
  final DateTime timestamp;

  ChatMessage({
    required this.isUser,
    required this.text,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

class JollyAssistantController extends ChangeNotifier {
  final PlayerController _player;
  final LibraryScanner _scanner;
  final YoutubeDownloader _downloader;
  final WhisperService _whisper;
  final TtsService _tts;
  final WakeWordBridge _wakeWord;
  final AudioRecorder _recorder = AudioRecorder();

  JollyState _orbState = JollyState.idle;
  double _audioLevel = 0.0;
  bool _wakeWordActive = false;
  String _liveStatus = 'Tap Jolly or say "Hey Jolly"';
  YoutubeCandidate? _pendingDownload;

  final List<ChatMessage> _messages = [
    ChatMessage(
      isUser: false,
      text:
          'Hi! I\'m Jolly. Say "Hey Jolly, play..." or type a command below. Everything runs offline on your device.',
    ),
  ];

  JollyAssistantController({
    required PlayerController player,
    required LibraryScanner scanner,
    required YoutubeDownloader downloader,
    required WhisperService whisper,
    required TtsService tts,
    required WakeWordBridge wakeWord,
  })  : _player = player,
        _scanner = scanner,
        _downloader = downloader,
        _whisper = whisper,
        _tts = tts,
        _wakeWord = wakeWord;

  JollyState get orbState => _orbState;
  double get audioLevel => _audioLevel;
  bool get wakeWordActive => _wakeWordActive;
  String get liveStatus => _liveStatus;
  YoutubeCandidate? get pendingDownload => _pendingDownload;
  List<ChatMessage> get messages => List.unmodifiable(_messages);

  Future<void> initialize() async {
    await _tts.init();
    await _whisper.initialize();
    _wakeWord.listen(
      onWakeWordDetected: () => triggerVoiceCapture(fromWakeWord: true),
      onAudioLevel: (lvl) {
        if (_orbState == JollyState.listening) {
          _audioLevel = lvl;
          notifyListeners();
        }
      },
    );
  }

  Future<void> toggleWakeWordService() async {
    if (_wakeWordActive) {
      await _wakeWord.stopService();
      _wakeWordActive = false;
      _liveStatus = 'Background wake-word paused';
    } else {
      final micGranted = await Permission.microphone.request().isGranted;
      if (!micGranted) {
        _setErrorState('Microphone permission is required for "Hey Jolly".');
        return;
      }
      final started = await _wakeWord.startService();
      _wakeWordActive = started;
      _liveStatus = started
          ? 'Listening in background for "Hey Jolly"'
          : 'Tap Jolly to speak';
    }
    notifyListeners();
  }

  /// Triggered when the user taps the Jolly orb or says "Hey Jolly".
  Future<void> triggerVoiceCapture({bool fromWakeWord = false}) async {
    if (_orbState == JollyState.listening || _orbState == JollyState.thinking) {
      return;
    }

    if (!kIsWeb) {
      final micStatus = await Permission.microphone.request();
      if (!micStatus.isGranted) {
        _setErrorState('Microphone permission needed.');
        return;
      }
    }

    await _player.duckForVoice();
    _orbState = JollyState.listening;
    _liveStatus = fromWakeWord ? 'Hey! Listening...' : 'Listening...';
    notifyListeners();

    String transcript = '';
    try {
      if (!kIsWeb && await _recorder.hasPermission()) {
        final tempDir = await getTemporaryDirectory();
        final wavPath = p.join(tempDir.path, 'jolly_cmd.wav');
        await _recorder.start(
          const RecordConfig(
            encoder: AudioEncoder.wav,
            sampleRate: 16000,
            numChannels: 1,
          ),
          path: wavPath,
        );

        final ampSub = _recorder
            .onAmplitudeChanged(const Duration(milliseconds: 90))
            .listen((amp) {
          final norm = ((amp.current + 50.0) / 50.0).clamp(0.0, 1.0);
          _audioLevel = norm;
          notifyListeners();
        });

        await Future<void>.delayed(const Duration(milliseconds: 4200));
        await ampSub.cancel();
        final recordedPath = await _recorder.stop();

        _orbState = JollyState.thinking;
        _audioLevel = 0.0;
        _liveStatus = 'Understanding...';
        notifyListeners();

        if (recordedPath != null && await File(recordedPath).exists()) {
          transcript = await _whisper.transcribeWav(recordedPath);
        }
      }
    } catch (_) {
      transcript = '';
    } finally {
      await _player.unduckAfterVoice();
    }

    if (transcript.isEmpty) {
      await _respondWithError("I didn't quite get that. Please say it again.");
      return;
    }

    await handleCommand(transcript, speakResponses: true);
  }

  /// Processes a command from either Whisper voice transcription or the text chat.
  Future<void> handleCommand(
    String text, {
    bool speakResponses = false,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    _messages.add(ChatMessage(isUser: true, text: trimmed));
    _orbState = JollyState.thinking;
    notifyListeners();

    final intents = IntentParser.parseMulti(
      trimmed,
      awaitingConfirmation: _pendingDownload != null,
    );

    for (final intent in intents) {
      await _executeIntent(intent, speakResponses: speakResponses);
    }

    if (_orbState == JollyState.thinking) {
      _orbState = JollyState.idle;
      _liveStatus = 'Tap Jolly or say "Hey Jolly"';
    }
    notifyListeners();
  }

  Future<void> confirmPendingDownload(bool accepted) async {
    if (_pendingDownload == null) return;
    await _executeIntent(
      JollyIntent(
        type: accepted ? JollyIntentType.confirmYes : JollyIntentType.confirmNo,
        rawText: accepted ? 'yes' : 'no',
      ),
      speakResponses: false,
    );
  }

  Future<void> _executeIntent(
    JollyIntent intent, {
    required bool speakResponses,
  }) async {
    switch (intent.type) {
      case JollyIntentType.playSong:
        final query = intent.query ?? '';
        final match = FuzzySongMatcher.findBestMatch(query, _player.songs);
        if (match != null) {
          await _player.playSong(match.song);
          await _reply('Playing ${match.song.title}.', speak: speakResponses);
        } else {
          await _offerYoutubeDownload(query, speak: speakResponses);
        }
        break;

      case JollyIntentType.downloadSong:
        await _offerYoutubeDownload(intent.query ?? '', speak: speakResponses);
        break;

      case JollyIntentType.confirmYes:
        final candidate = _pendingDownload;
        _pendingDownload = null;
        if (candidate == null) {
          await _reply('Nothing is waiting to be downloaded.',
              speak: speakResponses);
          return;
        }
        await _downloadAndPlay(candidate, speak: speakResponses);
        break;

      case JollyIntentType.confirmNo:
        _pendingDownload = null;
        await _reply('Okay, cancelled.', speak: speakResponses);
        break;

      case JollyIntentType.resume:
        await _player.play();
        await _reply('Resumed playback.', speak: speakResponses);
        break;

      case JollyIntentType.pause:
        await _player.pause();
        await _reply('Paused.', speak: speakResponses);
        break;

      case JollyIntentType.next:
        await _player.next();
        await _reply(
          'Skipped to ${_player.currentSong?.title ?? 'next track'}.',
          speak: speakResponses,
        );
        break;

      case JollyIntentType.previous:
        await _player.previous();
        await _reply(
          'Playing ${_player.currentSong?.title ?? 'previous track'}.',
          speak: speakResponses,
        );
        break;

      case JollyIntentType.shuffleOn:
        await _player.setShuffle(true);
        await _reply('Shuffle turned on.', speak: speakResponses);
        break;

      case JollyIntentType.shuffleOff:
        await _player.setShuffle(false);
        await _reply('Shuffle turned off.', speak: speakResponses);
        break;

      case JollyIntentType.volumeUp:
        await _player.adjustVolume(0.15);
        await _reply(
          'Volume set to ${(_player.volume * 100).round()}%.',
          speak: speakResponses,
        );
        break;

      case JollyIntentType.volumeDown:
        await _player.adjustVolume(-0.15);
        await _reply(
          'Volume set to ${(_player.volume * 100).round()}%.',
          speak: speakResponses,
        );
        break;

      case JollyIntentType.volumeSet:
        await _player.setVolume(intent.value ?? 0.5);
        await _reply(
          'Volume set to ${(_player.volume * 100).round()}%.',
          speak: speakResponses,
        );
        break;

      case JollyIntentType.help:
        await _reply(
          'Try: "Play Flower in a Hurricane", "Turn on shuffle and skip", "Increase volume", or "Pause".',
          speak: speakResponses,
        );
        break;

      case JollyIntentType.unknown:
        await _respondWithError(
          "I didn't quite get that. Please say it again.",
          speak: speakResponses,
        );
        break;
    }
  }

  Future<void> _offerYoutubeDownload(
    String query, {
    required bool speak,
  }) async {
    if (query.isEmpty) {
      await _respondWithError("I didn't quite get that. Please say it again.",
          speak: speak);
      return;
    }
    _liveStatus = 'Searching music for "$query"...';
    notifyListeners();

    try {
      final results = await _downloader.searchMusic(query);
      final allowed = results.where((c) => c.verdict.allowed).firstOrNull;
      if (allowed == null) {
        await _reply(
          'I could not find a verified music track for "$query" (non-music videos were blocked by the Music Firewall).',
          speak: speak,
        );
        return;
      }
      _pendingDownload = allowed;
      await _reply(
        'This song is not on your device. I found "${allowed.title}" by ${allowed.author}. Do you want me to download it?',
        speak: speak,
      );
    } catch (_) {
      await _reply(
        'Could not search YouTube right now. Check your internet connection.',
        speak: speak,
      );
    }
  }

  Future<void> _downloadAndPlay(
    YoutubeCandidate candidate, {
    required bool speak,
  }) async {
    _orbState = JollyState.thinking;
    _liveStatus = 'Downloading ${candidate.title}...';
    notifyListeners();

    try {
      await _downloader.downloadAudio(candidate);
      final updated = await _scanner.scanAndCache();
      await _player.loadLibrary(updated);
      final match = FuzzySongMatcher.findBestMatch(candidate.title, updated);
      if (match != null) {
        await _player.playSong(match.song);
      }
      await _reply('Downloaded and playing ${candidate.title}.', speak: speak);
    } catch (e) {
      await _respondWithError('Download failed: $e', speak: speak);
    }
  }

  Future<void> _reply(String text, {bool speak = false}) async {
    _messages.add(ChatMessage(isUser: false, text: text));
    _orbState = speak ? JollyState.speaking : JollyState.hi;
    _liveStatus = text;
    notifyListeners();

    if (speak) {
      await _tts.speak(text);
    } else {
      await Future<void>.delayed(const Duration(milliseconds: 900));
    }
    _orbState = JollyState.idle;
    notifyListeners();
  }

  Future<void> _respondWithError(String text, {bool speak = true}) async {
    _messages.add(ChatMessage(isUser: false, text: text));
    _setErrorState(text);
    if (speak) {
      await _tts.speak(text);
    } else {
      await Future<void>.delayed(const Duration(milliseconds: 1100));
    }
    _orbState = JollyState.idle;
    notifyListeners();
  }

  void _setErrorState(String message) {
    _orbState = JollyState.error;
    _liveStatus = message;
    notifyListeners();
  }

  @override
  void dispose() {
    _recorder.dispose();
    _wakeWord.dispose();
    super.dispose();
  }
}
