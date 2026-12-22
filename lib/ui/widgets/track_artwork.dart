import 'dart:io';

import 'package:flutter/material.dart';
import 'package:jolly/theme/jolly_theme.dart';

class TrackArtwork extends StatelessWidget {
  const TrackArtwork({
    super.key,
    required this.artPath,
    this.size = 48,
    this.borderRadius = 10,
    this.fallbackIcon = Icons.music_note_rounded,
  });

  final String? artPath;
  final double size;
  final double borderRadius;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final hasFile = artPath != null && artPath!.isNotEmpty && File(artPath!).existsSync();
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1F2723), Color(0xFF121614)],
          ),
        ),
        child: hasFile
            ? Image.file(
                File(artPath!),
                width: size,
                height: size,
                cacheWidth: (size * 2).round(),
                cacheHeight: (size * 2).round(),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _fallback(),
              )
            : _fallback(),
      ),
    );
  }

  Widget _fallback() {
    return Center(
      child: Icon(
        fallbackIcon,
        color: JollyColors.textSecondary,
        size: size * 0.48,
      ),
    );
  }
}

class FormatBadge extends StatelessWidget {
  const FormatBadge({super.key, required this.format});

  final String format;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF1C221F),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: JollyColors.border, width: 0.7),
      ),
      child: Text(
        format,
        style: const TextStyle(
          color: JollyColors.textSecondary,
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
