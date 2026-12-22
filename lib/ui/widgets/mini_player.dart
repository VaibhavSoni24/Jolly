import 'package:flutter/material.dart';
import 'package:jolly/services/jolly_controller.dart';
import 'package:jolly/theme/jolly_theme.dart';
import 'package:jolly/ui/screens/now_playing_screen.dart';
import 'package:jolly/ui/widgets/track_artwork.dart';

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, required this.controller});

  final JollyController controller;

  @override
  Widget build(BuildContext context) {
    final track = controller.currentTrack;
    if (track == null) return const SizedBox.shrink();

    final player = controller.audioHandler.player;

    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => NowPlayingScreen(controller: controller),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        decoration: BoxDecoration(
          color: JollyColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: JollyColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    TrackArtwork(artPath: track.artPath, size: 42, borderRadius: 8),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: JollyColors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            track.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: JollyColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Mini waveform indicator
                    StreamBuilder<bool>(
                      stream: player.playingStream,
                      builder: (context, snap) {
                        final playing = snap.data ?? false;
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _WaveformIcon(active: playing),
                            const SizedBox(width: 6),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                color: JollyColors.textPrimary,
                                size: 26,
                              ),
                              onPressed: () {
                                if (playing) {
                                  controller.audioHandler.pause();
                                } else {
                                  controller.audioHandler.play();
                                }
                              },
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.skip_next_rounded,
                                color: JollyColors.textPrimary,
                                size: 26,
                              ),
                              onPressed: controller.audioHandler.skipToNext,
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              StreamBuilder<Duration>(
                stream: player.positionStream,
                builder: (context, snap) {
                  final pos = snap.data?.inMilliseconds ?? 0;
                  final total = track.durationMs > 0
                      ? track.durationMs
                      : (player.duration?.inMilliseconds ?? 1);
                  final progress = (pos / total).clamp(0.0, 1.0);
                  return LinearProgressIndicator(
                    value: progress,
                    minHeight: 2.5,
                    backgroundColor: JollyColors.border,
                    valueColor: const AlwaysStoppedAnimation<Color>(JollyColors.lime),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WaveformIcon extends StatefulWidget {
  const _WaveformIcon({required this.active});

  final bool active;

  @override
  State<_WaveformIcon> createState() => _WaveformIconState();
}

class _WaveformIconState extends State<_WaveformIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    );
    if (widget.active) _ctrl.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _WaveformIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!widget.active && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = widget.active ? _ctrl.value : 0.0;
        final bars = widget.active
            ? [
                6.0 + 10.0 * t,
                16.0 - 9.0 * t,
                8.0 + 11.0 * (1.0 - t),
                17.0 - 10.0 * t,
                7.0 + 8.0 * t,
              ]
            : const [5.0, 5.0, 5.0, 5.0, 5.0];
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: bars
              .map(
                (h) => Container(
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  width: 2.5,
                  height: h,
                  decoration: BoxDecoration(
                    color: widget.active ? JollyColors.lime : JollyColors.textMuted,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}
