import 'package:smplayer_flutter/src/app/touch_actions.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show BoxHitTestResult, RenderProxyBox;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';
import '../app/loading_state.dart';
import '../app/smplayer_vector_icons.dart';
import '../i18n/app_i18n.dart';
import '../library/data/library_text.dart';
import '../library/ui/artwork_floating_action_button.dart';
import '../library/ui/command_bar_colors.dart';
import '../library/ui/song_artwork.dart';
import 'playing_wave.dart';

part 'now_playing_gallery_case.dart';
part 'now_playing_gallery_texture.dart';
part 'now_playing_gallery_removal_outline.dart';
part 'now_playing_gallery_caption.dart';
part 'now_playing_gallery_spine.dart';
part 'now_playing_gallery_queue_motion.dart';
part 'now_playing_gallery_stage_widget.dart';
part 'album_shelf_case.dart';

class _NowPlayingGalleryStageState extends State<NowPlayingGalleryStage>
    with TickerProviderStateMixin {
  late int _focusedIndex;
  int? _targetIndex;
  int _visibleRange = 0;
  bool _syncingQueuePage = false;
  late final PageController _pages;
  late final _opening = AnimationController(
    vsync: this,
    value: _isAlbumShelf ? 0 : 1,
    duration: const Duration(milliseconds: 280),
  );
  late final _queueMotion = _GalleryQueueMotion(this);
  late final _layoutMotion = Listenable.merge([
    _pages,
    _opening,
    _spineMotion.animation,
  ]);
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
  bool _floatEnabled = false;
  Timer? _floatResumeTimer;
  late final _coverHovered = ValueNotifier(false)
    ..addListener(_onCoverHoverChanged);
  final _hoveredSideCase = ValueNotifier<Object?>(null);
  late final _spineMotion = _GallerySpineMotion(this);
  late final _throwOffset = AnimationController.unbounded(vsync: this);
  bool _draggingCover = false;
  Offset? _hoverDuringReturn;
  Object? _throwCoverKey;
  ({Offset tilt, double bank})? _throwCoverPose;
  late final Ticker _hoverTicker = createTicker(_tickHover);
  late Offset _hoverTarget = Offset.zero;
  late Duration _lastHoverTick = Duration.zero;

  bool get _isAlbumShelf => widget.quickJumpOffsets != null;
  int get _lastIndex => widget.albums.length - 1;

  @override
  void initState() {
    super.initState();
    final initial = widget.albums.indexOf(widget.playingAlbumKey);
    _focusedIndex = math.max(0, initial);
    if (widget.initialDropKey case final key?) _queueMotion.returnInitial(key);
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
          _focusAlbum(widget.albums.indexOf(widget.playingAlbumKey));
        }
      });
    }
    final key = oldWidget.albums.keys[_focusedIndex];
    final preserved = widget.albums.indexOf(key);
    final index =
        preserved < 0 ? math.min(_focusedIndex, _lastIndex) : preserved;
    if (!_isAlbumShelf) {
      _queueMotion.update(
        previous: oldWidget.albums,
        current: widget.albums,
        previousPage: _focusedIndex,
        range: _visibleRange,
        animate:
            _pages.hasClients &&
            !_pages.position.isScrollingNotifier.value &&
            !MediaQuery.disableAnimationsOf(context),
      );
    }
    if (index != _focusedIndex) {
      _focusedIndex = index;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_pages.hasClients) return;
        // Reindexing the same cover must not trigger a page-turn impulse.
        _jumpToAlbum(_focusedIndex);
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
            widget.albums.keys[_focusedIndex] != key) {
          return;
        }
        _focusAlbum(widget.albums.indexOf(playingKey));
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _floatEnabled =
        !_isAlbumShelf &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    _syncCoverFloat();
  }

  @override
  void dispose() {
    _bankTicker.dispose();
    _bankAngle.dispose();
    _hoverTicker.dispose();
    _hoverTilt.dispose();
    _floatResumeTimer?.cancel();
    _coverHovered.dispose();
    _hoveredSideCase.dispose();
    _spineMotion.animation.dispose();
    _throwOffset.dispose();
    _queueMotion.animation.dispose();
    _floatPhase.dispose();
    _opening.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _clearDragPose() => setState(() {
    _throwCoverKey = null;
    _throwCoverPose = null;
  });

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

  void _jumpToAlbum(int index) {
    _targetIndex = null;
    _syncingQueuePage = true;
    try {
      _pages.jumpToPage(index);
    } finally {
      _syncingQueuePage = false;
    }
  }

  void _focusAlbum(int index) {
    if (index < 0 || index > _lastIndex || !_pages.hasClients) return;
    if (index != _focusedIndex) {
      _queueMotion.finish();
      _tiltCover(Offset.zero);
    }
    if (MediaQuery.disableAnimationsOf(context) ||
        (index - _focusedIndex).abs() > _visibleRange) {
      _clearCoverHover();
      _jumpToAlbum(index);
    } else {
      _targetIndex = index;
      _pages.animateToPage(
        index,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onFocusWindow(_focusedIndex);
    });
    final album = widget.albums[_focusedIndex];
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
              _GalleryCaption(
                album: album,
                subtitle:
                    album.isLoading ? null : widget.buildSubtitle?.call(album),
                openLabel: widget.i18n.t('context.seeAlbum'),
                onOpenAlbum: widget.onOpenAlbum,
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
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerSignal: _isAlbumShelf ? null : _handleWheel,
                child: gallery,
              ),
            ),
          ),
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
          constraints.maxHeight / 2 - (_isAlbumShelf ? 0 : size * 0.06),
        );
        if (size == 0) return const SizedBox.shrink();
        final dismissDistance = size * 0.33;
        final cameraDistance = size * 3.4;
        final visibleRange = (width / (size * 0.24)).ceil();
        _visibleRange = visibleRange;
        final viewport = Offset.zero & constraints.biggest;
        final projection = Matrix4.translationValues(center.dx, center.dy, 0)
          ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / cameraDistance));
        final cache = _GallerySideCache();
        final scheme = Theme.of(context).colorScheme;
        return AnimatedBuilder(
          animation: _layoutMotion,
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (_syncingQueuePage) return false;
              if (notification is ScrollStartNotification) {
                _clearCoverHover();
                if (notification.dragDetails != null) {
                  _queueMotion.finish();
                  _setAlbumOpen(false);
                }
              } else if (notification is ScrollUpdateNotification &&
                  animateCover) {
                _startCoverBank(notification);
              } else if (notification is ScrollEndNotification) {
                _targetIndex = null;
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
                onPageChanged: (index) {
                  if (_focusedIndex != index) {
                    setState(() => _focusedIndex = index);
                  }
                },
                itemBuilder: (_, _) => const SizedBox.expand(),
              ),
            ),
          ),
          builder: (context, scroller) {
            final page =
                _queueMotion.animation.isAnimating
                    ? _focusedIndex.toDouble()
                    : (_pages.hasClients ? _pages.page : null) ??
                        _focusedIndex.toDouble();
            final openAmount = _opening.value;
            final openingOffset = (1 - openAmount) * 0.5;
            double focusWeight(int index) =>
                (1 - (index - page).abs() / 0.42).clamp(0.0, 1.0);
            final foregroundIndex =
                !_isAlbumShelf && focusWeight(_focusedIndex) > 0
                    ? _focusedIndex
                    : null;

            // Match the visible spine at both ends, including perspective.
            double spineX(double slot, Object key) {
              final distance = slot + openingOffset;
              final pose = _galleryPose(
                distance,
                size,
                cameraDistance,
                openAmount,
                reduceMotion,
                size * 0.15 * _spineMotion.amount(key),
              );
              final edge = distance.sign * size / 2;
              final x = pose.x + edge * math.cos(pose.yaw);
              final z = pose.z - edge * math.sin(pose.yaw);
              return x / (1 - z / cameraDistance);
            }

            Offset coverOffset(int index) {
              final key = widget.albums.keys[index];
              final target = index - page;
              final slot = _queueMotion.slot(key, target);
              return Offset(
                index == foregroundIndex || slot == target
                    ? 0
                    : spineX(slot, key) - spineX(target, key),
                key == _throwCoverKey
                    ? math.min(0, _throwOffset.value)
                    : _queueMotion.drop(key, size),
              );
            }

            Widget translateCover(int index, Widget child, {Key? key}) =>
                _translateGalleryCover(
                  widget.albums.keys[index] == _throwCoverKey
                      ? _throwOffset
                      : _queueMotion.moves(
                        widget.albums.keys[index],
                        index - page,
                      )
                      ? _queueMotion.animation
                      : null,
                  () => coverOffset(index),
                  child,
                  key: key,
                );

            List<_GalleryCaseFace> project(
              int index, {
              Offset tilt = Offset.zero,
              double turnYaw = 0,
            }) {
              final key = widget.albums.keys[index];
              final dragPose = key == _throwCoverKey ? _throwCoverPose : null;
              return _projectRecordCase(
                index,
                (index == foregroundIndex
                        ? _queueMotion.slot(key, index - page)
                        : index - page) +
                    openingOffset,
                size,
                projection,
                cameraDistance,
                openAmount,
                reduceMotion,
                tilt: dragPose?.tilt ?? tilt,
                turnYaw: dragPose?.bank ?? turnYaw,
                cameraAdvance:
                    animateCover ? size * 0.15 * _spineMotion.amount(key) : 0,
              );
            }

            widget.albums.retainRange(
              page.floor() - visibleRange,
              page.ceil() + visibleRange,
            );
            cache.begin(page, openAmount);
            final faces =
                cache.sides = [
                  for (
                    var index = math.max(0, page.floor() - visibleRange);
                    index <= math.min(_lastIndex, page.ceil() + visibleRange);
                    index++
                  )
                    if (index != foregroundIndex)
                      ...cache
                          .project(
                            index,
                            _spineMotion.amount(widget.albums.keys[index]),
                            project,
                          )
                          .where((face) {
                            final bounds = face.outline.getBounds();
                            if (bounds.overlaps(viewport)) return true;
                            return _queueMotion.animation.isAnimating &&
                                bounds
                                    .shift(coverOffset(index))
                                    .overlaps(viewport);
                          }),
                ]..sort((a, b) {
                  final caseOrder = (b.albumIndex - page).abs().compareTo(
                    (a.albumIndex - page).abs(),
                  );
                  return caseOrder == 0
                      ? a.depth.compareTo(b.depth)
                      : caseOrder;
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

            cache.offset =
                (index) =>
                    coverOffset(index) +
                    _galleryFloatOffset(
                      _floatPhase.value,
                      floatAmplitude(index),
                    );
            final hitFace = cache.hit;
            int? hitCover(Offset position) => hitFace(position)?.albumIndex;
            final onCoverMenu = widget.onCoverMenu;
            Iterable<Widget> buildFace(_GalleryCaseFace face) =>
                _buildGalleryCaseLayers(
                  face: face,
                  album: widget.albums[face.albumIndex],
                  coverSize: size,
                  scheme: scheme,
                  phase: _floatPhase,
                  amplitude: floatAmplitude(face.albumIndex),
                  reflect: !_isAlbumShelf,
                  foreground: face.albumIndex == foregroundIndex,
                  dragOffset:
                      widget.albums.keys[face.albumIndex] == _throwCoverKey
                          ? _throwOffset
                          : null,
                  dismissDistance: dismissDistance,
                  caseActions:
                      onCoverMenu == null
                          ? null
                          : (album) => _galleryCaseActions(
                            context,
                            face,
                            album,
                            _hoveredSideCase,
                            _coverHovered,
                            hitFace,
                            _floatPhase,
                            floatAmplitude(face.albumIndex),
                            widget.i18n,
                            onCoverMenu,
                            foreground: face.albumIndex == foregroundIndex,
                          ),
                );

            // Keep the hover area fixed so tilting does not move it out from under the pointer.
            late final hoverFaces = project(_focusedIndex);
            void updateHover(Offset pointer) {
              final moving =
                  _throwCoverKey != null ||
                  _pages.position.isScrollingNotifier.value;
              final hovering =
                  !moving &&
                  hoverFaces.any((face) => face.outline.contains(pointer));
              _coverHovered.value = hovering;
              if (onCoverMenu != null || animateCover) {
                final face = moving ? null : hitFace(pointer);
                final sideCase =
                    face != null &&
                            (face.albumIndex != foregroundIndex ||
                                _opening.isDismissed)
                        ? widget.albums.keys[face.albumIndex]
                        : null;
                _hoveredSideCase.value = sideCase;
                if (animateCover) _spineMotion.focus(sideCase);
              }
              if (animateCover) {
                _tiltCover(
                  hovering
                      ? _galleryPointerTilt((pointer - center) / (size / 2))
                      : Offset.zero,
                );
              }
            }

            void hover(PointerEvent event) {
              if (_throwCoverKey == null) {
                updateHover(event.localPosition);
              } else if (!_draggingCover && event is PointerHoverEvent) {
                _hoverDuringReturn = event.localPosition;
              }
            }

            final onDismissCover = widget.onDismissCover;
            void showCoverMenu(Offset local, Offset global) {
              if (hitCover(local) case final index?) {
                if (!widget.albums[index].isLoading) {
                  unawaited(onCoverMenu!(widget.albums[index], global));
                }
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
                            _pages.position.isScrollingNotifier.value) {
                          return;
                        }
                        if (hitCover(details.localPosition) case final index?) {
                          if (widget.albums[index].isLoading) return;
                          _draggingCover = true;
                          // A vertical drag changes height only. Keep the same
                          // camera focus until the mouse actually moves again.
                          _hoverDuringReturn = null;
                          final key = widget.albums.keys[index];
                          final weight =
                              animateCover && index == foregroundIndex
                                  ? focusWeight(index)
                                  : 0.0;
                          final pose = (
                            tilt: _hoverTilt.value * weight,
                            bank:
                                _bankAngle.value *
                                Curves.easeInOut.transform(weight),
                          );
                          setState(() {
                            _throwCoverKey = key;
                            _throwCoverPose = pose;
                          });
                        }
                      },
              onVerticalDragUpdate:
                  onDismissCover == null
                      ? null
                      : (details) {
                        if (!_draggingCover) return;
                        _throwOffset.value += details.delta.dy;
                      },
              onVerticalDragEnd:
                  onDismissCover == null
                      ? null
                      : (_) {
                        _finishCoverDrag(
                          -constraints.maxHeight,
                          dismiss: -_throwOffset.value >= dismissDistance,
                          onReturned: updateHover,
                        );
                      },
              onVerticalDragCancel:
                  onDismissCover == null
                      ? null
                      : () => _finishCoverDrag(
                        0,
                        dismiss: false,
                        onReturned: updateHover,
                      ),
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
                              size * 0.2 +
                                  maxFloat +
                                  _queueMotion.dropClearance(size),
                              _throwOffset,
                            ),
                    child: Stack(
                      fit: StackFit.expand,
                      clipBehavior: Clip.none,
                      children: [
                        RepaintBoundary(
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              for (final face in faces)
                                cache.layer(
                                  face,
                                  () => translateCover(
                                    face.albumIndex,
                                    Stack(
                                      clipBehavior: Clip.none,
                                      children: buildFace(face).toList(),
                                    ),
                                    key: ValueKey((
                                      widget.albums.keys[face.albumIndex],
                                      face.surface,
                                    )),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (foregroundIndex != null)
                          cache.foreground(
                            _spineMotion.amount(
                              widget.albums.keys[foregroundIndex],
                            ),
                            () => AnimatedBuilder(
                              animation:
                                  _queueMotion.slides(
                                        widget.albums.keys[foregroundIndex],
                                        foregroundIndex - page,
                                      )
                                      ? Listenable.merge([
                                        _foregroundMotion,
                                        _queueMotion.animation,
                                      ])
                                      : _foregroundMotion,
                              child:
                                  widget.albums[foregroundIndex].isLoading ||
                                          widget.albums.keys[foregroundIndex] ==
                                              _throwCoverKey
                                      ? null
                                      : widget.buildCoverActions?.call(
                                        widget.albums[foregroundIndex],
                                        _coverHovered,
                                      ),
                              builder: (context, child) {
                                final projected =
                                    cache.front = projectForeground(
                                      foregroundIndex,
                                    );
                                final amplitude = floatAmplitude(
                                  foregroundIndex,
                                );
                                final cover = Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    _galleryShadow(
                                      projected,
                                      size,
                                      scheme.shadow.withValues(
                                        alpha:
                                            0.24 * focusWeight(foregroundIndex),
                                      ),
                                      _floatPhase,
                                      amplitude,
                                    ),
                                    ...projected.expand(buildFace),
                                    ..._galleryFavorites(
                                      context,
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
                                return translateCover(foregroundIndex, cover);
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
            return !animateCover &&
                    widget.buildCoverActions == null &&
                    onCoverMenu == null
                ? gallery
                : MouseRegion(
                  onEnter: hover,
                  onHover: hover,
                  onExit: (_) {
                    _hoverDuringReturn = null;
                    _clearCoverHover();
                  },
                  child: gallery,
                );
          },
        );
      },
    );
  }
}
