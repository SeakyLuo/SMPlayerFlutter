part of 'now_playing_gallery_stage.dart';

class AlbumShelfCase extends StatelessWidget {
  const AlbumShelfCase({
    super.key,
    required this.album,
    required this.size,
    required this.frontFacing,
    required this.pointerDelta,
  });

  final GalleryAlbum album;
  final double size;
  final bool frontFacing;
  final ValueNotifier<Offset> pointerDelta;

  static const hoverCurve = Curves.easeOutCubic;

  static Duration hoverDuration(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 160);

  static double hoverLift(double size) => size * 0.055 + 5;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final thickness = size * 0.07;

    final textures = <_CaseSurface, Widget>{};
    return TweenAnimationBuilder<double>(
      tween: Tween(end: frontFacing ? 1.0 : 0.0),
      duration: hoverDuration(context),
      curve: hoverCurve,
      builder:
          (context, progress, _) => ValueListenableBuilder<Offset>(
            valueListenable: pointerDelta,
            builder:
                (context, delta, _) => TweenAnimationBuilder<Offset>(
                  tween: Tween(end: _galleryPointerTilt(delta)),
                  duration: const Duration(milliseconds: 110),
                  curve: Curves.easeOut,
                  builder:
                      (context, tilt, _) => _buildCase(
                        scheme: scheme,
                        thickness: thickness,
                        progress: progress,
                        tilt: tilt * progress,
                        textures: textures,
                      ),
                ),
          ),
    );
  }

  Widget _buildCase({
    required ColorScheme scheme,
    required double thickness,
    required double progress,
    required Offset tilt,
    required Map<_CaseSurface, Widget> textures,
  }) {
    final yaw = 0.23 * (1 - progress);
    final zoom = 1 + 0.06 * progress;
    final center = size / 2;
    final baseline = size;
    final cameraDistance = size * 6;
    final nearEdgeDepth =
        (size * math.sin(yaw) + thickness * math.cos(yaw)) / 2;
    final nearEdgeScale = cameraDistance / (cameraDistance - nearEdgeDepth);
    final projection =
        Matrix4.translationValues(
            center,
            baseline - size * nearEdgeScale / 2 - hoverLift(size) * progress,
            0,
          )
          ..multiply(Matrix4.diagonal3Values(zoom, zoom, 1))
          ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / cameraDistance));
    final faces = _projectCaseFaces(
      index: 0,
      size: size,
      thickness: thickness,
      model: Matrix4.rotationY(yaw + tilt.dx)..rotateX(tilt.dy),
      projection: projection,
    )..sort((a, b) => a.depth.compareTo(b.depth));

    return CustomPaint(
      painter: _ShelfCaseContactShadow(
        base: Offset(center, baseline - size * 0.023),
        span: size * (math.cos(yaw) + 0.14),
        color: scheme.shadow,
        lift: progress,
        coverOutline:
            faces
                .firstWhere((face) => face.surface == _CaseSurface.front)
                .outline,
      ),
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          for (final face in faces) ...[
            Positioned(
              key: ValueKey(face.surface),
              left: 0,
              top: 0,
              width: face.size.width,
              height: face.size.height,
              child: Transform(
                transform: face.transform,
                transformHitTests: false,
                child: textures.putIfAbsent(
                  face.surface,
                  () => face.buildTexture(
                    album,
                    size,
                    scheme,
                    shelfLighting: true,
                  ),
                ),
              ),
            ),
            if (face.surface == _CaseSurface.front && album.selection != null)
              ..._caseSelectionLayers(
                face: face,
                album: album,
                foreground: true,
              ),
          ],
        ],
      ),
    );
  }
}

class _ShelfCaseContactShadow extends CustomPainter {
  const _ShelfCaseContactShadow({
    required this.base,
    required this.span,
    required this.color,
    required this.lift,
    required this.coverOutline,
  });

  final Offset base;
  final double span;
  final Color color;
  final double lift;
  final Path coverOutline;

  @override
  void paint(Canvas canvas, Size size) {
    final offset = size.height * (0.015 + 0.025 * lift);
    final blur = size.height * (0.025 + 0.015 * lift);
    canvas.drawPath(
      coverOutline.shift(Offset(0, offset)),
      Paint()
        ..color = color.withValues(alpha: 0.14 + 0.08 * lift)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
    final cast = Rect.fromCenter(
      center: base.translate(span * 0.11, -0.7),
      width: span * 1.17,
      height: 8,
    );
    final contact = Rect.fromCenter(
      center: base.translate(-span * 0.14, 0.4),
      width: span * 0.83,
      height: 3.2,
    );
    _drawShadow(canvas, cast, 0.12);
    _drawShadow(canvas, contact, 0.18 * (1 - lift));
  }

  void _drawShadow(Canvas canvas, Rect bounds, double alpha) {
    canvas.drawOval(
      bounds,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)],
          stops: const [0.23, 1],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(covariant _ShelfCaseContactShadow oldDelegate) =>
      oldDelegate.base != base ||
      oldDelegate.span != span ||
      oldDelegate.color != color ||
      oldDelegate.lift != lift ||
      oldDelegate.coverOutline != coverOutline;
}
