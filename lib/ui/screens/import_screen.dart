import 'package:flutter/material.dart';

import '../../core/theme/jolly_theme.dart';
import '../../downloader/youtube_downloader.dart';

class ImportScreen extends StatefulWidget {
  final YoutubeDownloader downloader;
  final Future<void> Function() onDownloaded;
  final String? initialUrl;

  const ImportScreen({
    super.key,
    required this.downloader,
    required this.onDownloaded,
    this.initialUrl,
  });

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  late final TextEditingController _urlController;
  YoutubeCandidate? _candidate;
  bool _loading = false;
  double? _downloadProgress;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.initialUrl ?? '');
    if (widget.initialUrl != null && widget.initialUrl!.isNotEmpty) {
      _inspect();
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _inspect() async {
    final input = _urlController.text.trim();
    if (input.isEmpty) return;

    setState(() {
      _loading = true;
      _statusMessage = null;
      _candidate = null;
    });

    try {
      YoutubeCandidate candidate;
      if (input.startsWith('http://') || input.startsWith('https://')) {
        candidate = await widget.downloader.inspectUrl(input);
      } else {
        final results = await widget.downloader.searchMusic(input);
        if (results.isEmpty) {
          throw StateError('No results found.');
        }
        candidate = results.first;
      }
      setState(() => _candidate = candidate);
    } catch (e) {
      setState(() => _statusMessage = 'Could not inspect input: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _download() async {
    final candidate = _candidate;
    if (candidate == null || !candidate.verdict.allowed) return;

    setState(() {
      _downloadProgress = 0.0;
      _statusMessage = 'Downloading audio to local storage...';
    });

    try {
      final file = await widget.downloader.downloadAudio(
        candidate,
        onProgress: (p) {
          if (mounted) setState(() => _downloadProgress = p);
        },
      );
      await widget.onDownloaded();
      if (mounted) {
        setState(() {
          _downloadProgress = null;
          _statusMessage = 'Saved to ${file.path}';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _downloadProgress = null;
          _statusMessage = 'Download failed: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _candidate;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 150),
      children: [
        AppBar(
          title: const Text('Import Music'),
          automaticallyImplyLeading: false,
        ),
        const SizedBox(height: 8),
        const Text(
          'Paste a YouTube link or search by song name. The Music-Only Firewall blocks gameplay, podcasts, and non-music videos automatically.',
          style: TextStyle(color: JollyTheme.textSecondary),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _urlController,
          onSubmitted: (_) => _inspect(),
          decoration: InputDecoration(
            hintText: 'https://youtube.com/... or song name',
            suffixIcon: IconButton(
              icon: const Icon(Icons.search_rounded, color: JollyTheme.lime),
              onPressed: _inspect,
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: JollyTheme.lime,
            foregroundColor: JollyTheme.background,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onPressed: _loading ? null : _inspect,
          child: _loading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: JollyTheme.background,
                  ),
                )
              : const Text('Check with Music Firewall'),
        ),
        if (c != null) ...[
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: JollyTheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: c.verdict.allowed ? JollyTheme.lime : JollyTheme.error,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.title,
                  style: const TextStyle(
                    color: JollyTheme.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 15.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${c.author} • ${c.duration?.inMinutes ?? 0}:${((c.duration?.inSeconds ?? 0) % 60).toString().padLeft(2, '0')}',
                  style: const TextStyle(color: JollyTheme.textSecondary),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      c.verdict.allowed
                          ? Icons.verified_rounded
                          : Icons.shield_rounded,
                      color:
                          c.verdict.allowed ? JollyTheme.lime : JollyTheme.error,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        c.verdict.reason,
                        style: TextStyle(
                          color: c.verdict.allowed
                              ? JollyTheme.lime
                              : JollyTheme.error,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
                if (c.verdict.allowed) ...[
                  const SizedBox(height: 14),
                  if (_downloadProgress != null)
                    LinearProgressIndicator(
                      value: _downloadProgress,
                      color: JollyTheme.lime,
                      backgroundColor: JollyTheme.border,
                    )
                  else
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: JollyTheme.lime,
                          foregroundColor: JollyTheme.background,
                        ),
                        onPressed: _download,
                        icon: const Icon(Icons.download_rounded),
                        label: const Text('Download Audio to Device'),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
        if (_statusMessage != null) ...[
          const SizedBox(height: 14),
          Text(
            _statusMessage!,
            style: const TextStyle(color: JollyTheme.textSecondary),
          ),
        ],
      ],
    );
  }
}
