part of 'now_playing_gallery_stage.dart';

class _GalleryQueueMotion {
  _GalleryQueueMotion(TickerProvider vsync)
    : animation = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 390),
        value: 1,
      );

  final AnimationController animation;
  Map<Object, double> _previousSlots = {};
  Set<Object> _removedKeys = {};
  Set<Object> _returningKeys = {};

  void update({
    required GalleryAlbums previous,
    required GalleryAlbums current,
    required int previousPage,
    required int range,
    required bool animate,
  }) {
    if (previous.length == current.length) return;
    final shrinking = current.length < previous.length;
    final changed =
        shrinking
            ? previous.keys.where((key) => current.indexOf(key) < 0).toSet()
            : current.keys.where((key) => previous.indexOf(key) < 0).toSet();
    final returning =
        shrinking ? <Object>{} : changed.intersection(_removedKeys);
    if (shrinking) _removedKeys = changed;
    _removedKeys.removeAll(returning);
    if (!animate ||
        changed.length != (previous.length - current.length).abs()) {
      finish();
      return;
    }
    final start = math.max(0, previousPage - range);
    final end = math.min(previous.length, previousPage + range + 1);
    final slots = <Object, double>{};
    for (var index = start; index < end; index++) {
      final key = previous.keys[index];
      slots[key] = slot(key, (index - previousPage).toDouble());
    }
    _previousSlots = slots;
    _returningKeys = returning;
    animation.duration = Duration(milliseconds: returning.isEmpty ? 240 : 390);
    animation.forward(from: 0);
  }

  double slot(Object key, double target) {
    if (!animation.isAnimating) return target;
    final start = _previousSlots[key];
    if (start == null || start == target) return target;
    final progress =
        _returningKeys.isEmpty
            ? animation.value
            : (animation.value / 0.72).clamp(0.0, 1.0);
    return start + (target - start) * Curves.easeInOut.transform(progress);
  }

  bool slides(Object key, double target) =>
      animation.isAnimating && (_previousSlots[key] ?? target) != target;

  bool moves(Object key, double target) =>
      slides(key, target) ||
      (animation.isAnimating && _returningKeys.contains(key));

  double dropClearance(double coverSize) =>
      animation.isAnimating && _returningKeys.isNotEmpty ? coverSize * 0.52 : 0;

  double drop(Object key, double coverSize) =>
      _returningKeys.contains(key) ? dropHeight(coverSize) : 0;

  double dropHeight(double coverSize) {
    if (!animation.isAnimating || _returningKeys.isEmpty) return 0;
    final progress = ((animation.value - 0.28) / 0.72).clamp(0.0, 1.0);
    return -coverSize * 0.52 * (1 - progress * progress);
  }

  void returnInitial(Object key) {
    _returningKeys = {key};
    animation.forward(from: 0);
  }

  void finish() {
    if (animation.isAnimating) animation.value = 1;
    _previousSlots = {};
    _returningKeys = {};
  }
}

Widget _translateGalleryCover(
  Listenable? motion,
  Offset Function() offset,
  Widget child, {
  Key? key,
}) {
  return AnimatedBuilder(
    key: key,
    animation: motion ?? kAlwaysDismissedAnimation,
    child: child,
    builder:
        (context, child) => Transform.translate(offset: offset(), child: child),
  );
}

class _GallerySpineMotion {
  _GallerySpineMotion(TickerProvider vsync)
    : animation = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 170),
        value: 1,
      );

  final AnimationController animation;
  Map<Object, double> _from = {};
  Object? _focusedKey;

  double amount(Object key) {
    final from = _from[key] ?? 0;
    final target = key == _focusedKey ? 1.0 : 0.0;
    if (from == target) return target;
    final progress = Curves.easeOutCubic.transform(animation.value);
    return from + (target - from) * progress;
  }

  void discard(Object key) {
    _from.remove(key);
    if (_focusedKey == key) _focusedKey = null;
    if (_focusedKey == null && _from.isEmpty) animation.stop();
  }

  void focus(Object? key) {
    if (key == _focusedKey) return;
    _from = {
      for (final active in {
        ..._from.keys,
        if (_focusedKey case final key?) key,
      })
        if (amount(active) > 0.01) active: amount(active),
    };
    _focusedKey = key;
    animation.forward(from: 0);
  }
}

extension _GalleryCoverMotion on _NowPlayingGalleryStageState {
  void _finishCoverDrag(
    double endOffset, {
    required bool dismiss,
    required ValueChanged<Offset> onReturned,
  }) {
    if (!_draggingCover) return;
    _draggingCover = false;
    final key = _throwCoverKey!;
    void finish() {
      _clearDragPose();
      _throwOffset.value = 0;
      if (dismiss) {
        _spineMotion.discard(key);
        _clearCoverHover();
        final index = widget.albums.indexOf(key);
        if (index >= 0) widget.onDismissCover?.call(widget.albums[index]);
      } else if (_hoverDuringReturn case final pointer?) {
        onReturned(pointer);
      }
    }

    final height = -_throwOffset.value;
    if (MediaQuery.disableAnimationsOf(context) || (!dismiss && height <= 0)) {
      finish();
      return;
    }
    const gravity = 2400.0;
    final durationMs =
        dismiss
            ? 175
            : (1000 * math.sqrt(2 * height / gravity)).round().clamp(80, 320);
    _throwOffset
        .animateTo(
          dismiss ? endOffset : 0,
          duration: Duration(milliseconds: durationMs),
          curve: dismiss ? Curves.easeOutCubic : Curves.easeInQuad,
        )
        .then((_) => finish());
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
    _hoveredSideCase.value = null;
    _spineMotion.focus(null);
    _tiltCover(Offset.zero);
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
}

({double x, double z, double yaw}) _galleryPose(
  double distance,
  double size,
  double cameraDistance,
  double openAmount,
  bool reduceMotion,
  double cameraAdvance,
) {
  final distanceFromFocus = distance.abs();
  final opening =
      openAmount *
      Curves.easeInOut.transform(
        (1 - distanceFromFocus / 0.86).clamp(0.0, 1.0),
      );
  final x = _gallerySlotX(distance, size, openAmount);
  final restingDepth = -size * (1 - opening) * (reduceMotion ? 0.08 : 0.22);
  final z = restingDepth + cameraAdvance;
  final cameraYaw = math.atan2(-x, cameraDistance - restingDepth);
  // Move along the viewing ray so the spine stays under the pointer.
  final projectedX = x * (cameraDistance - z) / (cameraDistance - restingDepth);
  final frontReveal = 0.12 + 0.065 * distanceFromFocus.clamp(0.0, 5.0);
  final spineYaw =
      cameraYaw - (distance < 0 ? -1 : 1) * (math.pi / 2 - frontReveal);
  return (x: projectedX, z: z, yaw: spineYaw * (1 - opening));
}
