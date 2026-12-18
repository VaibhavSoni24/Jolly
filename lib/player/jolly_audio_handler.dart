import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/models/song.dart';

/// Bridges `just_audio` with `audio_service` so Android MediaStyle notifications,
/// lock-screen controls, Bluetooth buttons, and iOS Dynamic Island /
/// MPNowPlayingInfoCenter stay synced automatically.
class JollyAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  final AudioPlayer _player = AudioPlayer();
  List<Song> _songs = [];
  double _userVolume = 1.0;
  bool _isDucked = false;

  AudioPlayer get player => _player;
  double get userVolume => _userVolume;

  JollyAudioHandler() {
    _init();
  }

  Future<void> _init() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());

    _player.playbackEventStream.listen(_broadcastState);
    _player.currentIndexStream.listen((index) {
      if (index != null && index >= 0 && index < queue.value.length) {
        mediaItem.add(queue.value[index]);
      }
    });
    _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) {
        skipToNext();
      }
    });
  }

  void _broadcastState(PlaybackEvent event) {
    final playing = _player.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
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
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _player.currentIndex,
        shuffleMode: _player.shuffleModeEnabled
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
      ),
    );
  }

  Future<void> setLibraryQueue(List<Song> songs, {int initialIndex = 0}) async {
    _songs = List.of(songs);
    final items = <MediaItem>[];
    final sources = <AudioSource>[];

    final tempDir = await getTemporaryDirectory();

    for (final song in _songs) {
      Uri? artUri;
      if (song.artworkBytes != null && song.artworkBytes!.isNotEmpty) {
        final artFile = File(p.join(tempDir.path, 'art_${song.id}.jpg'));
        if (!await artFile.exists()) {
          await artFile.writeAsBytes(song.artworkBytes!, flush: false);
        }
        artUri = artFile.uri;
      }

      final item = MediaItem(
        id: song.id,
        title: song.title,
        artist: song.artist,
        album: song.album,
        duration: song.duration,
        artUri: artUri,
        extras: {'filePath': song.filePath},
      );
      items.add(item);
      sources.add(AudioSource.file(song.filePath, tag: item));
    }

    queue.add(items);
    if (sources.isEmpty) return;

    final safeIndex = initialIndex.clamp(0, sources.length - 1);
    mediaItem.add(items[safeIndex]);
    await _player.setAudioSource(
      ConcatenatingAudioSource(children: sources),
      initialIndex: safeIndex,
    );
  }

  Future<void> playSongAt(int index) async {
    if (index < 0 || index >= _songs.length) return;
    await _player.seek(Duration.zero, index: index);
    await play();
  }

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
  Future<void> skipToNext() async {
    if (_player.hasNext) {
      await _player.seekToNext();
    } else if (_songs.isNotEmpty) {
      await _player.seek(Duration.zero, index: 0);
    }
    if (!_player.playing) await play();
  }

  @override
  Future<void> skipToPrevious() async {
    if (_player.position.inSeconds > 3) {
      await _player.seek(Duration.zero);
    } else if (_player.hasPrevious) {
      await _player.seekToPrevious();
    } else if (_songs.isNotEmpty) {
      await _player.seek(Duration.zero, index: _songs.length - 1);
    }
    if (!_player.playing) await play();
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final enabled = shuffleMode != AudioServiceShuffleMode.none;
    await _player.setShuffleModeEnabled(enabled);
    if (enabled) {
      await _player.shuffle();
    }
    _broadcastState(_player.playbackEvent);
  }

  Future<void> setVolumeLevel(double volume) async {
    _userVolume = volume.clamp(0.0, 1.0);
    if (!_isDucked) {
      await _player.setVolume(_userVolume);
    }
  }

  /// Drops playback volume to 18% while Jolly is listening for a voice command.
  Future<void> duck() async {
    _isDucked = true;
    await _player.setVolume((_userVolume * 0.18).clamp(0.04, 0.25));
  }

  /// Restores user volume after voice command completes.
  Future<void> unduck() async {
    _isDucked = false;
    await _player.setVolume(_userVolume);
  }
}
