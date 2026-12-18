enum JollyIntentType {
  playSong,
  resume,
  pause,
  next,
  previous,
  shuffleOn,
  shuffleOff,
  volumeUp,
  volumeDown,
  volumeSet,
  downloadSong,
  confirmYes,
  confirmNo,
  help,
  unknown,
}

class JollyIntent {
  final JollyIntentType type;
  final String? query;
  final double? value;
  final String rawText;

  const JollyIntent({
    required this.type,
    required this.rawText,
    this.query,
    this.value,
  });

  @override
  String toString() =>
      'JollyIntent(type: $type, query: $query, value: $value, raw: "$rawText")';
}
