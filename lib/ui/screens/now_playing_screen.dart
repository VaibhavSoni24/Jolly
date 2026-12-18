import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/jolly_theme.dart';
import '../../player/player_controller.dart';

class NowPlayingScreen extends StatelessWidget {
  final PlayerController player;

  const NowPlayingScreen({super.key, required this.player});

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString();
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final song = player.currentSong;
        final accent = player.dynamicAccent;
        final totalMs = player.duration.inMilliseconds.toDouble();
        final posMs = player.position.inMilliseconds
            .toDouble()
            .clamp(0.0, totalMs > 0 ? totalMs : 1.0);

        return Scaffold(
          body: AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  accent.withValues(alpha: 0.35),
                  JollyTheme.background,
                  JollyTheme.background,
                ],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.keyboard_arrow_down_rounded,
                              size: 30),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const Text(
                          'NOW PLAYING',
                          style: TextStyle(
                            color: JollyTheme.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.4,
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                    const Spacer(),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: song?.artworkBytes != null
                          ? Image.memory(
                              song!.artworkBytes!,
                              width: 280,
                              height: 280,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              width: 280,
                              height: 280,
                              decoration: BoxDecoration(
                                color: JollyTheme.surfaceElevated,
                                border: Border.all(color: JollyTheme.border),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Icon(
                                Icons.music_note_rounded,
                                size: 96,
                                color: JollyTheme.lime,
                              ),
                            ),
                    ),
                    const Spacer(),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song?.title ?? 'No track selected',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            song?.artist ?? 'Jolly Local Library',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: JollyTheme.textSecondary,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Slider(
                      value: totalMs > 0 ? posMs : 0,
                      max: totalMs > 0 ? totalMs : 1,
                      onChanged: (v) =>
                          player.seek(Duration(milliseconds: v.round())),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _formatDuration(player.position),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Text(
                          _formatDuration(player.duration),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          icon: Icon(
                            Icons.shuffle_rounded,
                            color: player.shuffleEnabled
                                ? JollyTheme.lime
                                : JollyTheme.textSecondary,
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            player.toggleShuffle();
                          },
                        ),
                        IconButton(
                          iconSize: 38,
                          icon: const Icon(Icons.skip_previous_rounded),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            player.previous();
                          },
                        ),
                        Container(
                          width: 68,
                          height: 68,
                          decoration: const BoxDecoration(
                            color: JollyTheme.lime,
                            shape: BoxShape.circle,
                          ),
                          child: IconButton(
                            iconSize: 36,
                            color: JollyTheme.background,
                            icon: Icon(
                              player.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                            ),
                            onPressed: () {
                              HapticFeedback.mediumImpact();
                              player.togglePlayPause();
                            },
                          ),
                        ),
                        IconButton(
                          iconSize: 38,
                          icon: const Icon(Icons.skip_next_rounded),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            player.next();
                          },
                        ),
                        IconButton(
                          icon: Icon(
                            player.volume == 0
                                ? Icons.volume_off_rounded
                                : Icons.volume_up_rounded,
                            color: JollyTheme.textSecondary,
                          ),
                          onPressed: () =>
                              player.setVolume(player.volume > 0 ? 0.0 : 0.85),
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
