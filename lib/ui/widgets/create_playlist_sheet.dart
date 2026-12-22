import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:jolly/services/jolly_controller.dart';
import 'package:jolly/src/rust/db.dart';
import 'package:jolly/theme/jolly_theme.dart';
import 'package:jolly/ui/widgets/track_artwork.dart';

class CreatePlaylistSheet extends StatefulWidget {
  const CreatePlaylistSheet({
    super.key,
    required this.controller,
    this.existingPlaylist,
    this.initialTrackIds = const [],
  });

  final JollyController controller;
  final PlaylistRecord? existingPlaylist;
  final List<int> initialTrackIds;

  @override
  State<CreatePlaylistSheet> createState() => _CreatePlaylistSheetState();
}

class _CreatePlaylistSheetState extends State<CreatePlaylistSheet> {
  late final TextEditingController _nameCtrl;
  String? _coverPath;
  late final Set<int> _selectedIds;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existingPlaylist?.name ?? '');
    _coverPath = widget.existingPlaylist?.coverPath;
    _selectedIds = Set<int>.from(widget.initialTrackIds);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, maxWidth: 800);
    if (picked != null && mounted) {
      setState(() => _coverPath = picked.path);
    }
  }

  void _showValidationPopup(String msg) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: JollyColors.surfaceElevated,
        title: const Text('Wait a second'),
        content: Text(msg, style: const TextStyle(color: JollyColors.textSecondary)),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: JollyColors.lime,
              foregroundColor: JollyColors.bg,
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _showValidationPopup('Please give your playlist a name.');
      return;
    }
    if (widget.controller.playlistNameExists(
      name,
      excludePlaylistId: widget.existingPlaylist?.id,
    )) {
      _showValidationPopup('A playlist named "$name" already exists.');
      return;
    }
    if (_selectedIds.isEmpty) {
      _showValidationPopup('Please select at least 1 song to create a playlist.');
      return;
    }
    setState(() => _saving = true);

    if (widget.existingPlaylist == null) {
      await widget.controller.createPlaylist(
        name: name,
        coverPath: _coverPath,
        trackIds: _selectedIds.toList(),
      );
    } else {
      await widget.controller.updatePlaylist(
        playlistId: widget.existingPlaylist!.id,
        name: name,
        coverPath: _coverPath,
        trackIds: _selectedIds.toList(),
      );
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final tracks = widget.controller.tracks;
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollCtrl) {
        return Container(
          decoration: const BoxDecoration(
            color: JollyColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: JollyColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      widget.existingPlaylist == null ? 'Create Playlist' : 'Edit Playlist',
                      style: const TextStyle(
                        color: JollyColors.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: JollyColors.lime,
                        foregroundColor: JollyColors.bg,
                      ),
                      onPressed: _saving ? null : _save,
                      child: Text(
                        _saving ? 'Saving...' : 'Save',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: _pickCover,
                      child: Container(
                        width: 74,
                        height: 74,
                        decoration: BoxDecoration(
                          color: JollyColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: JollyColors.border),
                        ),
                        child: _coverPath != null && File(_coverPath!).existsSync()
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Image.file(File(_coverPath!), fit: BoxFit.cover),
                              )
                            : const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.add_photo_alternate_outlined,
                                      color: JollyColors.lime, size: 24),
                                  SizedBox(height: 4),
                                  Text(
                                    'Cover',
                                    style: TextStyle(
                                        color: JollyColors.textSecondary, fontSize: 11),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: TextField(
                        controller: _nameCtrl,
                        style: const TextStyle(
                          color: JollyColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Playlist name',
                          hintStyle: const TextStyle(color: JollyColors.textMuted),
                          filled: true,
                          fillColor: JollyColors.bg,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: JollyColors.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: JollyColors.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: JollyColors.lime),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Select songs (${_selectedIds.length} selected)',
                    style: const TextStyle(
                      color: JollyColors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: tracks.length,
                  itemBuilder: (context, index) {
                    final t = tracks[index];
                    final checked = _selectedIds.contains(t.id);
                    return CheckboxListTile(
                      value: checked,
                      activeColor: JollyColors.lime,
                      checkColor: JollyColors.bg,
                      secondary: TrackArtwork(artPath: t.artPath, size: 42),
                      title: Text(
                        t.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: JollyColors.textPrimary, fontSize: 14),
                      ),
                      subtitle: Text(
                        t.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: JollyColors.textSecondary, fontSize: 12),
                      ),
                      onChanged: (val) {
                        setState(() {
                          if (val == true) {
                            _selectedIds.add(t.id);
                          } else {
                            _selectedIds.remove(t.id);
                          }
                        });
                      },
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
