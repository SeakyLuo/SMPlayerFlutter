part of 'now_playing_gallery_stage.dart';

extension _GalleryCaseCorners on _GalleryCaseFace {
  Widget clipOuterCorners(Widget child) {
    // Neighbours in texture coordinates. A shared edge must stay straight
    // even when tilting the case reveals a third surface.
    const front = _CaseSurface.front;
    const back = _CaseSurface.back;
    const left = _CaseSurface.left;
    const right = _CaseSurface.right;
    const top = _CaseSurface.top;
    const bottom = _CaseSurface.bottom;
    final (west, north, east, south) = switch (surface) {
      _CaseSurface.front => (left, top, right, bottom),
      _CaseSurface.back => (right, top, left, bottom),
      _CaseSurface.left => (back, top, front, bottom),
      _CaseSurface.right => (front, top, back, bottom),
      _CaseSurface.top => (left, back, right, front),
      _CaseSurface.bottom => (left, front, right, back),
    };
    Radius corner(_CaseSurface a, _CaseSurface b) =>
        visible.contains(a) || visible.contains(b)
            ? Radius.zero
            : const Radius.circular(2);
    return ClipRRect(
      borderRadius: BorderRadius.only(
        topLeft: corner(west, north),
        topRight: corner(east, north),
        bottomLeft: corner(west, south),
        bottomRight: corner(east, south),
      ),
      child: child,
    );
  }
}

// The keyed face keeps its artwork when the queue index or camera pose changes.
class _GalleryTexture extends StatefulWidget {
  const _GalleryTexture({
    required this.face,
    required this.reflect,
    required this.album,
    required this.coverSize,
    required this.scheme,
    required this.foreground,
    required this.hasSpineActions,
    required this.dragOffset,
    required this.dismissDistance,
  });

  final _GalleryCaseFace face;
  final bool reflect;
  final GalleryAlbum album;
  final double coverSize;
  final ColorScheme scheme;
  final bool foreground;
  final bool hasSpineActions;
  final Animation<double>? dragOffset;
  final double dismissDistance;

  Record get appearance => (
    reflect,
    album.artworkPath,
    album.trackTitle,
    album.artist,
    album.favorite,
    foreground ? null : album.playing,
    !foreground && album.playing != null && face.transform.entry(2, 0) < 0,
    coverSize,
    scheme,
    foreground,
    hasSpineActions,
    dragOffset,
    dismissDistance,
  );

  @override
  State<_GalleryTexture> createState() => _GalleryTextureState();
}

class _GalleryTextureState extends State<_GalleryTexture> {
  late Widget _texture = _buildTexture();

  @override
  void didUpdateWidget(_GalleryTexture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.appearance != oldWidget.appearance) {
      _texture = _buildTexture();
      _reflection = _buildReflection();
    }
  }

  Widget _buildTexture() {
    final offset = widget.dragOffset;
    return RepaintBoundary(
      child: widget.face.buildTexture(
        widget.album,
        widget.coverSize,
        widget.scheme,
        foreground: widget.foreground,
        hasSpineActions: widget.hasSpineActions,
        spineTint:
            widget.face.surface.isSpine && offset != null
                ? _removalSpineTint(offset, widget.dismissDistance)
                : null,
      ),
    );
  }

  late Widget? _reflection = _buildReflection();

  Widget? _buildReflection() {
    final surface = widget.face.surface;
    if (!widget.reflect ||
        !(surface.isSpine || surface == _CaseSurface.front)) {
      return null;
    }
    final size = widget.coverSize;
    final stripHeight = size * 0.20;
    // Keep the mask edge outside the clipped artwork. Perspective can round
    // coincident clip and mask edges to different pixels as the case moves.
    const maskInset = 3.0;
    final strength = surface.isSpine ? 0.10 : 0.18;
    final offset = widget.dragOffset;
    // Crop before masking so the offscreen layer only covers the reflected strip.
    final strip = RepaintBoundary(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback:
            (bounds) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: strength),
                Colors.black.withValues(alpha: strength * 0.32),
                Colors.transparent,
              ],
              stops: const [0, 0.42, 1],
            ).createShader(Rect.fromLTWH(0, 0, bounds.width, stripHeight)),
        child: Padding(
          padding: const EdgeInsets.only(bottom: maskInset),
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment(surface.textureAlignment?.x ?? 0, -1),
              minWidth: size,
              maxWidth: size,
              minHeight: size,
              maxHeight: size,
              child: Transform.flip(
                flipY: true,
                child: SongArtwork(
                  artworkPath: widget.album.artworkPath,
                  decodeWidth: size,
                  loadingPlaceholder: const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Positioned(
      left: 0,
      right: 0,
      top: size,
      height: stripHeight + maskInset,
      child: ExcludeSemantics(
        child:
            offset == null
                ? strip
                : FadeTransition(
                  opacity: offset.drive(_ReflectionOpacity(stripHeight)),
                  child: strip,
                ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentSpine =
        !widget.foreground &&
        widget.face.surface.isSpine &&
        widget.album.playing != null;
    final texture = widget.face.clipOuterCorners(
      currentSpine ? _texture : widget.face.shadeTexture(_texture),
    );
    final reflection = _reflection;
    if (reflection == null) return texture;
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [reflection, texture],
    );
  }
}

class _ReflectionOpacity extends Animatable<double> {
  const _ReflectionOpacity(this.height);

  final double height;

  @override
  double transform(double offset) => (1 + offset / height).clamp(0.0, 1.0);
}

Widget _galleryShadow(
  List<_GalleryCaseFace> faces,
  double size,
  Color color,
  Animation<double> phase,
  double amplitude,
) {
  final silhouette = Path();
  for (final face in faces) {
    silhouette.addPath(face.outline, Offset.zero);
  }
  final bounds = silhouette.getBounds().inflate(size * 0.2);
  return Positioned.fromRect(
    rect: bounds,
    child: _floatingCoverLayer(
      phase,
      amplitude,
      RepaintBoundary(
        child: IgnorePointer(
          child: CustomPaint(
            painter: _GalleryCaseShadow(
              silhouette: silhouette.shift(-bounds.topLeft),
              color: color,
              coverSize: size,
            ),
          ),
        ),
      ),
    ),
  );
}
