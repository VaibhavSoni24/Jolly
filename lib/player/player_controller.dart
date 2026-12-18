import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:palette_generator/palette_generator.dart';

import '../core/models/song.dart';
import '../core/theme/jolly_theme.dart';
import 'jolly_audio_handler.dart';

class PlayerController extends ChangeNotifier {
  final JollyAudioHandler? _handler;

  List<Song> _songs = [];
  Song? _currentSong;
  bool _isPlaying = false;
  bool _shuffleEnabled = false;
  double _volume = 0.85;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Color _dynamicAccent = JollyTheme.lime;

  final List<StreamSubscription<dynamic>> _subs = [];

  PlayerController(this._handler) {
    _bindHandler();
  }

  List<Song> get songs => _songs;
  Song? get currentSong => _currentSong;
  bool get isPlaying => _isPlaying;
  bool get shuffleEnabled => _shuffleEnabled;
  double get volume => _volume;
  Duration get position => _position;
  Duration get duration => _duration;
  Color get dynamicAccent => _dynamicAccent;

  void _bindHandler() {
    final handler = _handler;
    if (handler == null) return;

    _subs.add(handler.playbackState.listen((state) {
      _isPlaying = state.playing;
      _shuffleEnabled = state.shuffleMode != AudioServiceShuffleMode.none;
      notifyListeners();
    }));

    _subs.add(handler.mediaItem.listen((item) {
      if (item == null) return;
      final match = _songs.where((s) => s.id == item.id).firstOrNull;
      if (match != null && match.id != _currentSong?.id) {
        _currentSong = match;
        _duration = match.duration;
        _updateDynamicPalette(match);
        notifyListeners();
      }
    }));

    _subs.add(handler.player.positionStream.listen((pos) {
      _position = pos;
      notifyListeners();
    }));

    _subs.add(handler.player.durationStream.listen((dur) {
      if (dur != null) {
        _duration = dur;
        notifyListeners();
      }
    }));
  }

  Future<void> _updateDynamicPalette(Song song) async {
    final bytes = song.artworkBytes;
    if (bytes == null || bytes.isEmpty) {
      _dynamicAccent = JollyTheme.lime;
      notifyListeners();
      return;
    }
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        MemoryImage(bytes),
        maximumColorCount: 8,
      );
      _dynamicAccent = palette.vibrantColor?.color ??
          palette.dominantColor?.color ??
          JollyTheme.lime;
      notifyListeners();
    } catch (_) {
      _dynamicAccent = JollyTheme.lime;
    }
  }

  Future<void> loadLibrary(List<Song> songs) async {
    _songs = List.of(songs);
    if (_handler != null && _songs.isNotEmpty) {
      await _handler.setLibraryQueue(_songs);
      _currentSong ??= _songs.first;
      _duration = _currentSong?.duration ?? Duration.zero;
    }
    notifyListeners();
  }

  Future<void> playSong(Song song) async {
    final idx = _songs.indexWhere((s) => s.id == song.id);
    if (idx == -1) return;
    _currentSong = song;
    _duration = song.duration;
    _updateDynamicPalette(song);
    if (_handler != null) {
      await _handler.playSongAt(idx);
    } else {
      _isPlaying = true;
    }
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    if (_isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> play() async {
    if (_currentSong == null && _songs.isNotEmpty) {
      await playSong(_songs.first);
      return;
    }
    await _handler?.play();
    _isPlaying = true;
    notifyListeners();
  }

  Future<void> pause() async {
    await _handler?.pause();
    _isPlaying = false;
    notifyListeners();
  }

  Future<void> next() async {
    if (_songs.isEmpty) return;
    if (_handler != null) {
      await _handler.skipToNext();
    } else {
      final idx = _currentSong == null
          ? 0
          : (_songs.indexWhere((s) => s.id == _currentSong!.id) + 1) %
              _songs.length;
      await playSong(_songs[idx]);
    }
  }

  Future<void> previous() async {
    if (_songs.isEmpty) return;
    if (_handler != null) {
      await _handler.skipToPrevious();
    } else {
      final idx = _currentSong == null
          ? 0
          : (_songs.indexWhere((s) => s.id == _currentSong!.id) - 1) %
              _songs.length;
      await playSong(_songs[idx < 0 ? _songs.length - 1 : idx]);
    }
  }

  Future<void> seek(Duration position) async {
    await _handler?.seek(position);
    _position = position;
    notifyListeners();
  }

  Future<void> setShuffle(bool enabled) async {
    _shuffleEnabled = enabled;
    await _handler?.setShuffleMode(
      enabled ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none,
    );
    notifyListeners();
  }

  Future<void> toggleShuffle() => setShuffle(!_shuffleEnabled);

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
    await _handler?.setVolumeLevel(_volume);
    notifyListeners();
  }

  Future<void> adjustVolume(double delta) => setVolume(_volume + delta);

  Future<void> duckForVoice() async {
    await _handler?.duck();
  }

  Future<void> unduckAfterVoice() async {
    await _handler?.unduck();
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    super.dispose();
  }
}
