import 'dart:io';

import 'package:flutter/material.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:jolly/services/jolly_audio_handler.dart';
import 'package:jolly/services/jolly_controller.dart';
import 'package:jolly/theme/jolly_theme.dart';
import 'package:jolly/ui/widgets/track_artwork.dart';

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key, required this.controller});

  final JollyController controller;

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  Color _ambientColor = const Color(0xFF283422);
  String? _lastArtPath;

  @override
  void initState() {
    super.initState();
    _updatePalette();
  }

  Future<void> _updatePalette() async {
    final art = widget.controller.currentTrack?.artPath;
    if (art == _lastArtPath) return;
    _lastArtPath = art;
    if (art == null || !File(art).existsSync()) {
      if (mounted) setState(() => _ambientColor = const Color(0xFF283422));
      return;
    }
    try {
      final pal = await PaletteGenerator.fromImageProvider(
        FileImage(File(art)),
        maximumColorCount: 8,
      );
      if (mounted) {
        setState(() {
          _ambientColor = pal.dominantColor?.color ?? const Color(0xFF283422);
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final track = widget.controller.currentTrack;
        if (track?.artPath != _lastArtPath) {
          _updatePalette();
        }
        final player = widget.controller.audioHandler.player;

        return Scaffold(
          backgroundColor: JollyColors.bg,
          body: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  _ambientColor.withValues(alpha: 0.42),
                  JollyColors.bg,
                  JollyColors.bg,
                ],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    // Top bar
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const Text(
                          'Now Playing',
                          style: TextStyle(
                            color: JollyColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        PopupMenuButton<String>(
                          color: JollyColors.surfaceElevated,
                          onSelected: (v) async {
                            if (v == 'ignore' && track != null) {
                              await widget.controller.ignoreTrack(track);
                              if (context.mounted) Navigator.of(context).pop();
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'ignore',
                              child: Text('Not a song'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const Spacer(),
                    // Large rounded-square album art
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.55),
                            blurRadius: 28,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      child: TrackArtwork(
                        artPath: track?.artPath,
                        size: MediaQuery.of(context).size.width - 68,
                        borderRadius: 24,
                      ),
                    ),
                    const Spacer(),
                    // Title, artist, format
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track?.title ?? 'Nothing playing',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: JollyColors.textPrimary,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                track?.artist ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: JollyColors.textSecondary,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (track != null)
                          Text(
                            track.format,
                            style: const TextStyle(
                              color: JollyColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    // Lime scrubbable progress bar
                    StreamBuilder<Duration>(
                      stream: player.positionStream,
                      builder: (context, snap) {
                        final pos = snap.data ?? Duration.zero;
                        final totalMs = track?.durationMs ??
                            (player.duration?.inMilliseconds ?? 1);
                        final maxMs = totalMs > 0 ? totalMs.toDouble() : 1.0;
                        final curMs = pos.inMilliseconds.toDouble().clamp(0.0, maxMs);

                        return Column(
                          children: [
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                activeTrackColor: JollyColors.lime,
                                inactiveTrackColor: JollyColors.border,
                                thumbColor: JollyColors.lime,
                                trackHeight: 4,
                                thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 7),
                                overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 14),
                              ),
                              child: Slider(
                                value: curMs,
                                min: 0,
                                max: maxMs,
                                onChanged: (v) {
                                  widget.controller.audioHandler
                                      .seek(Duration(milliseconds: v.round()));
                                },
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    formatDuration(pos.inMilliseconds),
                                    style: const TextStyle(
                                        color: JollyColors.textSecondary, fontSize: 12),
                                  ),
                                  Text(
                                    formatDuration(maxMs.round()),
                                    style: const TextStyle(
                                        color: JollyColors.textSecondary, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    // Playback controls
                    StreamBuilder<bool>(
                      stream: player.playingStream,
                      builder: (context, snap) {
                        final playing = snap.data ?? false;
                        final shuffleOn = widget.controller.audioHandler.shuffleEnabled;
                        final repeat = widget.controller.audioHandler.repeatMode;

                        return Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton(
                              icon: Icon(
                                Icons.shuffle_rounded,
                                color: shuffleOn
                                    ? JollyColors.lime
                                    : JollyColors.textSecondary,
                                size: 26,
                              ),
                              onPressed: () async {
                                await widget.controller.audioHandler
                                    .setShuffle(!shuffleOn);
                                setState(() {});
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.skip_previous_rounded, size: 36),
                              onPressed: widget.controller.audioHandler.skipToPrevious,
                            ),
                            GestureDetector(
                              onTap: () {
                                if (playing) {
                                  widget.controller.audioHandler.pause();
                                } else {
                                  widget.controller.audioHandler.play();
                                }
                              },
                              child: Container(
                                width: 68,
                                height: 68,
                                decoration: const BoxDecoration(
                                  color: JollyColors.lime,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  color: JollyColors.bg,
                                  size: 36,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.skip_next_rounded, size: 36),
                              onPressed: widget.controller.audioHandler.skipToNext,
                            ),
                            IconButton(
                              icon: Icon(
                                repeat == JollyRepeatMode.one
                                    ? Icons.repeat_one_rounded
                                    : Icons.repeat_rounded,
                                color: repeat != JollyRepeatMode.off
                                    ? JollyColors.lime
                                    : JollyColors.textSecondary,
                                size: 26,
                              ),
                              onPressed: () async {
                                await widget.controller.audioHandler.cycleRepeatMode();
                                setState(() {});
                              },
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 36),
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
