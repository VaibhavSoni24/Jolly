import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:jolly/services/jolly_controller.dart';
import 'package:jolly/theme/jolly_theme.dart';
import 'package:jolly/ui/screens/home_screen.dart';
import 'package:jolly/ui/screens/playlists_screen.dart';
import 'package:jolly/ui/widgets/mini_player.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.controller});

  final JollyController controller;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tabIndex = 0;
  final GlobalKey<HomeScreenState> _homeKey = GlobalKey<HomeScreenState>();
  final GlobalKey<PlaylistsScreenState> _playlistsKey =
      GlobalKey<PlaylistsScreenState>();

  Future<void> _handleBack() async {
    if (_tabIndex == 1) {
      if (_playlistsKey.currentState?.closeSearchIfOpen() == true) {
        return;
      }
      setState(() => _tabIndex = 0);
      return;
    }
    if (_homeKey.currentState?.closeSearchIfOpen() == true) {
      return;
    }
    await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBack();
        }
      },
      child: Scaffold(
        backgroundColor: JollyColors.bg,
        body: IndexedStack(
          index: _tabIndex,
          children: [
            HomeScreen(key: _homeKey, controller: widget.controller),
            PlaylistsScreen(key: _playlistsKey, controller: widget.controller),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) => MiniPlayer(controller: widget.controller),
            ),
            Container(
              decoration: const BoxDecoration(
                color: JollyColors.surface,
                border: Border(top: BorderSide(color: JollyColors.border)),
              ),
              child: BottomNavigationBar(
                currentIndex: _tabIndex,
                onTap: (i) => setState(() => _tabIndex = i),
                backgroundColor: Colors.transparent,
                elevation: 0,
                selectedItemColor: JollyColors.lime,
                unselectedItemColor: JollyColors.textSecondary,
                selectedFontSize: 12,
                unselectedFontSize: 12,
                items: const [
                  BottomNavigationBarItem(
                    icon: Icon(Icons.home_outlined),
                    activeIcon: Icon(Icons.home_rounded),
                    label: 'Home',
                  ),
                  BottomNavigationBarItem(
                    icon: Icon(Icons.queue_music_outlined),
                    activeIcon: Icon(Icons.queue_music_rounded),
                    label: 'Playlists',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
