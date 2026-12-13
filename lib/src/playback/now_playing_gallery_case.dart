part of 'now_playing_gallery_stage.dart';

const _gallerySelectionBlue = Color(0xFF2499FF);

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

double _gallerySlotX(double distance, double size, double openAmount) {
  // The central space remains wide enough for a case to turn between rows of spines.
  final shelfX = size * 0.29 * distance;
  final openX = size * (0.19 * distance + 0.48 * distance.clamp(-1.0, 1.0));
  return shelfX + (openX - shelfX) * openAmount;
}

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
  double cameraAdvance = 0,
}) {
  final pose = _galleryPose(
    distance,
    size,
    cameraDistance,
    openAmount,
    reduceMotion,
    cameraAdvance,
  );
  final model =
      Matrix4.translationValues(pose.x, 0, pose.z)
        ..rotateY(pose.yaw + tilt.dx + turnYaw)
        ..rotateX(tilt.dy);
  return _projectCaseFaces(
    index: index,
    size: size,
    thickness: size * 0.07,
    model: model,
    projection: projection,
    dim: 0.045 * distance.abs().clamp(0.0, 3.0),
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
  final visible = <_CaseSurface>{};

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
    visible.add(surface);
    faces.add(
      _GalleryCaseFace(
        albumIndex: index,
        surface: surface,
        visible: visible,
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
    required this.visible,
    required this.transform,
    required this.outline,
    required this.size,
    required this.depth,
    required this.shade,
  });

  final int albumIndex;
  final _CaseSurface surface;
  final Set<_CaseSurface> visible;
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
    bool foreground = false,
    bool hasSpineActions = false,
    Widget? spineTint,
  }) {
    final alignment = surface.textureAlignment;
    final playing = foreground ? null : album.playing;
    final currentSpine = surface.isSpine && playing != null;
    final artwork = SongArtwork(
      artworkPath: album.artworkPath,
      decodeWidth: coverSize,
    );
    final Widget texture;
    if (surface == _CaseSurface.front) {
      Widget frontArtwork = artwork;
      if (playing != null) {
        // The edge closest to the viewer meets the visible spine.
        final spineOnLeft = transform.entry(2, 0) < 0;
        frontArtwork = DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: spineOnLeft ? Alignment.centerLeft : Alignment.centerRight,
              end: spineOnLeft ? Alignment.centerRight : Alignment.centerLeft,
              colors: const [
                Color(0x725785e8),
                Color(0x343e75df),
                Color(0x003e75df),
              ],
              stops: const [0, 0.09, 0.32],
            ),
          ),
          child: artwork,
        );
      }
      texture =
          !album.favorite || foreground
              ? frontArtwork
              : Stack(
                fit: StackFit.expand,
                children: [
                  frontArtwork,
                  Positioned(
                    top: 10,
                    left: 10,
                    child: _galleryFavoriteBadge(
                      const SizedBox.square(
                        dimension: 26,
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
              child:
                  currentSpine
                      ? ColorFiltered(
                        colorFilter: _playingSpineTint,
                        child: artwork,
                      )
                      : artwork,
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color:
                    currentSpine
                        ? null
                        : surface.isSpine
                        ? Colors.black.withValues(
                          alpha: shelfLighting ? 0.46 : 0.42,
                        )
                        : scheme.surface.withValues(alpha: 0.30),
                gradient:
                    currentSpine
                        ? LinearGradient(
                          begin:
                              surface == _CaseSurface.left
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                          end:
                              surface == _CaseSurface.left
                                  ? Alignment.centerLeft
                                  : Alignment.centerRight,
                          colors: const [
                            Color(0x9264a6ff),
                            Color(0x452466ed),
                            Color(0x0a134ccd),
                            Color(0x63102670),
                          ],
                          stops: const [0, 0.10, 0.58, 1],
                        )
                        : null,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.20),
                  width: 1,
                ),
              ),
            ),
            if (spineTint != null) spineTint,
            if (surface.isSpine)
              Padding(
                padding: EdgeInsets.only(top: size.width * _spineThumbnailTop),
                child: Column(
                  children: [
                    SizedBox.square(
                      dimension: size.width * _spineControlWidth,
                      child:
                          playing == null || hasSpineActions
                              ? ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: artwork,
                              )
                              : FittedBox(
                                fit: BoxFit.scaleDown,
                                child: SizedBox.square(
                                  dimension: 22,
                                  child: SmPlayerPlayingWaveBars(
                                    playing: playing,
                                  ),
                                ),
                              ),
                    ),
                    SizedBox(height: size.width * 0.38),
                    Expanded(
                      child:
                          hasSpineActions
                              ? const SizedBox.shrink()
                              : _CaseSpineLabel(
                                album: album,
                                coverSize: coverSize,
                              ),
                    ),
                    if (hasSpineActions)
                      SizedBox(height: size.width * _spineFooterHeight),
                  ],
                ),
              ),
          ],
        ),
      );
    } else {
      texture = ColoredBox(color: scheme.surfaceContainerHighest);
    }

    return texture;
  }

  Widget shadeTexture(Widget texture) {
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

Iterable<Widget> _buildGalleryCaseLayers({
  required _GalleryCaseFace face,
  required GalleryAlbum album,
  required double coverSize,
  required ColorScheme scheme,
  required Animation<double> phase,
  required double amplitude,
  required bool foreground,
  required bool reflect,
  required Animation<double>? dragOffset,
  required double dismissDistance,
  Iterable<Widget> Function(GalleryAlbum)? caseActions,
}) sync* {
  if (album.isLoading) {
    yield face.build(
      album.key,
      phase,
      amplitude,
      face.clipOuterCorners(
        IgnorePointer(child: ColoredBox(color: scheme.surfaceContainerHighest)),
      ),
    );
    return;
  }
  final hasSpineActions =
      face.surface.isSpine &&
      caseActions != null &&
      album.selection == null &&
      dragOffset == null;
  final texture = _GalleryTexture(
    face: face,
    reflect: reflect,
    album: album,
    coverSize: coverSize,
    scheme: scheme,
    foreground: foreground,
    hasSpineActions: hasSpineActions,
    dragOffset: dragOffset,
    dismissDistance: dismissDistance,
  );
  yield face.build(album.key, phase, amplitude, IgnorePointer(child: texture));
  if (caseActions != null &&
      dragOffset == null &&
      album.selection == null &&
      (face.surface.isSpine || foreground)) {
    yield* caseActions(album);
  }

  yield* _caseSelectionLayers(
    face: face,
    album: album,
    foreground: foreground,
    phase: phase,
    amplitude: amplitude,
  );
  if (dragOffset != null &&
      (foreground
          ? face.surface == _CaseSurface.front
          : face.surface.isSpine)) {
    final bounds = face.outline.getBounds().inflate(2);
    yield Positioned.fromRect(
      rect: bounds,
      child: _floatingCoverLayer(
        phase,
        amplitude,
        IgnorePointer(
          child: _GalleryRemovalFeedback(
            outline: face.outline.shift(-bounds.topLeft),
            center:
                MatrixUtils.transformPoint(
                  face.transform,
                  face.size.center(Offset.zero),
                ) -
                bounds.topLeft,
            fillFace: foreground,
            iconSize: foreground ? 44 : face.size.width * 0.8,
            offset: dragOffset,
            threshold: dismissDistance,
          ),
        ),
      ),
    );
  }
}

Iterable<Widget> _caseSelectionLayers({
  required _GalleryCaseFace face,
  required GalleryAlbum album,
  required bool foreground,
  Animation<double> phase = const AlwaysStoppedAnimation<double>(0),
  double amplitude = 0,
}) sync* {
  final selection = album.selection;
  if (selection == null) return;
  if (selection.checked != false &&
      (face.surface == _CaseSurface.front || face.surface.isSpine)) {
    final bounds = face.outline.getBounds().inflate(3);
    yield Positioned.fromRect(
      rect: bounds,
      child: _floatingCoverLayer(
        phase,
        amplitude,
        IgnorePointer(
          child: CustomPaint(
            painter: _GallerySelectionOutline(
              face.outline.shift(-bounds.topLeft),
            ),
          ),
        ),
      ),
    );
  }

  final showsCheckbox =
      foreground ? face.surface == _CaseSurface.front : face.surface.isSpine;
  if (!showsCheckbox) return;
  final center = MatrixUtils.transformPoint(
    face.transform,
    foreground
        ? Offset(face.size.width - 19, 19)
        : Offset(face.size.width / 2, 15),
  );
  yield Positioned.fromRect(
    key: ValueKey(('gallery-selection', album.key)),
    rect: Rect.fromCenter(center: center, width: 30, height: 30),
    child: _floatingCoverLayer(
      phase,
      amplitude,
      Semantics(
        label: album.trackTitle,
        child: Checkbox(
          shape: const CircleBorder(),
          side: const BorderSide(color: Colors.white, width: 1.4),
          fillColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected)
                    ? _gallerySelectionBlue
                    : Colors.black54,
          ),
          checkColor: Colors.white,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          tristate: true,
          value: selection.checked,
          onChanged: (_) => selection.onToggle(),
        ),
      ),
    ),
  );
}

class _GallerySelectionOutline extends CustomPainter {
  const _GallerySelectionOutline(this.outline);

  final Path outline;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFF102D48)
          ..strokeWidth = 5;
    canvas.drawPath(outline, stroke);
    stroke
      ..color = _gallerySelectionBlue
      ..strokeWidth = 3;
    canvas.drawPath(outline, stroke);
  }

  @override
  bool shouldRepaint(covariant _GallerySelectionOutline oldDelegate) =>
      oldDelegate.outline != outline;
}

Iterable<Widget> _galleryFavorites(
  BuildContext context,
  GalleryAlbum album,
  List<_GalleryCaseFace> faces,
  Animation<double> phase,
  double amplitude,
  ValueListenable<bool> hovered,
  SmPlayerI18n i18n,
) sync* {
  final onToggle = album.onToggleFavorite;
  if (!album.favorite && onToggle == null) return;

  for (final face in faces) {
    if (face.surface != _CaseSurface.front) continue;
    final center = MatrixUtils.transformPoint(
      face.transform,
      const Offset(23, 23),
    );
    yield Positioned.fromRect(
      rect: Rect.fromCenter(
        center: center,
        width: mobileControls(context) ? 44 : 32,
        height: mobileControls(context) ? 44 : 32,
      ),
      child: _floatingCoverLayer(
        phase,
        amplitude,
        ValueListenableBuilder(
          valueListenable: hovered,
          builder: (context, isHovered, _) {
            final mobile = mobileControls(context);
            final interactive = (mobile || isHovered) && onToggle != null;
            if (!interactive && !album.favorite) {
              return const SizedBox.shrink();
            }

            return Center(
              child: IgnorePointer(
                ignoring: !interactive,
                child: ArtworkFloatingActionButton(
                  tooltip: i18n.t(
                    album.favorite
                        ? 'context.removeFavorite'
                        : 'context.addFavorite',
                  ),
                  showTooltip: interactive,
                  size:
                      mobile
                          ? 44
                          : interactive
                          ? 32
                          : 26,
                  hoverScale: 1,
                  icon: SmPlayerFavoriteIcon(
                    favorite: album.favorite,
                    color: Colors.white,
                    size: 16,
                  ),
                  onPressed: interactive ? onToggle : null,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

Widget _galleryFavoriteBadge(Widget child) {
  return DecoratedBox(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xF0FFFFFF), Color(0xADCED9E7)],
      ),
      border: Border.fromBorderSide(BorderSide(color: Color(0xBFFFFFFF))),
      boxShadow: [
        BoxShadow(
          color: Color(0x260F2238),
          blurRadius: 5,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: child,
  );
}

extension _GalleryCoverFloat on _NowPlayingGalleryStageState {
  void _onCoverHoverChanged() {
    _floatResumeTimer?.cancel();
    _floatResumeTimer = null;
    if (!_coverHovered.value) {
      _floatResumeTimer = Timer(const Duration(milliseconds: 800), () {
        _floatResumeTimer = null;
        _syncCoverFloat();
      });
    }
    _syncCoverFloat();
  }

  void _syncCoverFloat() {
    final shouldFloat =
        _floatEnabled && !_coverHovered.value && _floatResumeTimer == null;
    if (shouldFloat == _floatPhase.isAnimating) return;
    if (shouldFloat) {
      _floatPhase.repeat();
    } else {
      _floatPhase.stop();
    }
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
  _GalleryStageClipper(this.verticalOverflow, this.throwOffset)
    : super(reclip: throwOffset);

  final double verticalOverflow;
  final Animation<double> throwOffset;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    0,
    -verticalOverflow + math.min(0.0, throwOffset.value),
    size.width,
    size.height + verticalOverflow,
  );

  @override
  bool shouldReclip(_GalleryStageClipper oldClipper) =>
      oldClipper.verticalOverflow != verticalOverflow ||
      oldClipper.throwOffset != throwOffset;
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

// Map artwork luminance to cobalt shadows and highlights, preserving alpha.
// This keeps even saturated red artwork recognisable as the current track.
const _playingSpineTint = ColorFilter.matrix(<double>[
  0.02,
  0.07,
  0.01,
  0,
  7,
  0.07,
  0.24,
  0.02,
  0,
  34,
  0.08,
  0.27,
  0.03,
  0,
  134,
  0,
  0,
  0,
  1,
  0,
]);

const _galleryPageFraction = 0.30;

class _GalleryScrollPhysics extends PageScrollPhysics {
  const _GalleryScrollPhysics({super.parent});

  @override
  _GalleryScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _GalleryScrollPhysics(parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (velocity.abs() < 450 ||
        position.outOfRange ||
        (velocity < 0 && position.extentBefore == 0) ||
        (velocity > 0 && position.extentAfter == 0)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final extent = position.viewportDimension * _galleryPageFraction;
    final projected = position.pixels + velocity * 0.32;
    final page = ((projected - position.minScrollExtent) / extent).round();
    final target =
        (position.minScrollExtent + page * extent)
            .clamp(position.minScrollExtent, position.maxScrollExtent)
            .toDouble();
    if (target == position.pixels) {
      return super.createBallisticSimulation(position, velocity);
    }
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: toleranceFor(position),
    );
  }

  @override
  SpringDescription get spring =>
      SpringDescription.withDampingRatio(mass: 0.5, stiffness: 75, ratio: 1);
}
