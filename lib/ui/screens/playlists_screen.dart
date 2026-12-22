import 'package:flutter/material.dart';
import 'package:jolly/services/jolly_controller.dart';
import 'package:jolly/src/rust/db.dart';
import 'package:jolly/theme/jolly_theme.dart';
import 'package:jolly/ui/screens/playlist_detail_screen.dart';
import 'package:jolly/ui/widgets/create_playlist_sheet.dart';
import 'package:jolly/ui/widgets/track_artwork.dart';

class PlaylistsScreen extends StatefulWidget {
  const PlaylistsScreen({super.key, required this.controller});

  final JollyController controller;

  @override
  State<PlaylistsScreen> createState() => PlaylistsScreenState();
}

class PlaylistsScreenState extends State<PlaylistsScreen> {
  String _search = '';
  bool _searching = false;

  bool closeSearchIfOpen() {
    if (!_searching) return false;
    setState(() {
      _searching = false;
      _search = '';
    });
    return true;
  }

  void _openCreateModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CreatePlaylistSheet(controller: widget.controller),
    );
  }

  void _openPlaylist(PlaylistRecord playlist) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlaylistDetailScreen(
          controller: widget.controller,
          playlist: playlist,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final playlists = widget.controller.playlists.where((p) {
          if (_search.isEmpty) return true;
          return p.name.toLowerCase().contains(_search.toLowerCase());
        }).toList();

        if (widget.controller.playlists.isEmpty && !_searching) {
          return _buildEmptyState();
        }

        return SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: _searching
                          ? TextField(
                              autofocus: true,
                              style: const TextStyle(color: JollyColors.textPrimary),
                              decoration: const InputDecoration(
                                hintText: 'Search playlists...',
                                hintStyle: TextStyle(color: JollyColors.textSecondary),
                                border: InputBorder.none,
                              ),
                              onChanged: (v) => setState(() => _search = v),
                            )
                          : const Text(
                              'Playlists',
                              style: TextStyle(
                                color: JollyColors.textPrimary,
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                              ),
                            ),
                    ),
                    GestureDetector(
                      onTap: _openCreateModal,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: JollyColors.lime,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.add_rounded, color: JollyColors.bg, size: 22),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _searching = !_searching;
                          if (!_searching) _search = '';
                        });
                      },
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: JollyColors.surface,
                          shape: BoxShape.circle,
                          border: Border.all(color: JollyColors.border),
                        ),
                        child: Icon(
                          _searching ? Icons.close_rounded : Icons.search_rounded,
                          size: 18,
                          color: JollyColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: JollyColors.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: JollyColors.border),
                      ),
                      child: Row(
                        children: [
                          _SortPill(
                            label: 'By Name',
                            selected:
                                widget.controller.playlistSort == PlaylistSortField.name,
                            onTap: () =>
                                widget.controller.setPlaylistSort(PlaylistSortField.name),
                          ),
                          _SortPill(
                            label: 'Recently added',
                            selected:
                                widget.controller.playlistSort == PlaylistSortField.recent,
                            onTap: () =>
                                widget.controller.setPlaylistSort(PlaylistSortField.recent),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 140),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.78,
                  ),
                  itemCount: playlists.length,
                  itemBuilder: (context, index) {
                    final pl = playlists[index];
                    return GestureDetector(
                      onTap: () => _openPlaylist(pl),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: JollyColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: JollyColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: SizedBox(
                                width: double.infinity,
                                child: TrackArtwork(
                                  artPath: pl.coverPath,
                                  size: 140,
                                  borderRadius: 12,
                                  fallbackIcon: Icons.album_rounded,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              pl.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: JollyColors.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${pl.trackCount} tracks • Created by you',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: JollyColors.textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 14, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Playlists',
                  style: TextStyle(
                    color: JollyColors.textPrimary,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.search_rounded),
                      onPressed: () => setState(() => _searching = true),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_rounded),
                      onPressed: _openCreateModal,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: JollyColors.border),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.album_rounded,
                      size: 76,
                      color: JollyColors.textMuted,
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'No playlists yet',
                      style: TextStyle(
                        color: JollyColors.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Create a playlist to organize your favorite music.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: JollyColors.textSecondary,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 22),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: JollyColors.lime,
                        foregroundColor: JollyColors.bg,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _openCreateModal,
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text(
                        'Create Playlist',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SortPill extends StatelessWidget {
  const _SortPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? JollyColors.surfaceElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected)
              Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.only(right: 6),
                decoration: const BoxDecoration(
                  color: JollyColors.lime,
                  shape: BoxShape.circle,
                ),
              ),
            Text(
              label,
              style: TextStyle(
                color: selected ? JollyColors.textPrimary : JollyColors.textSecondary,
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
