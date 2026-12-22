import 'package:flutter/material.dart';
import 'package:jolly/services/jolly_controller.dart';
import 'package:jolly/src/rust/db.dart';
import 'package:jolly/theme/jolly_theme.dart';

class IgnoredScreen extends StatefulWidget {
  const IgnoredScreen({super.key, required this.controller});

  final JollyController controller;

  @override
  State<IgnoredScreen> createState() => _IgnoredScreenState();
}

class _IgnoredScreenState extends State<IgnoredScreen> {
  String _searchQuery = '';
  bool _searching = false;

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 KB';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _confirmRestore(TrackRecord item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: JollyColors.surface,
        title: const Text('Restore song?'),
        content: Text(
          'Restore "${item.title}" back to Home?',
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
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.restoreTrack(item);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _searching) {
          setState(() {
            _searching = false;
            _searchQuery = '';
          });
        }
      },
      child: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final items = widget.controller.ignoredTracks.where((t) {
          if (_searchQuery.isEmpty) return true;
          return t.title.toLowerCase().contains(_searchQuery.toLowerCase());
        }).toList();

        return Scaffold(
          backgroundColor: JollyColors.bg,
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded, color: JollyColors.lime),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: _searching
                ? TextField(
                    autofocus: true,
                    style: const TextStyle(color: JollyColors.textPrimary),
                    decoration: const InputDecoration(
                      hintText: 'Search ignored files...',
                      hintStyle: TextStyle(color: JollyColors.textSecondary),
                      border: InputBorder.none,
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Ignored',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: JollyColors.textPrimary,
                        ),
                      ),
                      Text(
                        'Non-music & excluded files • ${items.length} items',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w400,
                          color: JollyColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
            actions: [
              IconButton(
                icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
                onPressed: () {
                  setState(() {
                    _searching = !_searching;
                    if (!_searching) _searchQuery = '';
                  });
                },
              ),
            ],
          ),
          body: Column(
            children: [
              Container(
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: JollyColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: JollyColors.border),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.mic_off_rounded, color: JollyColors.textSecondary, size: 22),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        "Files marked 'Not a song' are kept here and excluded from your music feed. Restore any file to add it back to Home.",
                        style: TextStyle(
                          color: JollyColors.textSecondary,
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? const Center(
                        child: Text(
                          'No ignored files',
                          style: TextStyle(color: JollyColors.textSecondary, fontSize: 15),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const Divider(
                          height: 1,
                          color: JollyColors.border,
                        ),
                        itemBuilder: (context, index) {
                          final TrackRecord item = items[index];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: JollyColors.surfaceElevated,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: JollyColors.border),
                                  ),
                                  child: const Icon(
                                    Icons.graphic_eq_rounded,
                                    color: JollyColors.textSecondary,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: JollyColors.textPrimary,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${item.sourceLabel} • ${formatDuration(item.durationMs)} • ${_formatBytes(item.sizeBytes)}',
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
                                const SizedBox(width: 10),
                                GestureDetector(
                                  onTap: () => _confirmRestore(item),
                                  child: Container(
                                    width: 36,
                                    height: 36,
                                    decoration: const BoxDecoration(
                                      color: JollyColors.lime,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.undo_rounded,
                                      color: JollyColors.bg,
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    ),
    );
  }
}
