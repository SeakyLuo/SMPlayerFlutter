part of 'now_playing_gallery_stage.dart';

enum _CaseSurface {
  front(null),
  left(Alignment.centerLeft),
  right(Alignment.centerRight),
  top(Alignment.topCenter),
  bottom(Alignment.bottomCenter),
  back(null);

  const _CaseSurface(this.textureAlignment);

  final Alignment? textureAlignment;

  bool get isSpine => this == left || this == right;
}

Offset _galleryPointerTilt(Offset delta) =>
    Offset(delta.dx.clamp(-1.0, 1.0) * 0.48, -delta.dy.clamp(-1.0, 1.0) * 0.36);

List<_GalleryCaseFace> _projectRecordCase(
  int index,
  double distance,
  double size,
  Matrix4 projection,
  double cameraDistance,
  double openAmount,
  bool reduceMotion, {
  Offset tilt = Offset.zero,
  double turnYaw = 0,
}) {
  final distanceFromFocus = distance.abs();
  final opening =
      openAmount *
      Curves.easeInOut.transform(
        (1 - distanceFromFocus / 0.86).clamp(0.0, 1.0),
      );
  // The central space remains wide enough for a case to turn between rows of spines.
  final shelfX = size * 0.29 * distance;
  final openX = size * (0.19 * distance + 0.48 * distance.clamp(-1.0, 1.0));
  final x = shelfX + (openX - shelfX) * openAmount;
  final z = -size * (1 - opening) * (reduceMotion ? 0.08 : 0.22);
  final cameraYaw = math.atan2(-x, cameraDistance - z);
  final frontReveal = 0.12 + 0.065 * distanceFromFocus.clamp(0.0, 5.0);
  final spineYaw =
      cameraYaw - (distance < 0 ? -1 : 1) * (math.pi / 2 - frontReveal);
  final model =
      Matrix4.translationValues(x, 0, z)
        ..rotateY(spineYaw * (1 - opening) + tilt.dx + turnYaw)
        ..rotateX(tilt.dy);
  return _projectCaseFaces(
    index: index,
    size: size,
    thickness: size * 0.07,
    model: model,
    projection: projection,
    dim: 0.045 * distanceFromFocus.clamp(0.0, 3.0),
  );
}

List<_GalleryCaseFace> _projectCaseFaces({
  required int index,
  required double size,
  required double thickness,
  required Matrix4 model,
  required Matrix4 projection,
  double dim = 0,
}) {
  final half = size / 2;
  final halfThickness = thickness / 2;
  final faces = <_GalleryCaseFace>[];

  void add(
    _CaseSurface surface,
    double width,
    double height, {
    double x = 0,
    double y = 0,
    double z = 0,
    double yaw = 0,
    double pitch = 0,
  }) {
    final pose =
        Matrix4.copy(model)
          ..translateByDouble(x, y, z, 1)
          ..rotateY(yaw)
          ..rotateX(pitch);
    final projected =
        Matrix4.copy(projection)
          ..multiply(pose)
          ..translateByDouble(-width / 2, -height / 2, 0, 1);
    final a = MatrixUtils.transformPoint(projected, Offset.zero);
    final b = MatrixUtils.transformPoint(projected, Offset(width, 0));
    final c = MatrixUtils.transformPoint(projected, Offset(width, height));
    final d = MatrixUtils.transformPoint(projected, Offset(0, height));
    final top = b - a;
    final right = c - b;
    // All six surfaces wind the same way when viewed from outside the box.
    if (top.dx * right.dy - top.dy * right.dx <= 0) return;
    faces.add(
      _GalleryCaseFace(
        albumIndex: index,
        surface: surface,
        transform: projected,
        outline: Path()..addPolygon([a, b, c, d], true),
        size: Size(width, height),
        depth: pose.entry(2, 3),
        shade: dim,
      ),
    );
  }

  add(_CaseSurface.front, size, size, z: halfThickness);
  add(_CaseSurface.left, thickness, size, x: -half, yaw: -math.pi / 2);
  add(_CaseSurface.right, thickness, size, x: half, yaw: math.pi / 2);
  add(_CaseSurface.top, size, thickness, y: -half, pitch: math.pi / 2);
  add(_CaseSurface.bottom, size, thickness, y: half, pitch: -math.pi / 2);
  add(_CaseSurface.back, size, size, z: -halfThickness, yaw: math.pi);
  return faces;
}

class _GalleryCaseFace {
  const _GalleryCaseFace({
    required this.albumIndex,
    required this.surface,
    required this.transform,
    required this.outline,
    required this.size,
    required this.depth,
    required this.shade,
  });

  final int albumIndex;
  final _CaseSurface surface;
  final Matrix4 transform;
  final Path outline;
  final Size size;
  final double depth;
  final double shade;

  Widget buildTexture(
    GalleryAlbum album,
    double coverSize,
    ColorScheme scheme, {
    bool shelfLighting = false,
    bool nativeFavorite = false,
  }) {
    final alignment = surface.textureAlignment;
    final artwork = SongArtwork(
      artworkPath: album.artworkPath,
      decodeWidth: coverSize,
    );
    final Widget texture;
    if (surface == _CaseSurface.front) {
      texture =
          !album.favorite || (nativeFavorite && NativeGlassSurface.isSupported)
              ? artwork
              : Stack(
                fit: StackFit.expand,
                children: [
                  artwork,
                  Positioned(
                    top: 10,
                    left: 10,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xF0FFFFFF), Color(0xADCED9E7)],
                        ),
                        border: Border.fromBorderSide(
                          BorderSide(color: Color(0xBFFFFFFF)),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x260F2238),
                            blurRadius: 5,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(5),
                        child: SmPlayerFavoriteIcon(
                          favorite: true,
                          size: 16,
                          animate: false,
                        ),
                      ),
                    ),
                  ),
                ],
              );
    } else if (alignment != null) {
      texture = ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            OverflowBox(
              alignment: alignment,
              minWidth: coverSize,
              maxWidth: coverSize,
              minHeight: coverSize,
              maxHeight: coverSize,
              child: artwork,
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color:
                    surface.isSpine
                        ? Colors.black.withValues(
                          alpha: shelfLighting ? 0.46 : 0.42,
                        )
                        : scheme.surface.withValues(alpha: 0.30),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.20),
                  width: 1,
                ),
              ),
            ),
            if (surface.isSpine)
              Padding(
                padding: EdgeInsets.only(top: size.width * 0.48),
                child: Column(
                  children: [
                    SizedBox.square(
                      dimension: size.width * 0.80,
                      child: artwork,
                    ),
                    SizedBox(height: size.width * 0.38),
                    Expanded(
                      child: _CaseSpineLabel(
                        album: album,
                        coverSize: coverSize,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    } else {
      texture = ColoredBox(color: scheme.surfaceContainerHighest);
    }

    if (shelfLighting) return texture;
    final edgeShade = switch (surface) {
      _CaseSurface.front || _CaseSurface.top => 0.0,
      _CaseSurface.left || _CaseSurface.right => 0.06,
      _ => 0.31,
    };
    return ColorFiltered(
      colorFilter: ColorFilter.mode(
        Colors.black.withValues(alpha: shade + edgeShade),
        BlendMode.srcATop,
      ),
      child: texture,
    );
  }

  Widget build(
    Object albumKey,
    Animation<double> floatPhase,
    double floatAmplitude,
    Widget texture,
  ) {
    return Positioned(
      key: ValueKey((albumKey, surface)),
      left: 0,
      top: 0,
      width: size.width,
      height: size.height,
      child: AnimatedBuilder(
        animation: floatAmplitude == 0 ? kAlwaysDismissedAnimation : floatPhase,
        child: Transform(
          transform: transform,
          transformHitTests: false,
          child: texture,
        ),
        builder:
            (context, child) => Transform.translate(
              offset: _galleryFloatOffset(floatPhase.value, floatAmplitude),
              child: child,
            ),
      ),
    );
  }
}

Offset _galleryFloatOffset(double phase, double amplitude) =>
    Offset(0, -math.sin(phase * 2 * math.pi) * amplitude);

Iterable<Widget> _nativeGalleryFavorites(
  GalleryAlbum album,
  List<_GalleryCaseFace> faces,
  Animation<double> phase,
  double amplitude,
) sync* {
  if (!album.favorite || !NativeGlassSurface.isSupported) return;
  for (final face in faces) {
    if (face.surface != _CaseSurface.front) continue;
    final center = MatrixUtils.transformPoint(
      face.transform,
      const Offset(23, 23),
    );
    yield Positioned.fromRect(
      rect: Rect.fromCenter(center: center, width: 26, height: 26),
      child: _floatingCoverLayer(
        phase,
        amplitude,
        const IgnorePointer(
          child: ClipOval(
            child: NativeGlassSurface(
              borderRadius: 13,
              brightness: Brightness.light,
              child: Center(
                child: SmPlayerFavoriteIcon(
                  favorite: true,
                  size: 16,
                  animate: false,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _floatingCoverLayer(
  Animation<double> phase,
  double amplitude,
  Widget child,
) {
  if (amplitude == 0) return child;
  return AnimatedBuilder(
    animation: phase,
    child: child,
    builder:
        (context, child) => Transform.translate(
          offset: _galleryFloatOffset(phase.value, amplitude),
          child: child,
        ),
  );
}

class _GalleryStageClipper extends CustomClipper<Rect> {
  const _GalleryStageClipper(this.verticalOverflow);

  final double verticalOverflow;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    0,
    -verticalOverflow,
    size.width,
    size.height + verticalOverflow,
  );

  @override
  bool shouldReclip(_GalleryStageClipper oldClipper) =>
      oldClipper.verticalOverflow != verticalOverflow;
}

class _GalleryCaseShadow extends CustomPainter {
  const _GalleryCaseShadow({
    required this.silhouette,
    required this.color,
    required this.coverSize,
  });

  final Path silhouette;
  final Color color;
  final double coverSize;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      silhouette.shift(Offset(0, coverSize * 0.04)),
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, coverSize * 0.045),
    );
  }

  @override
  bool shouldRepaint(covariant _GalleryCaseShadow oldDelegate) =>
      oldDelegate.silhouette != silhouette ||
      oldDelegate.color != color ||
      oldDelegate.coverSize != coverSize;
}

class _CaseSpineLabel extends StatelessWidget {
  const _CaseSpineLabel({required this.album, required this.coverSize});

  final GalleryAlbum album;
  final double coverSize;

  @override
  Widget build(BuildContext context) {
    final fontSize = (coverSize * 0.040).clamp(7.0, 15.0);
    return RotatedBox(
      quarterTurns: 1,
      child: Padding(
        padding: EdgeInsets.only(right: coverSize * 0.055),
        child: Align(
          alignment: Alignment.centerLeft,
          child: DefaultTextStyle(
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              shadows: const [Shadow(color: Colors.black87, blurRadius: 3)],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(album.trackTitle)),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: fontSize * 0.35),
                  child: const Text('·'),
                ),
                Flexible(
                  child: Text(
                    album.artist,
                    style: const TextStyle(fontWeight: FontWeight.w400),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
