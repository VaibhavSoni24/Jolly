import 'package:flutter/material.dart';
import 'package:jolly/services/jolly_controller.dart';
import 'package:jolly/src/rust/db.dart';
import 'package:jolly/theme/jolly_theme.dart';
import 'package:jolly/ui/widgets/create_playlist_sheet.dart';
import 'package:jolly/ui/widgets/track_artwork.dart';

class PlaylistDetailScreen extends StatefulWidget {
  const PlaylistDetailScreen({
    super.key,
    required this.controller,
    required this.playlist,
  });

  final JollyController controller;
  final PlaylistRecord playlist;

  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  List<TrackRecord> _tracks = [];
  String _search = '';
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _loadTracks();
  }

  Future<void> _loadTracks() async {
    final res = await widget.controller.getPlaylistTracks(widget.playlist.id);
    if (mounted) setState(() => _tracks = res);
  }

  Future<void> _openEditModal() async {
    final currentPlaylist = widget.controller.playlists.firstWhere(
      (p) => p.id == widget.playlist.id,
      orElse: () => widget.playlist,
    );
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CreatePlaylistSheet(
        controller: widget.controller,
        existingPlaylist: currentPlaylist,
        initialTrackIds: _tracks.map((t) => t.id).toList(),
      ),
    );
    await _loadTracks();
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
      await _loadTracks();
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
      await _loadTracks();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final pl = widget.controller.playlists.firstWhere(
          (p) => p.id == widget.playlist.id,
          orElse: () => widget.playlist,
        );
        final filtered = _tracks.where((t) {
          if (_search.isEmpty) return true;
          return t.title.toLowerCase().contains(_search.toLowerCase()) ||
              t.artist.toLowerCase().contains(_search.toLowerCase());
        }).toList();

        return Scaffold(
          backgroundColor: JollyColors.bg,
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => Navigator.of(context).pop(),
            ),
            centerTitle: true,
            title: const Text(
              'Playlist',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            actions: [
              TextButton(
                onPressed: _openEditModal,
                child: const Text(
                  'Edit',
                  style: TextStyle(color: JollyColors.textPrimary, fontSize: 14),
                ),
              ),
              PopupMenuButton<String>(
                color: JollyColors.surfaceElevated,
                onSelected: (v) async {
                  if (v == 'delete') {
                    await widget.controller.deletePlaylist(pl.id);
                    if (context.mounted) Navigator.of(context).pop();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete playlist',
                        style: TextStyle(color: JollyColors.danger)),
                  ),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              // Hero cover banner
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
                child: Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: SizedBox(
                        width: double.infinity,
                        height: 210,
                        child: TrackArtwork(
                          artPath: pl.coverPath,
                          size: 210,
                          borderRadius: 18,
                          fallbackIcon: Icons.album_rounded,
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.78),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 14,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pl.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: JollyColors.textPrimary,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${pl.trackCount} tracks • ${formatHumanDuration(pl.totalDurationMs)} • Created by you',
                            style: const TextStyle(
                              color: JollyColors.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Action row (clean: Play button + Search)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => widget.controller.playPlaylist(pl, shuffle: false),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: const BoxDecoration(
                          color: JollyColors.lime,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: JollyColors.bg,
                          size: 28,
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(
                        _searching ? Icons.close_rounded : Icons.search_rounded,
                        color: JollyColors.textSecondary,
                      ),
                      onPressed: () {
                        setState(() {
                          _searching = !_searching;
                          if (!_searching) _search = '';
                        });
                      },
                    ),
                  ],
                ),
              ),
              if (_searching)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  child: TextField(
                    autofocus: true,
                    style: const TextStyle(color: JollyColors.textPrimary),
                    decoration: const InputDecoration(
                      hintText: 'Filter songs in playlist...',
                      hintStyle: TextStyle(color: JollyColors.textSecondary),
                    ),
                    onChanged: (v) => setState(() => _search = v),
                  ),
                ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No tracks in this playlist yet',
                          style: TextStyle(color: JollyColors.textSecondary),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 12, 120),
                        itemExtent: 68,
                        cacheExtent: 600,
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final t = filtered[index];
                          return RepaintBoundary(
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              leading: TrackArtwork(artPath: t.artPath, size: 46),
                              title: Text(
                                t.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: JollyColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14.5,
                                ),
                              ),
                              subtitle: Text(
                                '${t.artist} • ${t.format}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: JollyColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    formatDuration(t.durationMs),
                                    style: const TextStyle(
                                      color: JollyColors.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    color: JollyColors.surfaceElevated,
                                    onSelected: (val) async {
                                      if (val == 'rename') {
                                        await _showRenameDialog(t);
                                      } else if (val == 'remove') {
                                        await widget.controller
                                            .removeTrackFromPlaylist(pl.id, t.id);
                                        await _loadTracks();
                                      } else if (val == 'ignore') {
                                        final ok = await showDialog<bool>(
                                          context: context,
                                          builder: (ctx) => AlertDialog(
                                            backgroundColor: JollyColors.surface,
                                            title: const Text('Not a song?'),
                                            content: Text(
                                              'Move "${t.title}" to Ignored? You can restore it anytime.',
                                              style: const TextStyle(
                                                  color: JollyColors.textSecondary),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx, false),
                                                child: const Text('Cancel'),
                                              ),
                                              FilledButton(
                                                style: FilledButton.styleFrom(
                                                  backgroundColor: JollyColors.lime,
                                                  foregroundColor: JollyColors.bg,
                                                ),
                                                onPressed: () =>
                                                    Navigator.pop(ctx, true),
                                                child: const Text('Move to Ignored'),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (ok == true) {
                                          await widget.controller.ignoreTrack(t);
                                          await _loadTracks();
                                        }
                                      } else if (val == 'delete') {
                                        await _showDeleteDialog(t);
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'rename',
                                        child: Text('Rename'),
                                      ),
                                      PopupMenuItem(
                                        value: 'remove',
                                        child: Text('Remove from playlist'),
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
                              onTap: () => widget.controller.playTrack(t, queue: filtered),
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
}
