part of 'mini_mode_surface.dart';

class _MiniModeIcon extends StatelessWidget {
  const _MiniModeIcon({
    required this.icon,
    required this.color,
    required this.size,
  });

  final _MiniModeIconName icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (icon == _MiniModeIconName.heart ||
        icon == _MiniModeIconName.heartFilled) {
      return SmPlayerFavoriteIcon(
        key: const ValueKey('MiniMode.Icon.Favorite'),
        favorite: icon == _MiniModeIconName.heartFilled,
        size: size,
        color: color,
        pulseColor: _MiniModeButtonState._favoriteAccent,
      );
    }
    final mediaControlIcon = _miniModeMediaControlIcon(icon);
    if (mediaControlIcon != null) {
      return MediaControlIconGlyph(
        key: ValueKey('MiniMode.Icon.${icon.name}'),
        icon: mediaControlIcon,
        size: size,
        color: color,
      );
    }
    return SizedBox.square(
      key: ValueKey('MiniMode.Icon.${icon.name}'),
      dimension: size,
      child: CustomPaint(painter: _MiniModeIconPainter(icon, color)),
    );
  }
}

enum _MiniModeIconName {
  arrowLeft,
  expand,
  previous,
  next,
  play,
  pause,
  dice,
  listPlayback,
  shuffle,
  repeat,
  repeatOne,
  heart,
  heartFilled,
  voice,
  volume,
  volumeOff,
  volumeLow,
  volumeMedium,
  volumeMuted,
}

_MiniModeIconName _miniModePlaybackModeIcon(PlaybackMode mode) {
  return switch (mode) {
    PlaybackMode.once => _MiniModeIconName.listPlayback,
    PlaybackMode.shuffle => _MiniModeIconName.shuffle,
    PlaybackMode.repeat => _MiniModeIconName.repeat,
    PlaybackMode.repeatOne => _MiniModeIconName.repeatOne,
  };
}

String _miniModePlaybackModeName(SmPlayerI18n i18n, PlaybackMode mode) {
  return switch (mode) {
    PlaybackMode.once => i18n.t('player.playbackModeList'),
    PlaybackMode.shuffle => i18n.t('player.playbackModeShuffle'),
    PlaybackMode.repeat => i18n.t('player.playbackModeRepeat'),
    PlaybackMode.repeatOne => i18n.t('player.playbackModeRepeatOne'),
  };
}

_MiniModeIconName _miniModeVolumeIcon(int volume, bool isMuted) {
  if (isMuted) {
    return _MiniModeIconName.volumeMuted;
  }
  if (volume <= 0) {
    return _MiniModeIconName.volumeOff;
  }
  if (volume < 34) {
    return _MiniModeIconName.volumeLow;
  }
  if (volume < 67) {
    return _MiniModeIconName.volumeMedium;
  }
  return _MiniModeIconName.volume;
}

IconData? _miniModeMediaControlIcon(_MiniModeIconName icon) {
  return switch (icon) {
    _MiniModeIconName.previous => mediaControlPreviousIcon,
    _MiniModeIconName.next => mediaControlNextIcon,
    _MiniModeIconName.play => mediaControlPlayIcon,
    _MiniModeIconName.pause => mediaControlPauseIcon,
    _MiniModeIconName.shuffle => mediaControlQuickPlayIcon,
    _MiniModeIconName.listPlayback => mediaControlPlaybackModeIcon(
      PlaybackMode.once,
    ),
    _MiniModeIconName.voice => mediaControlVoiceIcon,
    _MiniModeIconName.repeat => mediaControlPlaybackModeIcon(
      PlaybackMode.repeat,
    ),
    _MiniModeIconName.repeatOne => mediaControlPlaybackModeIcon(
      PlaybackMode.repeatOne,
    ),
    _MiniModeIconName.volumeMuted => playerVolumeIcon(50, true),
    _MiniModeIconName.volumeOff => playerVolumeIcon(0, false),
    _MiniModeIconName.volumeLow => playerVolumeIcon(20, false),
    _MiniModeIconName.volumeMedium => playerVolumeIcon(50, false),
    _MiniModeIconName.volume => playerVolumeIcon(80, false),
    _MiniModeIconName.dice ||
    _MiniModeIconName.arrowLeft ||
    _MiniModeIconName.expand ||
    _MiniModeIconName.heart ||
    _MiniModeIconName.heartFilled => null,
  };
}

class _MiniModeIconPainter extends CustomPainter {
  const _MiniModeIconPainter(this.icon, this.color);

  final _MiniModeIconName icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24;
    canvas.save();
    canvas.scale(scale);
    final strokeWidth =
        icon == _MiniModeIconName.volume ||
                icon == _MiniModeIconName.volumeOff ||
                icon == _MiniModeIconName.volumeLow ||
                icon == _MiniModeIconName.volumeMedium ||
                icon == _MiniModeIconName.volumeMuted
            ? 1.3
            : icon == _MiniModeIconName.dice
            ? 1.55
            : icon == _MiniModeIconName.expand
            ? 1.7
            : 2.2;
    final stroke =
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
    final fill =
        Paint()
          ..color = color
          ..style = PaintingStyle.fill;

    switch (icon) {
      case _MiniModeIconName.arrowLeft:
        _drawPolyline(canvas, stroke, const [
          Offset(15, 18),
          Offset(9, 12),
          Offset(15, 6),
        ]);
      case _MiniModeIconName.expand:
        _drawPolyline(canvas, stroke, const [
          Offset(11, 5),
          Offset(19, 5),
          Offset(19, 13),
        ]);
        _drawPolyline(canvas, stroke, const [Offset(19, 5), Offset(12, 12)]);
        _drawPolyline(canvas, stroke, const [
          Offset(13, 19),
          Offset(5, 19),
          Offset(5, 11),
        ]);
        _drawPolyline(canvas, stroke, const [Offset(5, 19), Offset(12, 12)]);
      case _MiniModeIconName.previous:
        _drawSkipTransport(canvas, stroke, reverse: true);
      case _MiniModeIconName.next:
        _drawSkipTransport(canvas, stroke, reverse: false);
      case _MiniModeIconName.listPlayback:
        _drawListPlayback(canvas, stroke);
      case _MiniModeIconName.repeat:
        _drawRepeat(canvas, stroke, false);
      case _MiniModeIconName.repeatOne:
        _drawRepeat(canvas, stroke, true);
      case _MiniModeIconName.voice:
        _drawVoice(canvas, stroke);
      case _MiniModeIconName.volume:
      case _MiniModeIconName.volumeOff:
      case _MiniModeIconName.volumeLow:
      case _MiniModeIconName.volumeMedium:
      case _MiniModeIconName.volumeMuted:
        _drawVolume(canvas, stroke, fill);
      case _MiniModeIconName.dice:
        _drawDice(canvas, stroke, fill);
      case _MiniModeIconName.play:
      case _MiniModeIconName.pause:
      case _MiniModeIconName.shuffle:
      case _MiniModeIconName.heart:
      case _MiniModeIconName.heartFilled:
        break;
    }
    canvas.restore();
  }

  void _drawDice(Canvas canvas, Paint stroke, Paint fill) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(4, 4, 16, 16),
        const Radius.circular(3.5),
      ),
      stroke,
    );
    for (final point in const [
      Offset(8.5, 8.5),
      Offset(15.5, 8.5),
      Offset(12, 12),
      Offset(8.5, 15.5),
      Offset(15.5, 15.5),
    ]) {
      canvas.drawCircle(point, 0.9, fill);
    }
  }

  void _drawRepeat(Canvas canvas, Paint stroke, bool repeatOne) {
    _drawPolyline(canvas, stroke, const [
      Offset(17, 2),
      Offset(21, 6),
      Offset(17, 10),
    ]);
    canvas.drawLine(const Offset(3, 11), const Offset(3, 9), stroke);
    canvas.drawArc(const Rect.fromLTWH(3, 6, 6, 6), pi, pi / 2, false, stroke);
    canvas.drawLine(const Offset(6, 6), const Offset(21, 6), stroke);
    _drawPolyline(canvas, stroke, const [
      Offset(7, 22),
      Offset(3, 18),
      Offset(7, 14),
    ]);
    canvas.drawLine(const Offset(21, 13), const Offset(21, 15), stroke);
    canvas.drawArc(const Rect.fromLTWH(15, 12, 6, 6), 0, pi / 2, false, stroke);
    canvas.drawLine(const Offset(18, 18), const Offset(3, 18), stroke);
    if (repeatOne) {
      final textPainter = TextPainter(
        text: TextSpan(
          text: '1',
          style: TextStyle(
            color: color,
            fontSize: 8,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      textPainter.paint(
        canvas,
        Offset(12 - textPainter.width / 2, 12 - textPainter.height / 2),
      );
    }
  }

  void _drawSkipTransport(
    Canvas canvas,
    Paint stroke, {
    required bool reverse,
  }) {
    canvas.save();
    if (reverse) {
      canvas.translate(24, 0);
      canvas.scale(-1, 1);
    }
    final path = _roundedMiniModeTransportPolygon(const [
      Offset(7.25, 5.5),
      Offset(16.25, 12),
      Offset(7.25, 18.5),
    ], 1.5);
    canvas.drawPath(path, stroke);
    canvas.drawLine(const Offset(18, 5.75), const Offset(18, 18.25), stroke);
    canvas.restore();
  }

  void _drawListPlayback(Canvas canvas, Paint stroke) {
    canvas.drawLine(const Offset(4, 6), const Offset(14, 6), stroke);
    canvas.drawLine(const Offset(4, 12), const Offset(13, 12), stroke);
    canvas.drawLine(const Offset(4, 18), const Offset(10, 18), stroke);
    canvas.drawLine(const Offset(17, 8), const Offset(17, 17), stroke);
    canvas.drawPath(
      Path()
        ..moveTo(17, 8)
        ..quadraticBezierTo(20.5, 9, 21, 6.5),
      stroke,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(15.4, 18.1),
        width: 5.1,
        height: 4.1,
      ),
      stroke,
    );
  }

  void _drawVoice(Canvas canvas, Paint stroke) {
    const centerX = 12.0;
    final micBody = RRect.fromRectAndRadius(
      const Rect.fromLTWH(8.3, 3.2, 7.4, 11.8),
      const Radius.circular(3.7),
    );
    canvas.drawRRect(micBody, stroke);
    final cradle =
        Path()
          ..moveTo(5.8, 11.2)
          ..cubicTo(5.8, 15.0, 8.5, 17.8, centerX, 17.8)
          ..cubicTo(15.5, 17.8, 18.2, 15.0, 18.2, 11.2);
    canvas.drawPath(cradle, stroke);
    canvas.drawLine(
      const Offset(centerX, 17.8),
      const Offset(centerX, 20.9),
      stroke,
    );
    canvas.drawLine(const Offset(9.0, 20.9), const Offset(15.0, 20.9), stroke);
  }

  void _drawVolume(Canvas canvas, Paint stroke, Paint fill) {
    final speaker =
        Path()
          ..moveTo(4.7, 9.4)
          ..lineTo(7.9, 9.4)
          ..lineTo(12.1, 5.7)
          ..quadraticBezierTo(13, 4.9, 13, 6.15)
          ..lineTo(13, 17.85)
          ..quadraticBezierTo(13, 19.1, 12.1, 18.3)
          ..lineTo(7.9, 14.6)
          ..lineTo(4.7, 14.6)
          ..quadraticBezierTo(3.9, 14.6, 3.9, 13.8)
          ..lineTo(3.9, 10.2)
          ..quadraticBezierTo(3.9, 9.4, 4.7, 9.4)
          ..close();
    canvas.drawPath(speaker, stroke);
    if (icon == _MiniModeIconName.volumeMuted) {
      canvas.drawLine(const Offset(16, 10), const Offset(20, 14), stroke);
      canvas.drawLine(const Offset(20, 10), const Offset(16, 14), stroke);
      return;
    }
    if (icon == _MiniModeIconName.volumeOff) {
      return;
    }
    canvas.drawArc(
      const Rect.fromLTWH(13.8, 8.4, 4.2, 7.2),
      -0.78,
      1.56,
      false,
      stroke,
    );
    if (icon == _MiniModeIconName.volumeLow) {
      return;
    }
    canvas.drawArc(
      const Rect.fromLTWH(14.8, 6.4, 7.2, 11.2),
      -0.78,
      1.56,
      false,
      stroke,
    );
    if (icon == _MiniModeIconName.volumeMedium) {
      return;
    }
    canvas.drawArc(
      const Rect.fromLTWH(15.5, 4.4, 10.4, 15.2),
      -0.78,
      1.56,
      false,
      stroke,
    );
  }

  void _drawPolyline(Canvas canvas, Paint paint, List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _MiniModeIconPainter oldDelegate) {
    return oldDelegate.icon != icon || oldDelegate.color != color;
  }
}

Path _roundedMiniModeTransportPolygon(List<Offset> points, double radius) {
  final path = Path();
  for (var index = 0; index < points.length; index += 1) {
    final previous = points[(index - 1 + points.length) % points.length];
    final current = points[index];
    final next = points[(index + 1) % points.length];
    final incoming = previous - current;
    final outgoing = next - current;
    final incomingLength = incoming.distance;
    final outgoingLength = outgoing.distance;
    final cornerRadius = min(radius, min(incomingLength, outgoingLength) / 2);
    final start = current + incoming / incomingLength * cornerRadius;
    final end = current + outgoing / outgoingLength * cornerRadius;
    if (index == 0) {
      path.moveTo(start.dx, start.dy);
    } else {
      path.lineTo(start.dx, start.dy);
    }
    path.quadraticBezierTo(current.dx, current.dy, end.dx, end.dy);
  }
  return path..close();
}

String? resolvePlayerLyricLine({
  required LyricsSnapshot? lyrics,
  required LibrarySong? song,
  required double progressSeconds,
  required double durationSeconds,
}) {
  final snapshot = lyrics;
  if (snapshot == null || snapshot.lines.isEmpty || song == null) {
    return null;
  }
  final effectiveDurationSeconds =
      durationSeconds > 0 ? durationSeconds : song.duration.toDouble();
  final adjustedProgressSeconds = max(
    0.0,
    progressSeconds + song.lyricsOffsetMs / 1000,
  );
  final progressRatio =
      effectiveDurationSeconds > 0
          ? adjustedProgressSeconds / effectiveDurationSeconds
          : 0.0;
  return resolveLyricText(
    lyrics: snapshot,
    progressSeconds: adjustedProgressSeconds,
    progressRatio: progressRatio,
  );
}
