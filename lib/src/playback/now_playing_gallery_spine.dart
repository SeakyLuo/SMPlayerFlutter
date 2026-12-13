part of 'now_playing_gallery_stage.dart';

class GalleryAlbum {
  const GalleryAlbum({
    required this.key,
    required this.artworkPath,
    required this.title,
    required this.trackTitle,
    required this.artist,
    this.onPlay,
    this.onOpenArtist,
    this.favorite = false,
    this.onToggleFavorite,
    this.playing,
    this.selection,
    this.isLoading = false,
  });

  const GalleryAlbum.loading(Object key)
    : this(
        key: key,
        artworkPath: '',
        title: '',
        trackTitle: '',
        artist: '',
        isLoading: true,
      );

  final bool isLoading;

  final Object key;
  final String artworkPath;
  final String title;
  final String trackTitle;
  final String artist;
  final VoidCallback? onPlay;
  final VoidCallback? onOpenArtist;
  final bool favorite;
  final VoidCallback? onToggleFavorite;
  final bool? playing;
  final ({bool? checked, VoidCallback onToggle})? selection;
}

const _spineControlWidth = 0.8;
const _spineThumbnailTop = 0.18;
const _spineFooterHeight = _spineControlWidth + 0.18;

_GalleryCaseFace? _hitGalleryFace(
  Offset position,
  List<_GalleryCaseFace> faces,
  Offset Function(int) coverOffset,
) {
  for (final face in faces.reversed) {
    final offset = coverOffset(face.albumIndex);
    if (face.outline.contains(position - offset)) return face;
  }
  return null;
}

Iterable<Widget> _galleryCaseActions(
  BuildContext context,
  _GalleryCaseFace face,
  GalleryAlbum album,
  ValueListenable<Object?> hoveredSideCase,
  ValueListenable<bool> hoveredCover,
  _GalleryCaseFace? Function(Offset) hitFace,
  Animation<double> phase,
  double amplitude,
  SmPlayerI18n i18n,
  Future<void> Function(GalleryAlbum, Offset) onMenu, {
  required bool foreground,
}) sync* {
  if (!face.surface.isSpine) {
    if (face.surface == _CaseSurface.front && !mobileControls(context)) {
      final center = MatrixUtils.transformPoint(
        face.transform,
        Offset(face.size.width - 23, 23),
      );
      yield Positioned.fromRect(
        rect: Rect.fromCenter(center: center, width: 32, height: 32),
        child: _floatingCoverLayer(
          phase,
          amplitude,
          ValueListenableBuilder(
            valueListenable: hoveredCover,
            builder:
                (context, hovered, _) =>
                    hovered
                        ? _GalleryMoreButton(album, 32, i18n, onMenu)
                        : const SizedBox.shrink(),
          ),
        ),
      );
    }
    return;
  }
  yield Positioned.fill(
    child: _SpineLabelHitRegion(
      // A nearer cover can obscure part of the projected spine.
      isVisibleAt: (position) {
        final hit = hitFace(position);
        return hit?.albumIndex == face.albumIndex &&
            hit?.surface == face.surface;
      },
      child: _floatingCoverLayer(
        phase,
        amplitude,
        Transform(
          transform: face.transform,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(
              size: face.size,
              child: Padding(
                padding: EdgeInsets.only(
                  top:
                      face.size.width *
                      (_spineThumbnailTop + _spineControlWidth + 0.38),
                  bottom: face.size.width * _spineFooterHeight,
                ),
                child: _CaseSpineLabel(
                  album: album,
                  coverSize: face.size.height,
                  interactive: true,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  final width = face.size.width;
  final height = face.size.height;
  final playing = album.playing;
  final pause = playing == true;
  for (final top in [true, if (!mobileControls(context)) false]) {
    final y =
        top
            ? width * (_spineThumbnailTop + _spineControlWidth / 2)
            : height - width * (_spineFooterHeight / 2);
    final center = MatrixUtils.transformPoint(
      face.transform,
      Offset(width / 2, y),
    );
    final left = MatrixUtils.transformPoint(face.transform, Offset(0, y));
    final right = MatrixUtils.transformPoint(face.transform, Offset(width, y));
    final diameter = math.min(
      28.0,
      (right - left).distance * _spineControlWidth,
    );
    yield Positioned.fromRect(
      rect: Rect.fromCenter(center: center, width: diameter, height: diameter),
      child: _floatingCoverLayer(
        phase,
        amplitude,
        ValueListenableBuilder(
          valueListenable: hoveredSideCase,
          builder: (context, hovered, _) {
            if (hovered != album.key) {
              return top && !foreground && playing != null
                  ? IgnorePointer(
                    child: SmPlayerPlayingWaveGlass(
                      playing: playing,
                      dimension: diameter,
                      keyPrefix: 'NowPlayingGallery.SpinePlayingWave',
                    ),
                  )
                  : const SizedBox.shrink();
            }
            if (!top) return _GalleryMoreButton(album, diameter, i18n, onMenu);
            return ArtworkFloatingActionButton(
              tooltip: i18n.t(pause ? 'player.pause' : 'context.play'),
              size: diameter,
              icon:
                  pause
                      ? SmPlayerPauseIcon(
                        size: diameter * 0.55,
                        color: Colors.white,
                      )
                      : SmPlayerPlayIcon(
                        size: diameter * 0.55,
                        color: Colors.white,
                      ),
              onPressed: album.onPlay,
            );
          },
        ),
      ),
    );
  }
}

class _GalleryMoreButton extends StatelessWidget {
  const _GalleryMoreButton(this.album, this.size, this.i18n, this.onMenu);

  final GalleryAlbum album;
  final double size;
  final SmPlayerI18n i18n;
  final Future<void> Function(GalleryAlbum, Offset) onMenu;

  @override
  Widget build(BuildContext context) => ArtworkFloatingActionButton(
    tooltip: i18n.t('player.more'),
    size: size,
    icon: const Icon(FluentIcons.more_horizontal_20_regular),
    onPressed: () {
      final box = context.findRenderObject()! as RenderBox;
      return onMenu(album, box.localToGlobal(box.size.bottomLeft(Offset.zero)));
    },
  );
}

class _SpineLabelHitRegion extends SingleChildRenderObjectWidget {
  const _SpineLabelHitRegion({required this.isVisibleAt, required super.child});

  final bool Function(Offset) isVisibleAt;

  @override
  _RenderSpineLabelHitRegion createRenderObject(BuildContext context) =>
      _RenderSpineLabelHitRegion(isVisibleAt);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSpineLabelHitRegion renderObject,
  ) {
    renderObject.isVisibleAt = isVisibleAt;
  }
}

class _RenderSpineLabelHitRegion extends RenderProxyBox {
  _RenderSpineLabelHitRegion(this.isVisibleAt);

  bool Function(Offset) isVisibleAt;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      size.contains(position) &&
      isVisibleAt(position) &&
      super.hitTest(result, position: position);
}

class _CaseSpineLabel extends StatelessWidget {
  const _CaseSpineLabel({
    required this.album,
    required this.coverSize,
    this.interactive = false,
  });

  final GalleryAlbum album;
  final double coverSize;
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    final fontSize = (coverSize * 0.040).clamp(7.0, 15.0);
    final titleStyle = TextStyle(
      color: Colors.white,
      fontSize: fontSize,
      fontWeight: FontWeight.w600,
      shadows: const [Shadow(color: Colors.black87, blurRadius: 3)],
    );
    final artistStyle = titleStyle.copyWith(fontWeight: FontWeight.w400);
    final artistHoverColor =
        Theme.of(context).brightness == Brightness.dark
            ? CommandBarColors.accentStrongNight
            : CommandBarColors.accentStrong;
    return RotatedBox(
      quarterTurns: 1,
      child: Padding(
        padding: EdgeInsets.only(right: interactive ? 0 : coverSize * 0.055),
        child: Align(
          alignment: Alignment.centerLeft,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final titlePainter = TextPainter(
                text: TextSpan(text: album.trackTitle, style: titleStyle),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              )..layout();
              final availableWidth = constraints.maxWidth;
              final artistWidth = math.max(
                availableWidth * 0.43,
                availableWidth - titlePainter.width - fontSize * 1.25,
              );
              titlePainter.dispose();
              final title = Text(
                album.trackTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: titleStyle,
              );
              final artist = Text(
                album.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: artistStyle,
              );
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child:
                        interactive
                            ? Tooltip(message: album.trackTitle, child: title)
                            : title,
                  ),
                  Text(' · ', style: artistStyle),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: artistWidth),
                    child:
                        interactive
                            ? Tooltip(
                              message: album.artist,
                              child: TextButton(
                                onPressed: album.onOpenArtist,
                                style: TextButton.styleFrom(
                                  enabledMouseCursor: SystemMouseCursors.click,
                                  alignment: Alignment.centerLeft,
                                  padding: EdgeInsets.zero,
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  overlayColor: Colors.transparent,
                                  textStyle: artistStyle,
                                ).copyWith(
                                  foregroundColor:
                                      WidgetStateProperty.resolveWith(
                                        (states) =>
                                            states.contains(WidgetState.hovered)
                                                ? artistHoverColor
                                                : artistStyle.color,
                                      ),
                                ),
                                child: Text(
                                  album.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            : artist,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
