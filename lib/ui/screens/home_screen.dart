import 'package:flutter/material.dart';
import 'package:jolly/services/jolly_controller.dart';
import 'package:jolly/src/rust/db.dart';
import 'package:jolly/theme/jolly_theme.dart';
import 'package:jolly/ui/screens/ignored_screen.dart';
import 'package:jolly/ui/widgets/track_artwork.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.controller});

  final JollyController controller;

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  bool _searching = false;
  String _searchQuery = '';
  List<TrackRecord>? _searchResults;

  bool closeSearchIfOpen() {
    if (!_searching) return false;
    setState(() {
      _searching = false;
      _searchQuery = '';
      _searchResults = null;
    });
    return true;
  }

  Future<void> _confirmIgnore(TrackRecord track) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: JollyColors.surface,
        title: const Text('Not a song?'),
        content: Text(
          'Move "${track.title}" to Ignored? You can restore it anytime.',
          style: const TextStyle(color: JollyColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: JollyColors.lime,
              foregroundColor: JollyColors.bg,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Move to Ignored'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.ignoreTrack(track);
    }
  }

  Future<void> _onSearchChanged(String q) async {
    setState(() => _searchQuery = q);
    if (q.trim().isEmpty) {
      setState(() => _searchResults = null);
      return;
    }
    final res = await widget.controller.searchLocalTracks(q);
    if (mounted && _searchQuery == q) {
      setState(() => _searchResults = res);
    }
  }

  void _openIgnored() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => IgnoredScreen(controller: widget.controller),
      ),
    );
  }

  Future<void> _showRenameDialog(TrackRecord track) async {
    final ctrl = TextEditingController(text: track.title);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: JollyColors.surface,
        title: const Text('Rename song'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: JollyColors.textPrimary),
          decoration: const InputDecoration(
            hintText: 'Song title',
            hintStyle: TextStyle(color: JollyColors.textMuted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: JollyColors.lime,
              foregroundColor: JollyColors.bg,
            ),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty) {
      await widget.controller.renameTrack(track, newName);
    }
  }

  Future<void> _showDeleteDialog(TrackRecord track) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: JollyColors.surface,
        title: const Text('Delete song?'),
        content: Text(
          'This will permanently delete "${track.title}" from your device storage.',
          style: const TextStyle(color: JollyColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: JollyColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.deleteTrack(track);
    }
  }

  Future<void> _showAddToPlaylistDialog(TrackRecord track) async {
    final playlists = widget.controller.playlists;
    await showModalBottomSheet(
      context: context,
      backgroundColor: JollyColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Add to Playlist',
                  style: TextStyle(
                    color: JollyColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                if (playlists.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'No playlists yet. Create one in the Playlists tab.',
                      style: TextStyle(color: JollyColors.textSecondary),
                    ),
                  )
                else
                  ...playlists.map(
                    (pl) => ListTile(
                      leading: TrackArtwork(artPath: pl.coverPath, size: 42),
                      title: Text(
                        pl.name,
                        style: const TextStyle(color: JollyColors.textPrimary),
                      ),
                      subtitle: Text(
                        '${pl.trackCount} tracks',
                        style: const TextStyle(color: JollyColors.textSecondary, fontSize: 12),
                      ),
                      onTap: () async {
                        await widget.controller.addTrackToPlaylist(pl.id, track.id);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final displayTracks = _searchResults ?? widget.controller.tracks;

        if (widget.controller.tracks.isEmpty && !_searching) {
          return _buildEmptyState();
        }

        return SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top header
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 10, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: _searching
                          ? TextField(
                              autofocus: true,
                              style: const TextStyle(color: JollyColors.textPrimary),
                              decoration: const InputDecoration(
                                hintText: 'Search tracks or artists...',
                                hintStyle: TextStyle(color: JollyColors.textSecondary),
                                border: InputBorder.none,
                              ),
                              onChanged: _onSearchChanged,
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Home',
                                  style: TextStyle(
                                    color: JollyColors.textPrimary,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                Text(
                                  '${widget.controller.tracks.length} local tracks',
                                  style: const TextStyle(
                                    color: JollyColors.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                    ),
                    IconButton(
                      icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
                      onPressed: () {
                        setState(() {
                          _searching = !_searching;
                          if (!_searching) {
                            _searchQuery = '';
                            _searchResults = null;
                          }
                        });
                      },
                    ),
                    IconButton(
                      tooltip: 'Ignored tracks',
                      icon: const Icon(Icons.playlist_remove_rounded),
                      onPressed: _openIgnored,
                    ),
                  ],
                ),
              ),
              // Sort chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    _SortChip(
                      label: 'A-Z',
                      active: widget.controller.homeSort == HomeSortField.title,
                      ascending: widget.controller.homeSortAsc,
                      onTap: () => widget.controller.setHomeSort(HomeSortField.title),
                    ),
                    const SizedBox(width: 8),
                    _SortChip(
                      label: 'Date Added',
                      active: widget.controller.homeSort == HomeSortField.dateAdded,
                      ascending: widget.controller.homeSortAsc,
                      onTap: () => widget.controller.setHomeSort(HomeSortField.dateAdded),
                    ),
                    const SizedBox(width: 8),
                    _SortChip(
                      label: 'Size',
                      active: widget.controller.homeSort == HomeSortField.size,
                      ascending: widget.controller.homeSortAsc,
                      onTap: () => widget.controller.setHomeSort(HomeSortField.size),
                    ),
                  ],
                ),
              ),
              // Track list
              Expanded(
                child: RefreshIndicator(
                  color: JollyColors.lime,
                  backgroundColor: JollyColors.surface,
                  onRefresh: widget.controller.scanLibrary,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 12, 180),
                    itemExtent: 68,
                    cacheExtent: 600,
                    itemCount: displayTracks.length,
                    itemBuilder: (context, index) {
                      final t = displayTracks[index];
                      final isActive = widget.controller.currentTrack?.path == t.path;
                      return RepaintBoundary(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => widget.controller.playTrack(t, queue: displayTracks),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
                            child: Row(
                              children: [
                                TrackArtwork(artPath: t.artPath, size: 50, borderRadius: 10),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: isActive
                                              ? JollyColors.lime
                                              : JollyColors.textPrimary,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              t.artist,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: JollyColors.textSecondary,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          FormatBadge(format: t.format),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  formatDuration(t.durationMs),
                                  style: const TextStyle(
                                    color: JollyColors.textSecondary,
                                    fontSize: 12.5,
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  color: JollyColors.surfaceElevated,
                                  icon: const Icon(
                                    Icons.more_vert_rounded,
                                    color: JollyColors.textSecondary,
                                  ),
                                  onSelected: (val) async {
                                    if (val == 'playlist') {
                                      await _showAddToPlaylistDialog(t);
                                    } else if (val == 'rename') {
                                      await _showRenameDialog(t);
                                    } else if (val == 'ignore') {
                                      await _confirmIgnore(t);
                                    } else if (val == 'delete') {
                                      await _showDeleteDialog(t);
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'playlist',
                                      child: Text('Add to Playlist'),
                                    ),
                                    PopupMenuItem(
                                      value: 'rename',
                                      child: Text('Rename'),
                                    ),
                                    PopupMenuItem(
                                      value: 'ignore',
                                      child: Text('Not a song'),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text(
                                        'Delete',
                                        style: TextStyle(color: JollyColors.danger),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'Ignored tracks',
                  icon: const Icon(Icons.playlist_remove_rounded, color: JollyColors.textSecondary),
                  onPressed: _openIgnored,
                ),
                const Text(
                  'Home',
                  style: TextStyle(
                    color: JollyColors.textPrimary,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                IconButton(
                  tooltip: 'Rescan audio',
                  icon: const Icon(Icons.refresh_rounded, color: JollyColors.textSecondary),
                  onPressed: widget.controller.scanLibrary,
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: JollyColors.border),
          const Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.headphones_rounded,
                    size: 72,
                    color: JollyColors.textMuted,
                  ),
                  SizedBox(height: 16),
                  Text(
                    'No audio detected',
                    style: TextStyle(
                      color: JollyColors.textPrimary,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Pull to rescan or ask Jolly to download a track',
                    style: TextStyle(
                      color: JollyColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SortChip extends StatelessWidget {
  const _SortChip({
    required this.label,
    required this.active,
    required this.ascending,
    required this.onTap,
  });

  final String label;
  final bool active;
  final bool ascending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? JollyColors.lime : JollyColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active ? JollyColors.lime : JollyColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: active ? JollyColors.bg : JollyColors.textSecondary,
                fontSize: 13,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            if (active) ...[
              const SizedBox(width: 4),
              Icon(
                ascending ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                size: 14,
                color: JollyColors.bg,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
