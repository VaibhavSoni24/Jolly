import 'package:flutter/material.dart';

import '../../core/theme/jolly_theme.dart';
import '../../library/fuzzy_song_matcher.dart';
import '../../player/player_controller.dart';

class LibraryScreen extends StatefulWidget {
  final PlayerController player;
  final Future<void> Function() onRescan;

  const LibraryScreen({
    super.key,
    required this.player,
    required this.onRescan,
  });

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _query = '';
  bool _scanning = false;

  Future<void> _handleRescan() async {
    setState(() => _scanning = true);
    await widget.onRescan();
    if (mounted) setState(() => _scanning = false);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.player,
      builder: (context, _) {
        final songs = widget.player.songs;
        final filtered = _query.trim().isEmpty
            ? songs
            : songs
                .where(
                  (s) =>
                      FuzzySongMatcher.scoreQuery(
                        FuzzySongMatcher.normalize(_query),
                        s,
                      ) >=
                      0.4,
                )
                .toList();

        return Column(
          children: [
            AppBar(
              title: Text('Library (${songs.length})'),
              actions: [
                if (_scanning)
                  const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: JollyTheme.lime,
                      ),
                    ),
                  )
                else
                  IconButton(
                    tooltip: 'Rescan local storage',
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: _handleRescan,
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        hintText: 'Search local tracks...',
                        prefixIcon: Icon(Icons.search_rounded),
                        contentPadding: EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: JollyTheme.lime,
                      foregroundColor: JollyTheme.background,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                    ),
                    onPressed: songs.isEmpty
                        ? null
                        : () async {
                            await widget.player.setShuffle(true);
                            await widget.player.playSong(songs.first);
                          },
                    icon: const Icon(Icons.shuffle_rounded, size: 18),
                    label: const Text('Shuffle'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text(
                        'No matching songs in local storage.',
                        style: TextStyle(color: JollyTheme.textSecondary),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 150),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final song = filtered[index];
                        final isCurrent =
                            widget.player.currentSong?.id == song.id;
                        return ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: song.artworkBytes != null
                                ? Image.memory(
                                    song.artworkBytes!,
                                    width: 46,
                                    height: 46,
                                    fit: BoxFit.cover,
                                  )
                                : Container(
                                    width: 46,
                                    height: 46,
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
                              color: isCurrent
                                  ? JollyTheme.lime
                                  : JollyTheme.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: JollyTheme.textSecondary,
                            ),
                          ),
                          trailing: isCurrent
                              ? const Icon(
                                  Icons.equalizer_rounded,
                                  color: JollyTheme.lime,
                                )
                              : null,
                          onTap: () => widget.player.playSong(song),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
