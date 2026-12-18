import 'package:flutter/material.dart';

import '../../core/theme/jolly_theme.dart';
import '../../player/player_controller.dart';
import '../../voice/jolly_assistant_controller.dart';

class HomeScreen extends StatelessWidget {
  final PlayerController player;
  final JollyAssistantController assistant;
  final VoidCallback onOpenChat;

  const HomeScreen({
    super.key,
    required this.player,
    required this.assistant,
    required this.onOpenChat,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([player, assistant]),
      builder: (context, _) {
        final recent = player.songs.take(8).toList();
        return CustomScrollView(
          slivers: [
            SliverAppBar(
              floating: true,
              title: const Text('Jolly'),
              actions: [
                IconButton(
                  tooltip: 'Open Jolly Chat',
                  icon: const Icon(Icons.chat_bubble_outline_rounded,
                      color: JollyTheme.lime),
                  onPressed: onOpenChat,
                ),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 150),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _HandsFreeCard(assistant: assistant),
                  const SizedBox(height: 16),
                  const Text(
                    'Quick Voice & Chat Commands',
                    style: TextStyle(
                      color: JollyTheme.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      'Turn on shuffle and skip',
                      'Increase volume',
                      'Pause',
                      'Resume',
                    ]
                        .map(
                          (cmd) => ActionChip(
                            backgroundColor: JollyTheme.surface,
                            side: const BorderSide(color: JollyTheme.border),
                            label: Text(cmd),
                            onPressed: () => assistant.handleCommand(cmd),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Recent Local Tracks',
                        style: TextStyle(
                          color: JollyTheme.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        '${player.songs.length} songs',
                        style: const TextStyle(color: JollyTheme.textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (recent.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: JollyTheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: JollyTheme.border),
                      ),
                      child: const Text(
                        'No local audio files found yet. Add MP3/M4A files to Downloads/Jolly or use the Import tab to download music.',
                        style: TextStyle(color: JollyTheme.textSecondary),
                      ),
                    )
                  else
                    ...recent.map(
                      (song) => ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: song.artworkBytes != null
                              ? Image.memory(
                                  song.artworkBytes!,
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                )
                              : Container(
                                  width: 48,
                                  height: 48,
                                  color: JollyTheme.surfaceElevated,
                                  child: const Icon(
                                    Icons.music_note_rounded,
                                    color: JollyTheme.lime,
                                  ),
                                ),
                        ),
                        title: Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: player.currentSong?.id == song.id
                                ? JollyTheme.lime
                                : JollyTheme.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              const TextStyle(color: JollyTheme.textSecondary),
                        ),
                        onTap: () => player.playSong(song),
                      ),
                    ),
                ]),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _HandsFreeCard extends StatelessWidget {
  final JollyAssistantController assistant;

  const _HandsFreeCard({required this.assistant});

  @override
  Widget build(BuildContext context) {
    final active = assistant.wakeWordActive;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: active ? JollyTheme.limeSoft : JollyTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: active ? JollyTheme.lime : JollyTheme.border,
        ),
      ),
      child: Row(
        children: [
          Icon(
            active ? Icons.hearing_rounded : Icons.mic_none_rounded,
            color: active ? JollyTheme.lime : JollyTheme.textSecondary,
            size: 28,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Hands-Free "Hey Jolly"',
                  style: TextStyle(
                    color: JollyTheme.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  active
                      ? 'Active with screen off • Swipe Jolly away from Recents to stop'
                      : 'Runs offline with echo cancellation while Jolly is open',
                  style: const TextStyle(
                    color: JollyTheme.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: active,
            activeThumbColor: JollyTheme.lime,
            onChanged: (_) => assistant.toggleWakeWordService(),
          ),
        ],
      ),
    );
  }
}
