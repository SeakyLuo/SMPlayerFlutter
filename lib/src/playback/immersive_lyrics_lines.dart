part of 'immersive_mode_lyrics.dart';

String formatImmersiveModeLyricSeekTimeValue(double seconds) {
  final wholeSeconds = seconds.floor();
  final minutes = wholeSeconds ~/ 60;
  final remainingSeconds = wholeSeconds % 60;
  return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
}

class _ImmersiveLyricsLine {
  const _ImmersiveLyricsLine({
    required this.id,
    required this.text,
    required this.seekSeconds,
    required this.active,
  });

  final int id;
  final String text;
  final double seekSeconds;
  final bool active;
}

List<_ImmersiveLyricsLine> _getImmersiveLyricsLines({
  required LyricsSnapshot? lyrics,
  required double progressSeconds,
  required double durationSeconds,
}) {
  final snapshot = lyrics;
  if (snapshot == null || snapshot.lines.isEmpty) {
    return const [];
  }

  final lines =
      snapshot.lines.where((line) => line.text.trim().isNotEmpty).toList();
  if (lines.isEmpty) {
    return const [];
  }
  final lastLineIndex = max(1, lines.length - 1);
  final progressRatio =
      durationSeconds > 0 ? (progressSeconds / durationSeconds).clamp(0, 1) : 0;
  final timedLines = lines.where((line) => line.timestampMs != null).toList();
  if (timedLines.isNotEmpty) {
    final progressMs = (progressSeconds * 1000).floor();
    var activeLineId = timedLines.first.id;
    for (final line in timedLines) {
      if (line.timestampMs! > progressMs) {
        break;
      }
      activeLineId = line.id;
    }
    return [
      for (var index = 0; index < lines.length; index += 1)
        _ImmersiveLyricsLine(
          id: lines[index].id,
          text: lines[index].text.trim(),
          seekSeconds:
              lines[index].timestampMs == null
                  ? durationSeconds * (index / lastLineIndex)
                  : lines[index].timestampMs! / 1000,
          active: lines[index].id == activeLineId,
        ),
    ];
  }

  final activeIndex = min(
    lines.length - 1,
    (lines.length * progressRatio).floor(),
  );
  return [
    for (var index = 0; index < lines.length; index += 1)
      _ImmersiveLyricsLine(
        id: lines[index].id,
        text: lines[index].text.trim(),
        seekSeconds: durationSeconds * (index / lastLineIndex),
        active: index == activeIndex,
      ),
  ];
}
