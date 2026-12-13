part of 'immersive_vinyl_turntable.dart';

class _VinylRecessPainter extends CustomPainter {
  const _VinylRecessPainter({required this.dark, required this.inset});

  final bool dark;
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final width = size.shortestSide;
    final center = bounds.center;
    final radius = width / 2;
    final lightOffset = Offset(width * 0.008, width * 0.012);
    canvas.save();
    canvas.clipPath(Path()..addOval(bounds));

    final rim =
        Paint()
          ..color = Colors.white.withValues(alpha: dark ? 0.09 : 0.48)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 0.009);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(bounds.inflate(width))
        ..addOval(
          Rect.fromCircle(center: center - lightOffset, radius: radius),
        ),
      rim,
    );

    final innerShadow =
        Paint()
          ..color = Colors.black.withValues(alpha: dark ? 0.38 : 0.19)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 0.018);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(bounds.inflate(width))
        ..addOval(
          Rect.fromCircle(center: center + lightOffset, radius: radius),
        ),
      innerShadow,
    );
    final recordRadius = radius - inset;
    canvas.drawCircle(
      center + lightOffset * 0.72,
      recordRadius,
      Paint()
        ..color = const Color(0x76000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 0.008),
    );
    canvas.drawCircle(
      center.translate(0, width * 0.004),
      recordRadius,
      Paint()..color = const Color(0x990d0d10),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_VinylRecessPainter oldDelegate) =>
      oldDelegate.dark != dark || oldDelegate.inset != inset;
}

class _VinylSpindlePainter extends CustomPainter {
  const _VinylSpindlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * 0.015;
    canvas.drawCircle(
      center.translate(radius * 0.28, radius * 0.35),
      radius * 1.19,
      Paint()
        ..color = const Color(0x94000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.32),
    );
    final bounds = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xffc4c4c2), Color(0xff727477), Color(0xff2f3135)],
        ).createShader(bounds),
    );
    canvas.drawCircle(
      center.translate(0, -radius * 0.18),
      radius * 0.62,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xfff7f5f0), Color(0xff929499)],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_VinylSpindlePainter oldDelegate) => false;
}

class _VinylGroovePainter extends CustomPainter {
  const _VinylGroovePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final disc = Rect.fromCircle(center: center, radius: radius);
    // The light stays fixed while the label turns under it.
    final sheen = const SweepGradient(
      transform: GradientRotation(-0.45),
      colors: [
        Color(0x40ffffff),
        Color(0x10ffffff),
        Color(0x280d0b11),
        Color(0x00ffffff),
        Color(0x30ffffff),
        Color(0x0affffff),
        Color(0x290d0b11),
        Color(0x00ffffff),
        Color(0x40ffffff),
      ],
      stops: [0, .045, .18, .35, .53, .59, .72, .95, 1],
    ).createShader(disc);
    canvas.drawCircle(center, radius, Paint()..shader = sheen);

    final groove = Paint()..style = PaintingStyle.stroke;
    final pitch = radius * .0076;
    for (var index = 0; index < 40; index++) {
      final gap = index == 12 || index == 27;
      groove
        ..strokeWidth = pitch * (gap ? .85 : .36)
        ..color = (index.isEven ? Colors.white : Colors.black).withValues(
          alpha: gap ? .07 : .021 + .013 * math.sin(index * 2.3),
        );
      canvas.drawCircle(center, radius * .671 + pitch * index, groove);
    }
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0x18000000),
            Color(0x00000000),
            Color(0x00000000),
            Color(0x30ffffff),
            Color(0x40000000),
          ],
          stops: [.67, .70, .95, .974, 1],
        ).createShader(disc),
    );
  }

  @override
  bool shouldRepaint(_VinylGroovePainter oldDelegate) => false;
}

class _VinylArmPainter extends CustomPainter {
  _VinylArmPainter(this.contact, this.rotation) : super(repaint: rotation);

  final double contact;
  final Animation<double> rotation;

  static const _counterweight = Rect.fromLTWH(-3.6, -11, 7.2, 4.6);

  static const _playAngle = .20;
  static const _sway = .010;
  static const _secondHarmonic = .003;
  static const _hubRadius = 3.65;

  static const _clearance = 1.0;
  static final _outerRadius = _counterweight.topRight.distance + _clearance;
  static final _track = _buildCounterweightTrack();

  static Path _buildCounterweightTrack() {
    // The end walls follow the weight at rest and at its furthest rotation.
    const travel = _playAngle + _sway + _secondHarmonic;
    const corner = Radius.circular(1.9);
    final halfWidth = _counterweight.right + _clearance;
    final inner = -_counterweight.bottom - _clearance;
    final tangent = math.asin(
      (halfWidth - corner.x) / (_outerRadius - corner.x),
    );
    final wallTop = -(_outerRadius - corner.x) * math.cos(tangent);
    Offset rotated(double x, double y) => Offset(
      x * math.cos(travel) - y * math.sin(travel),
      x * math.sin(travel) + y * math.cos(travel),
    );
    final wallEnd = rotated(halfWidth, -inner - corner.y);

    return Path()
      ..moveTo(-halfWidth, wallTop)
      ..arcToPoint(
        Offset.fromDirection(-math.pi / 2 - tangent, _outerRadius),
        radius: corner,
      )
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: _outerRadius),
        -math.pi / 2 - tangent,
        travel + 2 * tangent,
        false,
      )
      ..arcToPoint(rotated(halfWidth, wallTop), radius: corner)
      ..lineTo(wallEnd.dx, wallEnd.dy)
      ..arcToPoint(rotated(halfWidth - corner.x, -inner), radius: corner)
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: inner),
        -math.pi / 2 + travel,
        -travel,
        false,
      )
      ..lineTo(-halfWidth + corner.x, -inner)
      ..arcToPoint(Offset(-halfWidth, -inner - corner.y), radius: corner)
      ..close();
  }

  void _paintCounterweightTrack(Canvas canvas, Offset pivot) {
    final track = _track.shift(pivot);
    final bounds = Rect.fromCircle(center: pivot, radius: _outerRadius);
    final rim =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = .36;
    canvas.drawPath(
      track.shift(const Offset(0, .14)),
      rim..color = const Color(0x40ffffff),
    );
    canvas.drawPath(track, rim..color = const Color(0x99000000));
    canvas.drawPath(
      track,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0x46000000),
            Color(0x18000000),
            Color(0x38000000),
            Color(0xb0000000),
          ],
          stops: [.43, .56, .86, 1],
        ).createShader(bounds),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    const pivot = Offset(89, 14);
    _paintCounterweightTrack(canvas, pivot);
    final shadow =
        Paint()
          ..color = const Color(0x96000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2);
    canvas.drawCircle(
      pivot.translate(.78, 1.05),
      _hubRadius,
      Paint()
        ..color = const Color(0x78000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .76),
    );
    canvas.drawCircle(
      pivot.translate(0, .65),
      _hubRadius,
      Paint()..color = const Color(0xff202124),
    );
    final rest = RRect.fromRectAndRadius(
      Rect.fromCenter(center: pivot.translate(0, 25), width: 6, height: 3.4),
      const Radius.circular(0.85),
    );
    canvas.drawRRect(rest.shift(const Offset(0.45, 0.8)), shadow);
    canvas.drawRRect(
      rest,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xff838489), Color(0xff35363a), Color(0xff16171a)],
        ).createShader(rest.outerRect),
    );
    for (final side in [-1, 1]) {
      canvas.drawCircle(
        rest.center.translate(side * 2.05, 0),
        0.62,
        Paint()..color = const Color(0xffb9b9b8),
      );
    }
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    final phase = rotation.value * 2 * math.pi;
    final sway =
        _sway * math.sin(phase) + _secondHarmonic * math.sin(phase * 2);
    canvas.rotate(contact * (_playAngle + sway));
    const headshell = Offset(-8, 63);
    final arm =
        Path()
          ..moveTo(0, -7)
          ..lineTo(0, 43)
          ..cubicTo(0, 51, -3, 54, headshell.dx, headshell.dy);
    final metal =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      arm.shift(const Offset(1.3, 1.5)),
      shadow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8,
    );
    canvas.drawPath(
      arm,
      metal
        ..color = const Color(0xff25262a)
        ..strokeWidth = 2.2,
    );
    canvas.drawPath(
      arm.shift(const Offset(-0.12, 0)),
      metal
        ..color = const Color(0xff969598)
        ..strokeWidth = 1.55,
    );
    canvas.drawPath(
      arm.shift(const Offset(-0.43, 0)),
      metal
        ..color = const Color(0xffedeae5)
        ..strokeWidth = 0.46,
    );
    const counterweight = _counterweight;
    final weight = RRect.fromRectAndRadius(
      counterweight,
      const Radius.circular(0.55),
    );
    canvas.drawRRect(
      weight.shift(const Offset(0.55, 0.85)),
      Paint()
        ..color = const Color(0x75000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.65),
    );
    canvas.drawRRect(
      weight,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0xff303033),
            Color(0xffc4c1b9),
            Color(0xfff6f5ef),
            Color(0xff727275),
            Color(0xff303033),
            Color(0xff898886),
          ],
        ).createShader(counterweight),
    );
    for (final y in [counterweight.top + .8, counterweight.bottom - .9]) {
      canvas.drawLine(
        Offset(counterweight.left, y),
        Offset(counterweight.right, y),
        metal
          ..color = const Color(0x80000000)
          ..strokeWidth = 0.22,
      );
      canvas.drawLine(
        Offset(counterweight.left, y + 0.22),
        Offset(counterweight.right, y + 0.22),
        metal
          ..color = const Color(0x6affffff)
          ..strokeWidth = 0.16,
      );
    }
    canvas.translate(headshell.dx, headshell.dy);
    canvas.rotate(0.59);
    const lift = Rect.fromLTWH(1.5, -0.35, 6.3, 0.72);
    canvas.drawRRect(
      RRect.fromRectAndRadius(lift, const Radius.circular(0.36)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xfffaf9ef), Color(0xff99999c), Color(0xff37383b)],
        ).createShader(lift),
    );
    final cartridge = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-2.1, -2.7, 4.2, 7.5),
      const Radius.circular(0.85),
    );
    canvas.drawRRect(
      cartridge.shift(Offset(0.7, 1.6 - contact * 0.8)),
      Paint()
        ..color = const Color(0x9c000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.9),
    );
    canvas.drawRRect(
      cartridge,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xff6c6e70), Color(0xffd2d0c9), Color(0xff444549)],
        ).createShader(cartridge.outerRect),
    );
    canvas.drawCircle(
      const Offset(0, -0.75),
      0.66,
      Paint()..color = const Color(0xff424349),
    );
    canvas.drawCircle(
      const Offset(-0.08, -0.84),
      0.45,
      Paint()..color = const Color(0xffc6c5bf),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-1.3, 2.7, 2.6, 2.2),
        const Radius.circular(0.45),
      ),
      Paint()..color = const Color(0xff303033),
    );
    canvas.restore();
    final hub = Rect.fromCircle(center: pivot, radius: _hubRadius - .22);
    canvas.drawCircle(
      pivot,
      _hubRadius,
      Paint()..color = const Color(0xff151517),
    );
    canvas.drawOval(
      hub,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            Color(0xff414246),
            Color(0xffedeae1),
            Color(0xff5a5b5f),
            Color(0xff99999b),
            Color(0xffe2ded7),
            Color(0xff414246),
          ],
        ).createShader(hub),
    );
    canvas.drawCircle(
      pivot,
      _hubRadius * .72,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff707074), Color(0xff151518), Color(0xff37383c)],
        ).createShader(hub),
    );
    canvas.drawCircle(pivot, .98, Paint()..color = const Color(0xffaaa9a5));
    canvas.drawLine(
      pivot.translate(-.54, .27),
      pivot.translate(.54, -.27),
      Paint()
        ..color = const Color(0xff39393c)
        ..strokeWidth = .25,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_VinylArmPainter oldDelegate) =>
      oldDelegate.contact != contact;
}
