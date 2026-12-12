import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';

import '../app/smplayer_glass.dart';
import '../app/smplayer_vector_icons.dart';
import '../i18n/app_i18n.dart';
import '../library/data/library_text.dart';
import '../library/ui/song_artwork.dart';
import 'playing_wave.dart';

part 'now_playing_gallery_case.dart';
part 'album_shelf_case.dart';

class GalleryAlbum {
  const GalleryAlbum({
    required this.key,
    required this.artworkPath,
    required this.title,
    required this.trackTitle,
    required this.artist,
    this.favorite = false,
    this.onToggleFavorite,
    this.playing,
    this.selection,
  });

  final Object key;
  final String artworkPath;
  final String title;
  final String trackTitle;
  final String artist;
  final bool favorite;
  final VoidCallback? onToggleFavorite;
  final bool? playing;
  final ({bool? checked, VoidCallback onToggle})? selection;
}

class NowPlayingGalleryStage extends StatefulWidget {
  const NowPlayingGalleryStage({
    super.key,
    required this.albums,
    required this.playingAlbumKey,
    required this.i18n,
    this.quickJumpOffsets,
    this.onOpenAlbum,
    this.onCoverMenu,
    this.buildCoverActions,
    this.buildSubtitle,
    this.onDismissCover,
    this.locateRevision = 0,
  });

  final List<GalleryAlbum> albums;
  final Object? playingAlbumKey;
  final SmPlayerI18n i18n;
  final Map<String, int>? quickJumpOffsets;
  final ValueChanged<GalleryAlbum>? onOpenAlbum;
  final Future<void> Function(GalleryAlbum album, Offset position)? onCoverMenu;
  final Widget Function(GalleryAlbum album, ValueListenable<bool> hovered)?
  buildCoverActions;
  final Widget Function(GalleryAlbum album)? buildSubtitle;
  final ValueChanged<GalleryAlbum>? onDismissCover;
  final int locateRevision;

  @override
  State<NowPlayingGalleryStage> createState() => _NowPlayingGalleryStageState();
}

class _NowPlayingGalleryStageState extends State<NowPlayingGalleryStage>
    with TickerProviderStateMixin {
  late int _focusedIndex;
  late final PageController _pages;
  late final _opening = AnimationController(
    vsync: this,
    value: _isAlbumShelf ? 0 : 1,
    duration: const Duration(milliseconds: 280),
  );
  late final _layoutMotion = Listenable.merge([_pages, _opening]);
  late final _bankAngle = ValueNotifier(0.0);
  late final _foregroundMotion = Listenable.merge([_hoverTilt, _bankAngle]);
  late final Ticker _bankTicker = createTicker(_tickCoverBank);
  double _lastBankPage = 0;
  Duration _lastBankTick = Duration.zero;
  late final _floatPhase = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  );
  late final _hoverTilt = ValueNotifier(Offset.zero);
  late final _coverHovered = ValueNotifier(false);
  late final _throwOffset = AnimationController.unbounded(vsync: this);
  VoidCallback? _throwAction;
  Object? _throwCoverKey;
  late final Ticker _hoverTicker = createTicker(_tickHover);
  late Offset _hoverTarget = Offset.zero;
  late Duration _lastHoverTick = Duration.zero;

  bool get _isAlbumShelf => widget.quickJumpOffsets != null;
  int get _lastIndex => widget.albums.length - 1;

  @override
  void initState() {
    super.initState();
    final initial = widget.albums.indexWhere(
      (album) => album.key == widget.playingAlbumKey,
    );
    _focusedIndex = math.max(0, initial);
    _pages = PageController(
      initialPage: _focusedIndex,
      viewportFraction: _isAlbumShelf ? 0.42 : _galleryPageFraction,
      keepPage: false,
    );
  }

  @override
  void didUpdateWidget(covariant NowPlayingGalleryStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.locateRevision != widget.locateRevision) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _focusAlbum(
            widget.albums.indexWhere(
              (album) => album.key == widget.playingAlbumKey,
            ),
          );
        }
      });
    }
    final key = oldWidget.albums[_focusedIndex].key;
    final preserved = widget.albums.indexWhere((album) => album.key == key);
    final index =
        preserved < 0 ? math.min(_focusedIndex, _lastIndex) : preserved;
    if (index != _focusedIndex) {
      _focusedIndex = index;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pages.hasClients) _pages.jumpToPage(_focusedIndex);
      });
      return;
    }

    final playingKey = widget.playingAlbumKey;
    if (oldWidget.playingAlbumKey == key && playingKey != key) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            !_pages.hasClients ||
            _pages.position.isScrollingNotifier.value ||
            widget.playingAlbumKey != playingKey ||
            widget.albums[_focusedIndex].key != key) {
          return;
        }
        _focusAlbum(
          widget.albums.indexWhere((album) => album.key == playingKey),
        );
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final floatEnabled =
        !_isAlbumShelf &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (floatEnabled && !_floatPhase.isAnimating) {
      _floatPhase.repeat();
    } else if (!floatEnabled && _floatPhase.isAnimating) {
      _floatPhase.stop();
    }
  }

  @override
  void dispose() {
    _bankTicker.dispose();
    _bankAngle.dispose();
    _hoverTicker.dispose();
    _hoverTilt.dispose();
    _coverHovered.dispose();
    _throwOffset.dispose();
    _floatPhase.dispose();
    _opening.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _tiltCover(Offset target) {
    if (_hoverTarget == target) return;
    _hoverTarget = target;
    if (!_hoverTicker.isActive) {
      _lastHoverTick = Duration.zero;
      _hoverTicker.start();
    }
  }

  void _clearCoverHover() {
    _coverHovered.value = false;
    _tiltCover(Offset.zero);
  }

  void _finishCoverDrag(double endOffset, {required bool dismiss}) {
    final action = _throwAction;
    if (action == null) return;
    _throwAction = null;
    void finish() {
      _throwCoverKey = null;
      _throwOffset.value = 0;
      if (dismiss) action();
    }

    if (MediaQuery.disableAnimationsOf(context)) {
      finish();
      return;
    }
    _throwOffset
        .animateTo(
          dismiss ? endOffset : 0,
          duration: Duration(milliseconds: dismiss ? 175 : 180),
          curve: Curves.easeOutCubic,
        )
        .then((_) => finish());
  }

  void _tickHover(Duration elapsed) {
    final seconds = (elapsed - _lastHoverTick).inMicroseconds / 1000000;
    _lastHoverTick = elapsed;
    final remaining = _hoverTarget - _hoverTilt.value;
    if (remaining.distanceSquared < 0.000001) {
      _hoverTilt.value = _hoverTarget;
      _hoverTicker.stop();
      return;
    }
    _hoverTilt.value += remaining * (1 - math.exp(-seconds / 0.033));
  }

  void _startCoverBank(ScrollUpdateNotification update) {
    if (_bankTicker.isActive) return;
    final pageExtent =
        update.metrics.viewportDimension * _pages.viewportFraction;
    _lastBankPage = _pages.page! - update.scrollDelta! / pageExtent;
    _lastBankTick = Duration.zero;
    _bankTicker.start();
  }

  void _tickCoverBank(Duration elapsed) {
    final seconds = (elapsed - _lastBankTick).inMicroseconds / 1000000;
    if (seconds == 0) return;
    _lastBankTick = elapsed;
    final page = _pages.hasClients ? _pages.page : null;
    if (page == null) {
      _bankAngle.value = 0;
      _bankTicker.stop();
      return;
    }
    final velocity = (page - _lastBankPage) / seconds;
    _lastBankPage = page;
    final position = _pages.position;
    final direction = position.axisDirection == AxisDirection.right ? 1 : -1;
    // The edge facing the previous slot comes forward as the cover moves in.
    final target = direction * 0.42 * velocity / (2.4 + velocity.abs());
    final current = _bankAngle.value;
    final response = target.abs() > current.abs() ? 0.042 : 0.078;
    final next =
        current + (target - current) * (1 - math.exp(-seconds / response));
    if (!position.isScrollingNotifier.value && next.abs() < 0.001) {
      _bankAngle.value = 0;
      _bankTicker.stop();
    } else {
      _bankAngle.value = next;
    }
  }

  void _setAlbumOpen(bool open) {
    if (!_isAlbumShelf) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _opening.value = open ? 1 : 0;
    } else if (open) {
      _opening.forward();
    } else {
      _opening.reverse();
    }
  }

  void _focusAlbum(int index) {
    if (index < 0 || index > _lastIndex || !_pages.hasClients) return;
    if (index != _focusedIndex) _tiltCover(Offset.zero);
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(index);
    } else {
      _pages.animateToPage(
        index,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final album = widget.albums[_focusedIndex];
    final theme = Theme.of(context);
    final gallery = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft):
            () => _focusAlbum(_focusedIndex - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight):
            () => _focusAlbum(_focusedIndex + 1),
      },
      child: Focus(
        autofocus: true,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            children: [
              Expanded(child: _buildCovers(context)),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 540),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        _albumTitle(album, theme),
                        const SizedBox(height: 3),
                        widget.buildSubtitle?.call(album) ??
                            Text(
                              album.artist,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
              ),
              if (widget.quickJumpOffsets case final offsets?)
                _buildQuickJump(offsets),
            ],
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder:
          (context, constraints) => Center(
            child: SizedBox(
              width: constraints.maxWidth,
              height: math.min(
                constraints.maxHeight,
                math.min(600, constraints.maxWidth * 0.64 + 150),
              ),
              child: gallery,
            ),
          ),
    );
  }

  Widget _albumTitle(GalleryAlbum album, ThemeData theme) {
    final title = Text(
      album.title,
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    );
    final onOpen = widget.onOpenAlbum;
    if (onOpen == null) return title;
    return Tooltip(
      message: widget.i18n.t('context.seeAlbum'),
      child: TextButton(onPressed: () => onOpen(album), child: title),
    );
  }

  Widget _buildQuickJump(Map<String, int> offsets) {
    final keys = libraryQuickJumpKeys(index: widget.i18n.libraryIndex);
    final focusedKey =
        offsets.entries.lastWhere((entry) => entry.value <= _focusedIndex).key;
    return LayoutBuilder(
      builder: (context, constraints) {
        final keyWidth = (constraints.maxWidth / keys.length).clamp(24.0, 32.0);
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final key in keys)
                  SizedBox(
                    width: keyWidth,
                    height: 32,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor:
                            key == focusedKey
                                ? Theme.of(context).colorScheme.primaryContainer
                                : null,
                      ),
                      onPressed:
                          offsets.containsKey(key)
                              ? () {
                                _setAlbumOpen(false);
                                _pages.jumpToPage(offsets[key]!);
                              }
                              : null,
                      child: Text(key),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCovers(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final animateCover = !reduceMotion && !_isAlbumShelf;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final size = math.min(
          constraints.maxHeight * 0.80,
          math.min(math.min(width * 0.64, width * 0.16 + 185), 420.0),
        );
        final center = Offset(
          constraints.maxWidth / 2,
          constraints.maxHeight / 2,
        );
        if (size == 0) return const SizedBox.shrink();
        final cameraDistance = size * 3.4;
        final visibleRange = (width / (size * 0.24)).ceil();
        final viewport = Offset.zero & constraints.biggest;
        final projection = Matrix4.translationValues(center.dx, center.dy, 0)
          ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / cameraDistance));
        return AnimatedBuilder(
          animation: _layoutMotion,
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification is ScrollStartNotification) {
                _clearCoverHover();
                if (notification.dragDetails != null) _setAlbumOpen(false);
              } else if (notification is ScrollUpdateNotification &&
                  animateCover) {
                _startCoverBank(notification);
              }
              return false;
            },
            child: ExcludeSemantics(
              child: PageView.builder(
                controller: _pages,
                pageSnapping: reduceMotion || _isAlbumShelf,
                physics:
                    reduceMotion || _isAlbumShelf
                        ? null
                        : const _GalleryScrollPhysics(),
                itemCount: widget.albums.length,
                scrollBehavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    ...ScrollConfiguration.of(context).dragDevices,
                    PointerDeviceKind.mouse,
                  },
                  overscroll: false,
                  scrollbars: false,
                ),
                onPageChanged: (index) => setState(() => _focusedIndex = index),
                itemBuilder: (_, _) => const SizedBox.expand(),
              ),
            ),
          ),
          builder: (context, scroller) {
            final page =
                (_pages.hasClients ? _pages.page : null) ??
                _focusedIndex.toDouble();
            final scheme = Theme.of(context).colorScheme;
            final openAmount = _opening.value;
            double focusWeight(int index) =>
                (1 - (index - page).abs() / 0.42).clamp(0.0, 1.0);
            final foregroundIndex =
                !_isAlbumShelf && focusWeight(_focusedIndex) > 0
                    ? _focusedIndex
                    : null;

            List<_GalleryCaseFace> project(
              int index, {
              Offset tilt = Offset.zero,
              double turnYaw = 0,
            }) => _projectRecordCase(
              index,
              index - page + (1 - openAmount) * 0.5,
              size,
              projection,
              cameraDistance,
              openAmount,
              reduceMotion,
              tilt: tilt,
              turnYaw: turnYaw,
            );

            final faces = [
              for (
                var index = math.max(0, page.floor() - visibleRange);
                index <= math.min(_lastIndex, page.ceil() + visibleRange);
                index++
              )
                if (index != foregroundIndex)
                  ...project(index).where(
                    (face) => face.outline.getBounds().overlaps(viewport),
                  ),
            ]..sort((a, b) {
              final caseOrder = (b.albumIndex - page).abs().compareTo(
                (a.albumIndex - page).abs(),
              );
              return caseOrder == 0 ? a.depth.compareTo(b.depth) : caseOrder;
            });
            final maxFloat = animateCover ? math.min(6.0, size * 0.022) : 0.0;
            double floatAmplitude(int index) => maxFloat * focusWeight(index);

            List<_GalleryCaseFace> projectForeground(int index) {
              final weight = focusWeight(index);
              return project(
                index,
                tilt: animateCover ? _hoverTilt.value * weight : Offset.zero,
                turnYaw:
                    animateCover
                        ? _bankAngle.value * Curves.easeInOut.transform(weight)
                        : 0,
              )..sort((a, b) => a.depth.compareTo(b.depth));
            }

            final foregroundTextures = <_CaseSurface, Widget>{};
            Iterable<Widget> buildFace(_GalleryCaseFace face) =>
                _buildGalleryCaseLayers(
                  face: face,
                  album: widget.albums[face.albumIndex],
                  coverSize: size,
                  scheme: scheme,
                  phase: _floatPhase,
                  amplitude: floatAmplitude(face.albumIndex),
                  foreground: face.albumIndex == foregroundIndex,
                  foregroundTextures: foregroundTextures,
                );

            // Keep the hover area fixed so tilting does not move it out from under the pointer.
            late final hoverFaces = project(_focusedIndex);
            void updateHover(PointerEvent event) {
              final hovering =
                  !_pages.position.isScrollingNotifier.value &&
                  hoverFaces.any(
                    (face) => face.outline.contains(event.localPosition),
                  );
              _coverHovered.value = hovering;
              final delta = (event.localPosition - center) / (size / 2);
              if (animateCover) {
                _tiltCover(hovering ? _galleryPointerTilt(delta) : Offset.zero);
              }
            }

            int? hitCover(Offset position) {
              final hitFaces = [
                ...faces,
                if (foregroundIndex != null)
                  ...projectForeground(foregroundIndex),
              ];
              for (final face in hitFaces.reversed) {
                final localPosition =
                    position -
                    _galleryFloatOffset(
                      _floatPhase.value,
                      floatAmplitude(face.albumIndex),
                    );
                if (face.outline.contains(localPosition)) {
                  return face.albumIndex;
                }
              }
              return null;
            }

            final onCoverMenu = widget.onCoverMenu;
            final onDismissCover = widget.onDismissCover;
            void showCoverMenu(Offset local, Offset global) {
              if (hitCover(local) case final index?) {
                unawaited(onCoverMenu!(widget.albums[index], global));
              }
            }

            final gallery = GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onVerticalDragStart:
                  onDismissCover == null
                      ? null
                      : (details) {
                        if (_throwCoverKey != null ||
                            foregroundIndex == null ||
                            _pages.position.isScrollingNotifier.value ||
                            hitCover(details.localPosition) !=
                                foregroundIndex) {
                          return;
                        }
                        final album = widget.albums[foregroundIndex];
                        _throwCoverKey = album.key;
                        _throwAction = () => onDismissCover(album);
                      },
              onVerticalDragUpdate:
                  onDismissCover == null
                      ? null
                      : (details) {
                        if (_throwAction == null) return;
                        _throwOffset.value += details.delta.dy;
                      },
              onVerticalDragEnd:
                  onDismissCover == null
                      ? null
                      : (details) {
                        final distance = -_throwOffset.value;
                        final velocity = details.primaryVelocity!;
                        final dismiss =
                            distance >= size * 0.28 ||
                            (distance >= 24 && velocity < -750);
                        _finishCoverDrag(
                          -constraints.maxHeight,
                          dismiss: dismiss,
                        );
                      },
              onVerticalDragCancel:
                  onDismissCover == null
                      ? null
                      : () => _finishCoverDrag(0, dismiss: false),
              onTapUp: (details) {
                if (hitCover(details.localPosition) case final index?) {
                  if (widget.albums[index].selection case final selection?) {
                    selection.onToggle();
                    return;
                  }
                  _setAlbumOpen(true);
                  _focusAlbum(index);
                }
              },
              onSecondaryTapUp:
                  onCoverMenu == null
                      ? null
                      : (details) => showCoverMenu(
                        details.localPosition,
                        details.globalPosition,
                      ),
              onLongPressStart:
                  onCoverMenu == null
                      ? null
                      : (details) => showCoverMenu(
                        details.localPosition,
                        details.globalPosition,
                      ),
              child: Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  scroller!,
                  ClipRect(
                    clipper:
                        _isAlbumShelf
                            ? null
                            : _GalleryStageClipper(
                              size * 0.2 + maxFloat,
                              _throwOffset,
                            ),
                    child: Stack(
                      fit: StackFit.expand,
                      clipBehavior: Clip.none,
                      children: [
                        RepaintBoundary(
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: faces.expand(buildFace).toList(),
                          ),
                        ),
                        if (foregroundIndex != null)
                          AnimatedBuilder(
                            animation: _foregroundMotion,
                            child: widget.buildCoverActions?.call(
                              widget.albums[foregroundIndex],
                              _coverHovered,
                            ),
                            builder: (context, child) {
                              final projected = projectForeground(
                                foregroundIndex,
                              );
                              final silhouette = Path();
                              for (final face in projected) {
                                silhouette.addPath(face.outline, Offset.zero);
                              }
                              final shadowBounds = silhouette
                                  .getBounds()
                                  .inflate(size * 0.2);
                              final amplitude = floatAmplitude(foregroundIndex);
                              final weight = focusWeight(foregroundIndex);
                              final cover = Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Positioned.fromRect(
                                    rect: shadowBounds,
                                    child: _floatingCoverLayer(
                                      _floatPhase,
                                      amplitude,
                                      RepaintBoundary(
                                        child: IgnorePointer(
                                          child: CustomPaint(
                                            painter: _GalleryCaseShadow(
                                              silhouette: silhouette.shift(
                                                -shadowBounds.topLeft,
                                              ),
                                              color: scheme.shadow.withValues(
                                                alpha: 0.24 * weight,
                                              ),
                                              coverSize: size,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  ...projected.expand(buildFace),
                                  ..._galleryFavorites(
                                    widget.albums[foregroundIndex],
                                    projected,
                                    _floatPhase,
                                    amplitude,
                                    _coverHovered,
                                    widget.i18n,
                                  ),
                                  if (child != null)
                                    for (final face in projected)
                                      if (face.surface == _CaseSurface.front)
                                        Positioned.fromRect(
                                          rect: face.outline.getBounds(),
                                          child: _floatingCoverLayer(
                                            _floatPhase,
                                            amplitude,
                                            child,
                                          ),
                                        ),
                                ],
                              );
                              if (onDismissCover == null) return cover;
                              return AnimatedBuilder(
                                animation: _throwOffset,
                                child: cover,
                                builder:
                                    (context, child) => Transform.translate(
                                      offset: Offset(
                                        0,
                                        _throwCoverKey ==
                                                widget
                                                    .albums[foregroundIndex]
                                                    .key
                                            ? math.min(0, _throwOffset.value)
                                            : 0,
                                      ),
                                      child: child,
                                    ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
            return !animateCover && widget.buildCoverActions == null
                ? gallery
                : MouseRegion(
                  onEnter: updateHover,
                  onHover: updateHover,
                  onExit: (_) => _clearCoverHover(),
                  child: gallery,
                );
          },
        );
      },
    );
  }
}
