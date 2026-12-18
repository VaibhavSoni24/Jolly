import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/jolly_theme.dart';
import '../../player/player_controller.dart';
import '../screens/now_playing_screen.dart';

class MiniPlayer extends StatelessWidget {
  final PlayerController player;

  const MiniPlayer({super.key, required this.player});

  @override
  Widget build(BuildContext context) {
    final song = player.currentSong;
    if (song == null) return const SizedBox.shrink();

    final progress = player.duration.inMilliseconds > 0
        ? (player.position.inMilliseconds / player.duration.inMilliseconds)
            .clamp(0.0, 1.0)
        : 0.0;

    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => NowPlayingScreen(player: player),
          ),
        );
      },
      onHorizontalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (v < -250) {
          HapticFeedback.lightImpact();
          player.next();
        } else if (v > 250) {
          HapticFeedback.lightImpact();
          player.previous();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        margin: const EdgeInsets.fromLTRB(12, 0, 84, 10),
        decoration: BoxDecoration(
          color: Color.lerp(JollyTheme.surfaceElevated, player.dynamicAccent, 0.14),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: player.dynamicAccent.withValues(alpha: 0.3),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: song.artworkBytes != null
                        ? Image.memory(
                            song.artworkBytes!,
                            width: 42,
                            height: 42,
                            fit: BoxFit.cover,
                          )
                        : Container(
                            width: 42,
                            height: 42,
                            color: JollyTheme.surface,
                            child: const Icon(
                              Icons.music_note_rounded,
                              color: JollyTheme.lime,
                            ),
                          ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: JollyTheme.textPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: JollyTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      player.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: JollyTheme.textPrimary,
                    ),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      player.togglePlayPause();
                    },
                  ),
                ],
              ),
            ),
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(14),
              ),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 2.5,
                backgroundColor: Colors.white10,
                valueColor: const AlwaysStoppedAnimation<Color>(JollyTheme.lime),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
