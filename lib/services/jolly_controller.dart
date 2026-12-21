import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart' as frb;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:jolly/jolly/jolly_orb.dart';
import 'package:jolly/services/jolly_audio_handler.dart';
import 'package:jolly/services/native_bridge.dart';
import 'package:jolly/services/youtube_downloader.dart';
import 'package:jolly/src/rust/api.dart' as rust_api;
import 'package:jolly/src/rust/db.dart';
import 'package:jolly/src/rust/intent.dart';
import 'package:jolly/theme/jolly_theme.dart';

enum HomeSortField { title, dateAdded, size }

enum PlaylistSortField { name, recent }

class ChatMessage {
  const ChatMessage({
    required this.text,
    required this.isUser,
    this.highlightedQuery,
    this.isConfirmation = false,
  });

  final String text;
  final bool isUser;
  final String? highlightedQuery;
  final bool isConfirmation;
}

class JollyController extends ChangeNotifier {
  JollyController({required this.audioHandler});

  final JollyAudioHandler audioHandler;
  final YouTubeDownloaderService _downloader = YouTubeDownloaderService();
  final FlutterTts _tts = FlutterTts();

  List<TrackRecord> tracks = [];
  List<TrackRecord> ignoredTracks = [];
  List<PlaylistRecord> playlists = [];

  HomeSortField homeSort = HomeSortField.title;
  bool homeSortAsc = true;
  PlaylistSortField playlistSort = PlaylistSortField.name;

  JollyState jollyState = JollyState.idle;
  double audioLevel = 0.0;
  bool isChatOpen = false;
  bool isDownloading = false;

  /// Ephemeral in-memory chat messages ONLY — cleared on close, never persisted.
  final List<ChatMessage> chatMessages = [];
  YouTubeCandidate? pendingDownload;

  /// Callback set by UI shell to auto-open Jolly Chat on share intent or wake word.
  VoidCallback? onRequestOpenChat;

  StreamSubscription<Map<dynamic, dynamic>>? _nativeSub;
  bool _initialized = false;

  TrackRecord? get currentTrack => audioHandler.currentTrack;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    final docs = await getApplicationDocumentsDirectory();
    final dbPath = p.join(docs.path, 'jolly.db');
    await rust_api.initDatabase(dbPath: dbPath);

    // Copy bundled whisper model if present in assets/models/
    await _prepareWhisperModel(docs.path);

    // Configure TTS
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(0.5);

    // Load cached SQLite data immediately
    await refreshAll();

    // Request permissions and start Android ForegroundService + MediaStore scan
    final granted = await NativeBridge.requestRequiredPermissions();
    if (granted) {
      await scanLibrary();
    }
    await NativeBridge.startForegroundService();

    _nativeSub = NativeBridge.eventStream.listen(_handleNativeEvent);

    final shared = await NativeBridge.consumeInitialShare();
    if (shared != null && shared.trim().isNotEmpty) {
      await handleSharedOrPastedUrl(shared.trim());
    }
  }

  Future<void> _prepareWhisperModel(String docsPath) async {
    const modelName = 'ggml-base.en-q5_1.bin';
    final dest = File(p.join(docsPath, 'models', modelName));
    if (!await dest.exists()) {
      try {
        final data = await rootBundle.load('assets/models/$modelName');
        await dest.parent.create(recursive: true);
        await dest.writeAsBytes(data.buffer.asUint8List());
      } catch (_) {
        // Model download script places it in assets/models/ before release build.
      }
    }
    if (await dest.exists()) {
      await rust_api.configureWhisperModel(modelPath: dest.path);
    }
  }

  void _handleNativeEvent(Map<dynamic, dynamic> event) async {
    final type = event['type'] as String?;
    switch (type) {
      case 'audioLevel':
        final lvl = (event['level'] as num?)?.toDouble() ?? 0.0;
        audioLevel = lvl;
        notifyListeners();
        break;
      case 'wakeWord':
        jollyState = JollyState.listening;
        notifyListeners();
        break;
      case 'commandPcm':
        final raw = event['samples'] as List<dynamic>?;
        if (raw != null && raw.isNotEmpty) {
          final samples = raw.map((e) => (e as num).toDouble()).toList();
          await _processVoicePcm(samples);
        }
        break;
      case 'sharedUrl':
        final url = event['url'] as String?;
        if (url != null && url.isNotEmpty) {
          await handleSharedOrPastedUrl(url);
        }
        break;
      case 'taskRemoved':
        await audioHandler.stop();
        break;
    }
  }

  Future<void> _processVoicePcm(List<double> samples) async {
    jollyState = JollyState.thinking;
    notifyListeners();
    try {
      final f32 = Float32List.fromList(samples);
      final transcript = await rust_api.transcribeAudioPcm(samples: f32);
      if (transcript.trim().isEmpty) {
        jollyState = JollyState.idle;
        notifyListeners();
        return;
      }
      await submitCommand(transcript, fromVoice: true);
    } catch (e) {
      jollyState = JollyState.error;
      notifyListeners();
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (jollyState == JollyState.error) {
          jollyState = JollyState.idle;
          notifyListeners();
        }
      });
    }
  }

  Future<void> scanLibrary() async {
    final scanned = await NativeBridge.scanMediaStore();
    if (scanned.isNotEmpty) {
      await rust_api.upsertTracks(tracks: scanned);
    }
    await refreshAll();
  }

  Future<void> refreshAll() async {
    final sortKey = switch (homeSort) {
      HomeSortField.title => 'title',
      HomeSortField.dateAdded => 'date_added',
      HomeSortField.size => 'size',
    };
    tracks = await rust_api.getActiveTracks(
      sortBy: sortKey,
      ascending: homeSortAsc,
    );
    ignoredTracks = await rust_api.getIgnoredTracks();
    final plSort = playlistSort == PlaylistSortField.name ? 'name' : 'recent';
    playlists = await rust_api.getPlaylists(sortBy: plSort);
    notifyListeners();
  }

  Future<void> setHomeSort(HomeSortField field) async {
    if (homeSort == field) {
      homeSortAsc = !homeSortAsc;
    } else {
      homeSort = field;
      homeSortAsc = field == HomeSortField.title;
    }
    await refreshAll();
  }

  Future<void> setPlaylistSort(PlaylistSortField field) async {
    playlistSort = field;
    await refreshAll();
  }

  Future<List<TrackRecord>> searchLocalTracks(String query) {
    return rust_api.searchTracks(query: query, limit: 50);
  }

  Future<void> playTrack(TrackRecord track, {List<TrackRecord>? queue}) async {
    final list = queue ?? tracks;
    final idx = list.indexWhere((t) => t.path == track.path);
    await audioHandler.setQueueAndPlay(list, startIndex: idx >= 0 ? idx : 0);
    notifyListeners();
  }

  Future<void> playPlaylist(PlaylistRecord playlist, {bool shuffle = false}) async {
    final plTracks = await rust_api.getPlaylistTracks(playlistId: playlist.id);
    if (plTracks.isEmpty) return;
    await audioHandler.setShuffle(shuffle);
    await audioHandler.setQueueAndPlay(plTracks, startIndex: 0);
    notifyListeners();
  }

  Future<void> ignoreTrack(TrackRecord track) async {
    final nowTs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await rust_api.ignoreTrack(trackPath: track.path, nowTs: nowTs);
    await refreshAll();
  }

  Future<void> restoreTrack(TrackRecord track) async {
    await rust_api.restoreTrack(trackPath: track.path);
    await refreshAll();
  }

  Future<int> createPlaylist({
    required String name,
    String? coverPath,
    required List<int> trackIds,
  }) async {
    final nowTs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final id = await rust_api.createPlaylist(
      name: name,
      coverPath: coverPath,
      trackIds: frb.Int64List.fromList(trackIds),
      createdAt: nowTs,
    );
    await refreshAll();
    return id;
  }

  Future<void> updatePlaylist({
    required int playlistId,
    required String name,
    String? coverPath,
    required List<int> trackIds,
  }) async {
    await rust_api.updatePlaylist(
      playlistId: playlistId,
      name: name,
      coverPath: coverPath,
      trackIds: frb.Int64List.fromList(trackIds),
    );
    await refreshAll();
  }

  Future<void> addTrackToPlaylist(int playlistId, int trackId) async {
    await rust_api.addTrackToPlaylist(playlistId: playlistId, trackId: trackId);
    await refreshAll();
  }

  Future<void> removeTrackFromPlaylist(int playlistId, int trackId) async {
    await rust_api.removeTrackFromPlaylist(
      playlistId: playlistId,
      trackId: trackId,
    );
    await refreshAll();
  }

  Future<void> deletePlaylist(int playlistId) async {
    await rust_api.deletePlaylist(playlistId: playlistId);
    await refreshAll();
  }

  Future<List<TrackRecord>> getPlaylistTracks(int playlistId) {
    return rust_api.getPlaylistTracks(playlistId: playlistId);
  }

  void openChat() {
    isChatOpen = true;
    jollyState = JollyState.hi;
    notifyListeners();
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (isChatOpen && jollyState == JollyState.hi) {
        jollyState = JollyState.idle;
        notifyListeners();
      }
    });
  }

  /// Ephemeral chat: wipe all messages when closed.
  void closeChat() {
    isChatOpen = false;
    chatMessages.clear();
    pendingDownload = null;
    jollyState = JollyState.idle;
    notifyListeners();
  }

  Future<void> startVoiceCapture() async {
    jollyState = JollyState.listening;
    notifyListeners();
    await NativeBridge.captureCommand();
  }

  Future<void> handleSharedOrPastedUrl(String url) async {
    onRequestOpenChat?.call();
    openChat();
    chatMessages.add(ChatMessage(text: url, isUser: true));
    jollyState = JollyState.thinking;
    notifyListeners();

    try {
      final candidate = await _downloader.resolveUrl(url);
      if (candidate == null) {
        await _reply('Could not find audio for that link.', isError: true);
        return;
      }
      pendingDownload = candidate;
      final dur = formatHumanDuration(candidate.durationMs);
      await _reply(
        "I found '${candidate.title}' ($dur). Do you want me to download it?",
        isConfirmation: true,
      );
    } catch (e) {
      await _reply('Blocked or unavailable: ${e.toString()}', isError: true);
    }
  }

  Future<void> confirmPendingDownload(bool accept) async {
    final candidate = pendingDownload;
    pendingDownload = null;
    if (candidate == null) return;

    if (!accept) {
      await _reply('Okay, cancelled the download.');
      return;
    }

    isDownloading = true;
    jollyState = JollyState.thinking;
    chatMessages.add(
      ChatMessage(text: 'Downloading ${candidate.title}...', isUser: false),
    );
    notifyListeners();

    try {
      final dl = await _downloader.downloadAudio(candidate);
      await NativeBridge.scanFile(dl.filePath);
      final nowTs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final record = TrackRecord(
        id: 0,
        path: dl.filePath,
        title: dl.title,
        artist: dl.artist,
        album: 'Jolly Downloads',
        format: dl.format,
        durationMs: dl.durationMs,
        sizeBytes: dl.sizeBytes,
        dateAdded: nowTs,
        artPath: dl.artPath,
        sourceLabel: 'Jolly Music',
      );
      await rust_api.upsertTracks(tracks: [record]);
      await refreshAll();
      await playTrack(record);
      await _reply(
        'Downloaded and playing ${dl.title} (${dl.format}).',
        highlighted: dl.title,
      );
    } catch (e) {
      await _reply('Download failed: ${e.toString()}', isError: true);
    } finally {
      isDownloading = false;
      notifyListeners();
    }
  }

  /// Shared deterministic Rust rule-based intent engine for BOTH voice and text chat.
  Future<void> submitCommand(String rawText, {bool fromVoice = false}) async {
    final text = rawText.trim();
    if (text.isEmpty) return;

    chatMessages.add(ChatMessage(text: text, isUser: true));
    jollyState = JollyState.thinking;
    notifyListeners();

    final intent = await rust_api.parseCommandIntent(text: text);

    switch (intent.kind) {
      case JollyIntentKind.confirmYes:
        if (pendingDownload != null) {
          await confirmPendingDownload(true);
        } else {
          await _reply('Nothing is waiting for confirmation.', speak: fromVoice);
        }
        break;
      case JollyIntentKind.confirmNo:
        if (pendingDownload != null) {
          await confirmPendingDownload(false);
        } else {
          await _reply('Okay.', speak: fromVoice);
        }
        break;
      case JollyIntentKind.downloadUrl:
        await handleSharedOrPastedUrl(intent.query);
        break;
      case JollyIntentKind.pause:
        await audioHandler.pause();
        await _reply('Paused playback.', speak: fromVoice);
        break;
      case JollyIntentKind.resume:
        await audioHandler.play();
        await _reply('Resumed playback.', speak: fromVoice);
        break;
      case JollyIntentKind.playPause:
        if (audioHandler.player.playing) {
          await audioHandler.pause();
          await _reply('Paused playback.', speak: fromVoice);
        } else {
          await audioHandler.play();
          await _reply('Resumed playback.', speak: fromVoice);
        }
        break;
      case JollyIntentKind.next:
        await audioHandler.skipToNext();
        await _reply('Skipped to next track.', speak: fromVoice);
        break;
      case JollyIntentKind.previous:
        await audioHandler.skipToPrevious();
        await _reply('Playing previous track.', speak: fromVoice);
        break;
      case JollyIntentKind.shuffleOn:
        await audioHandler.setShuffle(true);
        await _reply('Shuffle turned on.', speak: fromVoice);
        break;
      case JollyIntentKind.shuffleOff:
        await audioHandler.setShuffle(false);
        await _reply('Shuffle turned off.', speak: fromVoice);
        break;
      case JollyIntentKind.repeatOff:
        await audioHandler.setRepeat(JollyRepeatMode.off);
        await _reply('Repeat turned off.', speak: fromVoice);
        break;
      case JollyIntentKind.repeatAll:
        await audioHandler.setRepeat(JollyRepeatMode.all);
        await _reply('Repeat all enabled.', speak: fromVoice);
        break;
      case JollyIntentKind.repeatOne:
        await audioHandler.setRepeat(JollyRepeatMode.one);
        await _reply('Repeating current track.', speak: fromVoice);
        break;
      case JollyIntentKind.volumeUp:
        await audioHandler.setVolume(audioHandler.volume + 0.15);
        await _reply('Volume increased.', speak: fromVoice);
        break;
      case JollyIntentKind.volumeDown:
        await audioHandler.setVolume(audioHandler.volume - 0.15);
        await _reply('Volume decreased.', speak: fromVoice);
        break;
      case JollyIntentKind.volumeSet:
        final pct = intent.volumePercent ?? 50;
        await audioHandler.setVolume(pct / 100.0);
        await _reply('Volume set to $pct%.', speak: fromVoice);
        break;
      case JollyIntentKind.ignoreTrack:
        TrackRecord? target;
        if (intent.query.isEmpty) {
          target = currentTrack;
        } else {
          final matches = await rust_api.searchTracks(query: intent.query, limit: 1);
          if (matches.isNotEmpty) target = matches.first;
        }
        if (target != null) {
          await ignoreTrack(target);
          await _reply('Moved ${target.title} to Ignored.', highlighted: target.title, speak: fromVoice);
        } else {
          await _reply('Could not find that track to ignore.', isError: true, speak: fromVoice);
        }
        break;
      case JollyIntentKind.restoreTrack:
        final ignoredMatch = ignoredTracks.where(
          (t) => t.title.toLowerCase().contains(intent.query.toLowerCase()),
        );
        if (ignoredMatch.isNotEmpty) {
          final t = ignoredMatch.first;
          await restoreTrack(t);
          await _reply('Restored ${t.title} to Home.', highlighted: t.title, speak: fromVoice);
        } else {
          await _reply('No matching track in Ignored.', isError: true, speak: fromVoice);
        }
        break;
      case JollyIntentKind.playPlaylist:
        final matches = await rust_api.searchPlaylists(query: intent.query, limit: 1);
        if (matches.isNotEmpty) {
          await playPlaylist(matches.first);
          await _reply('Playing playlist ${matches.first.name}.', highlighted: matches.first.name, speak: fromVoice);
        } else {
          await _reply('Could not find playlist "${intent.query}".', isError: true, speak: fromVoice);
        }
        break;
      case JollyIntentKind.playSong:
        final matches = await rust_api.searchTracks(query: intent.query, limit: 1);
        if (matches.isNotEmpty) {
          final track = matches.first;
          await playTrack(track);
          await _reply(
            'Playing ${track.title} from your local library',
            highlighted: track.title,
            speak: fromVoice,
          );
        } else {
          // Not found locally -> search YouTube with music-only firewall & ask confirmation
          try {
            final candidate = await _downloader.searchMusic(intent.query);
            if (candidate != null) {
              pendingDownload = candidate;
              final dur = formatHumanDuration(candidate.durationMs);
              await _reply(
                "I found '${candidate.title}' ($dur). Do you want me to download it?",
                isConfirmation: true,
                speak: fromVoice,
              );
            } else {
              await _reply('No matching music found for "${intent.query}".', isError: true, speak: fromVoice);
            }
          } catch (e) {
            await _reply('Could not search YouTube: $e', isError: true, speak: fromVoice);
          }
        }
        break;
      case JollyIntentKind.unknown:
        await _reply(
          'Try commands like "Play <song>", "Pause", "Shuffle on", or paste a YouTube link.',
          isError: true,
          speak: fromVoice,
        );
        break;
    }
  }

  Future<void> _reply(
    String msg, {
    String? highlighted,
    bool isConfirmation = false,
    bool isError = false,
    bool speak = false,
  }) async {
    chatMessages.add(
      ChatMessage(
        text: msg,
        isUser: false,
        highlightedQuery: highlighted,
        isConfirmation: isConfirmation,
      ),
    );
    jollyState = isError ? JollyState.error : (speak ? JollyState.speaking : JollyState.idle);
    notifyListeners();

    if (speak) {
      await _tts.speak(msg);
    }

    if (jollyState == JollyState.error || jollyState == JollyState.speaking) {
      Future<void>.delayed(const Duration(milliseconds: 1400), () {
        if (jollyState != JollyState.listening && jollyState != JollyState.thinking) {
          jollyState = JollyState.idle;
          notifyListeners();
        }
      });
    }
  }

  @override
  void dispose() {
    _nativeSub?.cancel();
    _downloader.dispose();
    super.dispose();
  }
}
