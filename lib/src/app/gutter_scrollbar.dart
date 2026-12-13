import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

class GutterScrollbar extends RawScrollbar {
  const GutterScrollbar({
    super.key,
    required this.gutter,
    required super.controller,
    required super.child,
    super.interactive,
  }) : super(
         thumbVisibility: true,
         trackVisibility: false,
         scrollbarOrientation: ScrollbarOrientation.right,
       );

  final double gutter;

  @override
  RawScrollbarState<GutterScrollbar> createState() => _GutterScrollbarState();
}

class _GutterScrollbarState extends RawScrollbarState<GutterScrollbar> {
  bool _hovered = false;
  bool _dragged = false;

  @override
  void updateScrollbarPainter() {
    super.updateScrollbarPainter();
    final theme = ScrollbarTheme.of(context);
    final states = {
      if (_hovered) WidgetState.hovered,
      if (_dragged) WidgetState.dragged,
    };
    final thickness = theme.thickness!.resolve(states)!;
    scrollbarPainter
      ..color = theme.thumbColor!.resolve(states)!
      ..thickness = thickness
      ..radius = theme.radius
      ..minLength = theme.minThumbLength ?? 48
      ..mainAxisMargin = theme.mainAxisMargin!
      ..crossAxisMargin = (widget.gutter - thickness) / 2;
  }

  void _setHovered(bool hovered) {
    if (_hovered == hovered) return;
    _hovered = hovered;
    updateScrollbarPainter();
  }

  @override
  void handleHover(PointerHoverEvent event) {
    super.handleHover(event);
    _setHovered(
      isPointerOverScrollbar(event.position, event.kind, forHover: true),
    );
  }

  @override
  void handleHoverExit(PointerExitEvent event) {
    super.handleHoverExit(event);
    _setHovered(false);
  }

  @override
  void handleThumbPressStart(Offset localPosition) {
    super.handleThumbPressStart(localPosition);
    _dragged = true;
    updateScrollbarPainter();
  }

  @override
  void handleThumbPressEnd(Offset localPosition, Velocity velocity) {
    super.handleThumbPressEnd(localPosition, velocity);
    _dragged = false;
    updateScrollbarPainter();
  }
}
