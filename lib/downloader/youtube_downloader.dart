import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../library/library_scanner.dart';
import 'music_firewall.dart';

class YoutubeCandidate {
  final String videoId;
  final String title;
  final String author;
  final Duration? duration;
  final String thumbnailUrl;
  final MusicFirewallVerdict verdict;

  const YoutubeCandidate({
    required this.videoId,
    required this.title,
    required this.author,
    required this.duration,
    required this.thumbnailUrl,
    required this.verdict,
  });

  String get url => 'https://www.youtube.com/watch?v=$videoId';
}

class YoutubeDownloader {
  final YoutubeExplode _yt = YoutubeExplode();
  final LibraryScanner _scanner;

  YoutubeDownloader(this._scanner);

  /// Searches YouTube with a music-biased query and filters results through
  /// [MusicFirewall] so gameplay/non-music videos are rejected.
  Future<List<YoutubeCandidate>> searchMusic(String query) async {
    final biasedQuery = query.toLowerCase().contains('audio') ||
            query.toLowerCase().contains('song')
        ? query
        : '$query official audio';

    final results = await _yt.search.search(biasedQuery);
    final candidates = <YoutubeCandidate>[];

    for (final video in results.take(8)) {
      final verdict = MusicFirewall.evaluate(
        title: video.title,
        author: video.author,
        duration: video.duration,
        description: video.description,
      );
      candidates.add(
        YoutubeCandidate(
          videoId: video.id.value,
          title: video.title,
          author: video.author,
          duration: video.duration,
          thumbnailUrl: video.thumbnails.mediumResUrl,
          verdict: verdict,
        ),
      );
    }

    // Prefer allowed music tracks sorted by firewall confidence
    final allowed = candidates.where((c) => c.verdict.allowed).toList()
      ..sort((a, b) => b.verdict.confidence.compareTo(a.verdict.confidence));
    final rejected = candidates.where((c) => !c.verdict.allowed).toList();
    return [...allowed, ...rejected];
  }

  /// Fetches metadata for a pasted or shared YouTube URL and validates it with
  /// [MusicFirewall] before downloading.
  Future<YoutubeCandidate> inspectUrl(String url) async {
    final video = await _yt.videos.get(url);
    final verdict = MusicFirewall.evaluate(
      title: video.title,
      author: video.author,
      duration: video.duration,
      description: video.description,
    );
    return YoutubeCandidate(
      videoId: video.id.value,
      title: video.title,
      author: video.author,
      duration: video.duration,
      thumbnailUrl: video.thumbnails.mediumResUrl,
      verdict: verdict,
    );
  }

  /// Downloads the highest-bitrate audio-only stream to Jolly's local folder.
  Future<File> downloadAudio(
    YoutubeCandidate candidate, {
    void Function(double progress)? onProgress,
  }) async {
    if (!candidate.verdict.allowed) {
      throw StateError(candidate.verdict.reason);
    }

    final manifest =
        await _yt.videos.streamsClient.getManifest(candidate.videoId);
    final audioStreamInfo = manifest.audioOnly.withHighestBitrate();
    final stream = _yt.videos.streamsClient.get(audioStreamInfo);

    final musicDir = await _scanner.getPrimaryMusicDirectory();
    final safeName = _sanitizeFileName(candidate.title);
    final ext = audioStreamInfo.container.name;
    final outFile = File(p.join(musicDir.path, '$safeName.$ext'));

    final sink = outFile.openWrite();
    final totalBytes = audioStreamInfo.size.totalBytes;
    int received = 0;

    await for (final chunk in stream) {
      sink.add(chunk);
      received += chunk.length;
      if (totalBytes > 0 && onProgress != null) {
        onProgress((received / totalBytes).clamp(0.0, 1.0));
      }
    }
    await sink.flush();
    await sink.close();

    return outFile;
  }

  String _sanitizeFileName(String name) {
    return name
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  void dispose() {
    _yt.close();
  }
}
