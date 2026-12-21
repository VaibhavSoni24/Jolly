import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:jolly/jolly/jolly_orb.dart';
import 'package:jolly/services/jolly_audio_handler.dart';
import 'package:jolly/services/jolly_controller.dart';
import 'package:jolly/src/rust/frb_generated.dart';
import 'package:jolly/theme/jolly_theme.dart';
import 'package:jolly/ui/screens/main_shell.dart';
import 'package:jolly/ui/widgets/jolly_chat_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();

  final audioHandler = await AudioService.init(
    builder: () => JollyAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.jolly.jolly.audio',
      androidNotificationChannelName: 'Jolly Playback',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );

  final controller = JollyController(audioHandler: audioHandler);
  await controller.init();

  runApp(JollyApp(controller: controller));
}

class JollyApp extends StatefulWidget {
  const JollyApp({super.key, required this.controller});

  final JollyController controller;

  @override
  State<JollyApp> createState() => _JollyAppState();
}

class _JollyAppState extends State<JollyApp> {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    widget.controller.onRequestOpenChat = _openChatOverlay;
  }

  void _openChatOverlay() {
    if (widget.controller.isChatOpen) return;
    widget.controller.openChat();
    _navKey.currentState?.push(
      PageRouteBuilder(
        opaque: false,
        pageBuilder: (_, __, ___) =>
            JollyChatOverlay(controller: widget.controller),
        transitionsBuilder: (_, anim, __, child) {
          return FadeTransition(opacity: anim, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jolly',
      debugShowCheckedModeBanner: false,
      theme: JollyTheme.dark,
      navigatorKey: _navKey,
      home: MainShell(controller: widget.controller),
      builder: (context, child) {
        return Stack(
          children: [
            if (child != null) child,
            // Floating mini 3D Jolly orb anchored bottom-right across all screens
            ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) {
                if (widget.controller.isChatOpen) {
                  return const SizedBox.shrink();
                }
                return Positioned(
                  right: 14,
                  bottom: 84,
                  child: JollyOrb(
                    state: widget.controller.jollyState,
                    audioLevel: widget.controller.audioLevel,
                    size: 70,
                    onTap: _openChatOverlay,
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }
}
