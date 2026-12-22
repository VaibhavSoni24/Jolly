import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:jolly/src/rust/db.dart';

enum JollyRepeatMode { off, all, one }

class JollyAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  JollyAudioHandler() {
    _init();
  }

  final AudioPlayer _player = AudioPlayer();
  List<TrackRecord> _tracks = [];
  int _currentIndex = 0;
  bool _shuffle = false;
  JollyRepeatMode _repeatMode = JollyRepeatMode.off;
  void Function()? onTrackChanged;

  AudioPlayer get player => _player;
  List<TrackRecord> get tracks => _tracks;
  TrackRecord? get currentTrack {
    final seqState = _player.sequenceState;
    if (seqState != null && seqState.currentSource != null) {
      final tag = seqState.currentSource!.tag;
      if (tag is TrackRecord) return tag;
    }
    return (_currentIndex >= 0 && _currentIndex < _tracks.length)
        ? _tracks[_currentIndex]
        : null;
  }
  bool get shuffleEnabled => _shuffle;
  JollyRepeatMode get repeatMode => _repeatMode;

  void _init() {
    _player.playbackEventStream.map(_transformEvent).pipe(playbackState);
    _player.sequenceStateStream.listen((seqState) {
      final tag = seqState?.currentSource?.tag;
      if (tag is TrackRecord) {
        final idx = _tracks.indexWhere((t) => t.path == tag.path);
        if (idx >= 0) _currentIndex = idx;
        mediaItem.add(_toMediaItem(tag));
        onTrackChanged?.call();
      }
    });
  }

  MediaItem _toMediaItem(TrackRecord t) {
    return MediaItem(
      id: t.path,
      title: t.title,
      artist: t.artist,
      album: t.album,
      duration: Duration(milliseconds: t.durationMs),
      artUri: t.artPath != null ? Uri.file(t.artPath!) : null,
    );
  }

  Future<void> setQueueAndPlay(List<TrackRecord> tracks, {int startIndex = 0}) async {
    if (tracks.isEmpty) return;
    _tracks = List.of(tracks);
    _currentIndex = startIndex.clamp(0, _tracks.length - 1);

    final items = _tracks.map(_toMediaItem).toList();
    queue.add(items);
    mediaItem.add(items[_currentIndex]);

    final source = ConcatenatingAudioSource(
      children: _tracks.map((t) => AudioSource.file(t.path, tag: t)).toList(),
    );
    await _player.setAudioSource(source, initialIndex: _currentIndex);
    await _player.setShuffleModeEnabled(_shuffle);
    await _applyRepeatMode();
    await _player.play();
  }

  Future<void> setShuffle(bool enabled) async {
    _shuffle = enabled;
    await _player.setShuffleModeEnabled(enabled);
  }

  Future<void> cycleRepeatMode() async {
    final next = switch (_repeatMode) {
      JollyRepeatMode.off => JollyRepeatMode.all,
      JollyRepeatMode.all => JollyRepeatMode.one,
      JollyRepeatMode.one => JollyRepeatMode.off,
    };
    await setRepeat(next);
  }

  Future<void> setRepeat(JollyRepeatMode mode) async {
    _repeatMode = mode;
    await _applyRepeatMode();
  }

  Future<void> _applyRepeatMode() async {
    final loop = switch (_repeatMode) {
      JollyRepeatMode.off => LoopMode.off,
      JollyRepeatMode.all => LoopMode.all,
      JollyRepeatMode.one => LoopMode.one,
    };
    await _player.setLoopMode(loop);
  }

  Future<void> setVolume(double vol) async {
    await _player.setVolume(vol.clamp(0.0, 1.0));
  }

  double get volume => _player.volume;

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() => _player.seekToNext();

  @override
  Future<void> skipToPrevious() => _player.seekToPrevious();

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index >= 0 && index < _tracks.length) {
      await _player.seek(Duration.zero, index: index);
      await _player.play();
    }
  }

  PlaybackState _transformEvent(PlaybackEvent event) {
    return PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (_player.playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: const {
        ProcessingState.idle: AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[_player.processingState]!,
      playing: _player.playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: _player.currentIndex ?? _currentIndex,
    );
  }
}
