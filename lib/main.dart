import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'core/theme/jolly_theme.dart';
import 'downloader/youtube_downloader.dart';
import 'library/library_database.dart';
import 'library/library_scanner.dart';
import 'player/jolly_audio_handler.dart';
import 'player/player_controller.dart';
import 'ui/screens/home_shell.dart';
import 'voice/jolly_assistant_controller.dart';
import 'voice/tts_service.dart';
import 'voice/wake_word_bridge.dart';
import 'voice/whisper_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  JollyAudioHandler? audioHandler;
  if (!kIsWeb) {
    try {
      audioHandler = await AudioService.init(
        builder: () => JollyAudioHandler(),
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.jolly.music.playback',
          androidNotificationChannelName: 'Jolly Playback',
          androidNotificationOngoing: true,
          androidStopForegroundOnPause: true,
        ),
      );
    } catch (_) {
      audioHandler = null;
    }
  }

  String? sharedUrl;
  if (!kIsWeb) {
    try {
      final initialMedia =
          await ReceiveSharingIntent.instance.getInitialMedia();
      if (initialMedia.isNotEmpty) {
        sharedUrl = initialMedia.first.path;
      }
    } catch (_) {}
  }

  final db = LibraryDatabase();
  final scanner = LibraryScanner(db);
  final downloader = YoutubeDownloader(scanner);
  final player = PlayerController(audioHandler);
  final assistant = JollyAssistantController(
    player: player,
    scanner: scanner,
    downloader: downloader,
    whisper: WhisperService(),
    tts: TtsService(),
    wakeWord: WakeWordBridge(),
  );

  runApp(
    JollyApp(
      player: player,
      scanner: scanner,
      downloader: downloader,
      assistant: assistant,
      sharedYoutubeUrl: sharedUrl,
    ),
  );
}

class JollyApp extends StatefulWidget {
  final PlayerController player;
  final LibraryScanner scanner;
  final YoutubeDownloader downloader;
  final JollyAssistantController assistant;
  final String? sharedYoutubeUrl;

  const JollyApp({
    super.key,
    required this.player,
    required this.scanner,
    required this.downloader,
    required this.assistant,
    this.sharedYoutubeUrl,
  });

  @override
  State<JollyApp> createState() => _JollyAppState();
}

class _JollyAppState extends State<JollyApp> {
  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await widget.assistant.initialize();
    await _rescanLibrary();
  }

  Future<void> _rescanLibrary() async {
    final songs = await widget.scanner.scanAndCache();
    await widget.player.loadLibrary(songs);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jolly',
      debugShowCheckedModeBanner: false,
      theme: JollyTheme.darkTheme,
      home: HomeShell(
        player: widget.player,
        assistant: widget.assistant,
        downloader: widget.downloader,
        onRescan: _rescanLibrary,
        sharedYoutubeUrl: widget.sharedYoutubeUrl,
      ),
    );
  }
}
