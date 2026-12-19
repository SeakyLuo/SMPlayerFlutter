import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class HoldMenuDragRecognizer extends DelayedMultiDragGestureRecognizer {
  HoldMenuDragRecognizer({required this.onMenu, this.canMove = true})
    : super(allowedButtonsFilter: (buttons) => buttons == kPrimaryButton);

  final ValueChanged<Offset> onMenu;
  final bool canMove;

  // Both Draggable and ReorderableList supply their own drag factory.
  @override
  set onStart(GestureMultiDragStartCallback? start) {
    super.onStart =
        start == null
            ? null
            : (origin) {
              HapticFeedback.selectionClick();
              return _HeldItem(origin, canMove ? start : null, onMenu);
            };
  }
}

class HoldMenuReorderListener extends ReorderableDragStartListener {
  const HoldMenuReorderListener({
    super.key,
    required super.index,
    required super.enabled,
    required super.child,
    required this.onMenu,
  });

  final ValueChanged<Offset> onMenu;

  @override
  MultiDragGestureRecognizer createRecognizer() =>
      HoldMenuDragRecognizer(onMenu: onMenu);
}

// Delay creating the drag avatar so a stationary hold never enters a drop target.
class _HeldItem extends Drag {
  _HeldItem(this.origin, this.start, this.onMenu);
  final Offset origin;
  final GestureMultiDragStartCallback? start;
  final ValueChanged<Offset> onMenu;
  Drag? _drag;
  bool _moved = false;

  @override
  void update(DragUpdateDetails details) {
    if (_moved) {
      _drag?.update(details);
    } else if ((details.globalPosition - origin).distance > kTouchSlop) {
      _moved = true;
      _drag = start?.call(details.globalPosition);
    }
  }

  @override
  void end(DragEndDetails details) {
    if (_moved) {
      _drag?.end(details);
    } else {
      onMenu(origin);
    }
  }

  @override
  void cancel() => _drag?.cancel();
}

class HoldMenuDraggable<T extends Object> extends Draggable<T> {
  const HoldMenuDraggable({
    super.key,
    required super.data,
    required this.onMenu,
    required super.feedback,
    required super.child,
    super.maxSimultaneousDrags,
    super.dragAnchorStrategy,
    super.onDragStarted,
    super.onDragUpdate,
    super.onDragEnd,
    super.onDraggableCanceled,
  });

  final ValueChanged<Offset>? onMenu;

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) {
    final openMenu = onMenu;
    if (openMenu == null) return super.createRecognizer(onStart);
    return HoldMenuDragRecognizer(onMenu: openMenu)..onStart = onStart;
  }
}
