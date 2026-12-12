import 'vinyl_swipe_target.dart';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:smplayer_flutter/src/library/ui/default_album_artwork.dart';
import 'package:smplayer_flutter/src/library/ui/song_artwork.dart';

part 'immersive_vinyl_painters.dart';

class ImmersiveVinylTurntable extends StatefulWidget {
  const ImmersiveVinylTurntable({
    super.key,
    required this.songId,
    required this.onRecordSwipe,
    required this.previous,
    required this.artworkPath,
    required this.coverColor,
    required this.playing,
    required this.dark,
  });

  final int? songId;
  final ResolveVinylSwipe? onRecordSwipe;
  final bool previous;
  final String artworkPath;
  final Color coverColor;
  final bool playing;
  final bool dark;

  @override
  State<ImmersiveVinylTurntable> createState() =>
      _ImmersiveVinylTurntableState();
}

class _ImmersiveVinylTurntableState extends State<ImmersiveVinylTurntable>
    with TickerProviderStateMixin {
  static const _rotationPeriod = Duration(milliseconds: 5400);
  late final _rotation = AnimationController(vsync: this);

  late final _change = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1350),
    value: 1,
  );
  ImmersiveVinylTurntable? _outgoing;
  bool _returning = false;

  double _swipeDistance = 0;

  late final _drag = AnimationController(
    vsync: this,
    lowerBound: -1,
    upperBound: 1,
    value: 0,
  );
  VinylSwipeTarget? _target;
  ImmersiveVinylTurntable? _dragOrigin;
  bool _released = false;
  bool? _dragForward;

  void _clearDrag() {
    _drag.stop();
    _target = null;
    _dragOrigin = null;
    _dragForward = null;
    _released = false;
    _drag.value = 0;
  }

  double _topTravel = 0;

  void _startDrag(double size) {
    _swipeDistance = 0;
    final box = context.findRenderObject()! as RenderBox;
    // Bottom of the record must clear the top of the window.
    _topTravel = box.localToGlobal(Offset(0, size * 0.86)).dy;
  }

  void _updateDrag(double dy) {
    if (_released || _change.isAnimating) return;
    _swipeDistance += dy;
    final forward = _swipeDistance > 0;
    if (forward != _dragForward) {
      setState(() {
        _dragForward = forward;
        _target = widget.onRecordSwipe!(forward);
        _dragOrigin = widget;
      });
    }
    _drag.value = _swipeDistance / _topTravel;
  }

  void _settle(double end) {
    _released = true;
    _drag
        .animateTo(
          end,
          duration: Duration(
            milliseconds: (100 + 220 * (end - _drag.value).abs()).round(),
          ),
          curve: Curves.easeOutCubic,
        )
        .then((_) {
          if (end == 0 || widget.songId == _target?.songId) {
            setState(_clearDrag);
          }
        });
  }

  Future<void> _finishSwipe(DragEndDetails details) async {
    if (_released || _dragOrigin == null) return;
    final speed = details.velocity.pixelsPerSecond.dy;
    final flick = speed.abs() >= 500 && speed * _swipeDistance > 0;
    final target = _target;
    if (target == null ||
        target.songId == widget.songId ||
        (!flick && _swipeDistance.abs() < 40)) {
      _settle(0);
      return;
    }
    _settle(_dragForward! ? 1 : -1);
    final played = await target.play();
    if (mounted && !played && identical(target, _target)) _settle(0);
  }

  void _changeRecord(ImmersiveVinylTurntable previous) {
    // Keep the departing disc in flight while rapid skips replace the one below.
    if (_change.isAnimating &&
        _change.value < 0.72 &&
        !widget.previous == _returning) {
      return;
    }
    _returning = !widget.previous;
    _outgoing = previous;
    _change.forward(from: 0).then((_) {
      setState(() => _outgoing = null);
    });
  }

  void _syncRotation() {
    if (widget.playing && !MediaQuery.disableAnimationsOf(context)) {
      if (!_rotation.isAnimating) _rotation.repeat(period: _rotationPeriod);
    } else {
      _rotation.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _outgoing = null;
      _change.value = 1;
    }
    _syncRotation();
  }

  @override
  void didUpdateWidget(ImmersiveVinylTurntable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragOrigin != null && oldWidget.songId != widget.songId) {
      if (_released && _target?.songId == widget.songId) {
        if (!_drag.isAnimating && _drag.value.abs() == 1) _clearDrag();
        _syncRotation();
        return;
      }
      _clearDrag();
    }
    if (oldWidget.songId != widget.songId &&
        !MediaQuery.disableAnimationsOf(context)) {
      if (widget.songId == null || oldWidget.songId == null) {
        _outgoing = null;
        _change.value = 1;
      } else {
        _changeRecord(oldWidget);
      }
    }
    if (oldWidget.playing != widget.playing) _syncRotation();
  }

  @override
  void dispose() {
    _drag.dispose();
    _change.dispose();
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.maxWidth;
        final accent = HSLColor.fromColor(widget.coverColor);
        final baseTint = accent.withSaturation(accent.saturation * 0.09);
        final dark = widget.dark;
        final corners = BorderRadius.circular(size * 0.077);
        final standby = <int, VinylSwipeTarget>{};
        if (widget.onRecordSwipe case final resolve?) {
          for (final forward in [false, true]) {
            final target = resolve(forward);
            if (target != null &&
                target.songId != widget.songId &&
                target.songId != _outgoing?.songId &&
                target.songId != _dragOrigin?.songId &&
                target.songId != _target?.songId) {
              standby[target.songId] = target;
            }
          }
        }
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Transform.translate(
              offset: Offset(size * 0.006, size * 0.022),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: corners,
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      baseTint.withLightness(dark ? 0.21 : 0.74).toColor(),
                      baseTint.withLightness(dark ? 0.11 : 0.60).toColor(),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? 0.25 : 0.12),
                      blurRadius: size * 0.12,
                      offset: Offset(size * 0.080, size * 0.077),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? 0.33 : 0.16),
                      blurRadius: size * 0.049,
                      offset: Offset(size * 0.037, size * 0.036),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? 0.40 : 0.18),
                      blurRadius: size * 0.014,
                      offset: Offset(size * 0.008, size * 0.007),
                    ),
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: corners,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    baseTint.withLightness(dark ? 0.32 : 0.97).toColor(),
                    baseTint.withLightness(dark ? 0.15 : 0.82).toColor(),
                  ],
                ),
                border: Border.all(
                  color:
                      dark ? const Color(0x21ffffff) : const Color(0xb3ffffff),
                ),
              ),
            ),
            Positioned(
              left: size * 0.070,
              top: size * 0.073,
              width: size * 0.814,
              height: size * 0.814,
              child: CustomPaint(
                painter: _VinylRecessPainter(dark: dark, inset: size * 0.027),
                child: Padding(
                  padding: EdgeInsets.all(size * 0.027),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_dragOrigin case final origin?
                          when _target != null &&
                              origin.songId != _target!.songId) ...[
                        _recordLayer(
                          _dragForward! ? origin : _previewRecord(_target!),
                          size,
                          moving: false,
                        ),
                        _recordLayer(
                          _dragForward! ? _previewRecord(_target!) : origin,
                          size,
                          moving: true,
                          dragging: true,
                        ),
                      ] else if (_outgoing case final record?
                          when record.songId != widget.songId) ...[
                        _recordLayer(
                          _returning ? record : widget,
                          size,
                          moving: false,
                        ),
                        _recordLayer(
                          _returning ? widget : record,
                          size,
                          moving: true,
                        ),
                      ] else
                        _recordLayer(widget, size, moving: false),
                      for (final target in standby.values)
                        _recordLayer(
                          _previewRecord(target),
                          size,
                          moving: false,
                          standby: true,
                        ),
                      const CustomPaint(painter: _VinylSpindlePainter()),
                    ],
                  ),
                ),
              ),
            ),
            IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: widget.playing ? 1 : 0),
                duration:
                    MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 360),
                curve: Curves.easeInOut,
                builder:
                    (context, contact, _) => AnimatedBuilder(
                      animation: _change,
                      builder: (context, _) {
                        final t =
                            _returning ? 1 - _change.value : _change.value;
                        final down =
                            1 -
                            const Interval(
                              0,
                              0.24,
                              curve: Curves.easeInOut,
                            ).transform(t) +
                            const Interval(
                              0.72,
                              1,
                              curve: Curves.easeInOut,
                            ).transform(t);
                        return RepaintBoundary(
                          child: CustomPaint(
                            painter: _VinylArmPainter(
                              contact * down,
                              _rotation,
                            ),
                          ),
                        );
                      },
                    ),
              ),
            ),
            if (widget.onRecordSwipe != null)
              ClipRRect(
                borderRadius: corners,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onVerticalDragStart: (_) => _startDrag(size),
                  onVerticalDragUpdate:
                      (details) => _updateDrag(details.delta.dy),
                  onVerticalDragCancel: () {
                    if (!_released && _dragOrigin != null) _settle(0);
                  },
                  onVerticalDragEnd: _finishSwipe,
                ),
              ),
          ],
        );
      },
    );
  }

  ImmersiveVinylTurntable _previewRecord(VinylSwipeTarget target) =>
      widget.songId == target.songId
          ? widget
          : ImmersiveVinylTurntable(
            songId: target.songId,
            artworkPath: target.artworkPath,
            coverColor: widget.coverColor,
            playing: widget.playing,
            dark: widget.dark,
            previous: false,
            onRecordSwipe: null,
          );

  Widget _recordLayer(
    ImmersiveVinylTurntable record,
    double size, {
    required bool moving,
    bool dragging = false,
    bool standby = false,
  }) {
    return Offstage(
      key: ValueKey(record.songId),
      offstage: standby,
      child: AnimatedBuilder(
        animation:
            !moving
                ? const AlwaysStoppedAnimation<double>(0)
                : dragging
                ? _drag
                : _change,
        child: RepaintBoundary(child: _buildRecord(record, size, standby)),
        builder: (context, child) {
          if (dragging) {
            return Transform.translate(
              offset: Offset(
                0,
                _topTravel * (_dragForward! ? _drag.value - 1 : _drag.value),
              ),
              child: child,
            );
          }
          final travel =
              moving
                  ? Curves.easeInOutSine.transform(
                    _returning ? 1 - _change.value : _change.value,
                  )
                  : 0.0;
          final height = MediaQuery.sizeOf(context).height;
          return Transform.translate(
            offset: Offset(0, -height * travel),
            child: child,
          );
        },
      ),
    );
  }

  Widget _buildRecord(
    ImmersiveVinylTurntable record,
    double size,
    bool standby,
  ) {
    final turns = standby ? const AlwaysStoppedAnimation<double>(0) : _rotation;
    final artworkWidth = size * 0.76 * 0.60;
    final accent = HSLColor.fromColor(record.coverColor);
    final vinylTint =
        accent
            .withSaturation(accent.saturation * 0.64)
            .withLightness(0.65 + accent.lightness * 0.18)
            .toColor();
    return ClipOval(
      child: Stack(
        fit: StackFit.expand,
        children: [
          RotationTransition(
            turns: turns,
            child: RepaintBoundary(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(
                  sigmaX: size * 0.033,
                  sigmaY: size * 0.033,
                  tileMode: TileMode.clamp,
                ),
                child: SongArtwork(
                  artworkPath: record.artworkPath,
                  decodeWidth: artworkWidth,
                  fallback: const ColoredBox(color: Color(0xff82969c)),
                ),
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                colors: [
                  vinylTint.withValues(alpha: 0.40),
                  vinylTint.withValues(alpha: 0.32),
                  vinylTint.withValues(alpha: 0.49),
                ],
                stops: const [0.67, 0.84, 1],
              ),
            ),
          ),
          const RepaintBoundary(
            child: CustomPaint(painter: _VinylGroovePainter()),
          ),
          RotationTransition(
            turns: turns,
            child: RepaintBoundary(
              child: FractionallySizedBox(
                widthFactor: 0.67,
                heightFactor: 0.67,
                child: ClipOval(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ImageFiltered(
                        imageFilter: ImageFilter.blur(
                          sigmaX: size * 0.036,
                          sigmaY: size * 0.036,
                          tileMode: TileMode.clamp,
                        ),
                        child: SongArtwork(
                          artworkPath: record.artworkPath,
                          decodeWidth: artworkWidth,
                          fallback: const DefaultAlbumArtwork(),
                        ),
                      ),
                      ColoredBox(
                        color: Color.lerp(
                          vinylTint,
                          Colors.white,
                          0.24,
                        )!.withValues(alpha: 0.68),
                      ),
                      FractionallySizedBox(
                        widthFactor: 0.60 / 0.67,
                        heightFactor: 0.60 / 0.67,
                        child: ClipOval(
                          child: SongArtwork(
                            artworkPath: record.artworkPath,
                            decodeWidth: artworkWidth,
                            fallback: const DefaultAlbumArtwork(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
