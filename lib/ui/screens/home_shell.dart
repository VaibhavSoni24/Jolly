import 'package:flutter/material.dart';

import '../../core/theme/jolly_theme.dart';
import '../../downloader/youtube_downloader.dart';
import '../../player/player_controller.dart';
import '../../voice/jolly_assistant_controller.dart';
import '../widgets/jolly_chat_sheet.dart';
import '../widgets/jolly_orb.dart';
import '../widgets/mini_player.dart';
import 'home_screen.dart';
import 'import_screen.dart';
import 'library_screen.dart';

class HomeShell extends StatefulWidget {
  final PlayerController player;
  final JollyAssistantController assistant;
  final YoutubeDownloader downloader;
  final Future<void> Function() onRescan;
  final String? sharedYoutubeUrl;

  const HomeShell({
    super.key,
    required this.player,
    required this.assistant,
    required this.downloader,
    required this.onRescan,
    this.sharedYoutubeUrl,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    if (widget.sharedYoutubeUrl != null &&
        widget.sharedYoutubeUrl!.isNotEmpty) {
      _tabIndex = 2;
    }
  }

  void _openChatSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => JollyChatSheet(assistant: widget.assistant),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(
        player: widget.player,
        assistant: widget.assistant,
        onOpenChat: _openChatSheet,
      ),
      LibraryScreen(
        player: widget.player,
        onRescan: widget.onRescan,
      ),
      ImportScreen(
        downloader: widget.downloader,
        onDownloaded: widget.onRescan,
        initialUrl: widget.sharedYoutubeUrl,
      ),
    ];

    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(index: _tabIndex, children: screens),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ListenableBuilder(
              listenable: widget.player,
              builder: (_, __) => MiniPlayer(player: widget.player),
            ),
          ),
          // Pure-white 3D frosted-crystal Jolly orb in the bottom-right corner
          Positioned(
            right: 12,
            bottom: 10,
            child: ListenableBuilder(
              listenable: widget.assistant,
              builder: (_, __) => Tooltip(
                message: 'Tap to talk • Long-press for chat',
                child: JollyOrb(
                  state: widget.assistant.orbState,
                  audioLevel: widget.assistant.audioLevel,
                  size: 64,
                  onTap: () => widget.assistant.triggerVoiceCapture(),
                  onLongPress: _openChatSheet,
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: JollyTheme.border)),
        ),
        child: BottomNavigationBar(
          currentIndex: _tabIndex,
          onTap: (i) => setState(() => _tabIndex = i),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.library_music_rounded),
              label: 'Library',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.download_for_offline_rounded),
              label: 'Import',
            ),
          ],
        ),
      ),
    );
  }
}
