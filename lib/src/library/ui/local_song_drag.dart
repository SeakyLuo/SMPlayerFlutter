import 'package:smplayer_flutter/src/app/touch_actions.dart';
import 'package:flutter/material.dart';
import 'dart:async';
import '../data/library_models.dart';
import 'local_folder_model.dart';
import 'local_touch_drag.dart';
import 'local_song_location.dart';

class DraggableLocalSong extends StatelessWidget {
  const DraggableLocalSong({
    super.key,
    required this.payload,
    required this.song,
    required this.onMenu,
    required this.multiSelect,
    required this.selected,
    required this.feedbackWidth,
    required this.child,
    this.located = false,
  });

  final LocalItemsDragPayload payload;
  final LibrarySong song;
  final FutureOr<void> Function(Offset) onMenu;
  final bool multiSelect, selected;
  final double feedbackWidth;
  final Widget child;
  final bool located;

  @override
  Widget build(BuildContext context) {
    final highlighted = LocalSongLocationHighlight(
      active: located,
      child: child,
    );
    if (mobileControls(context)) {
      if (multiSelect && !selected) return highlighted;
      return LocalTouchDrag(
        path: song.path,
        title: song.title,
        payload: payload,
        onMenu: multiSelect ? null : onMenu,
        child: highlighted,
      );
    }
    return Draggable<LocalItemsDragPayload>(
      data: payload,
      feedback: Material(
        color: Colors.transparent,
        child: Opacity(
          opacity: 0.85,
          child: SizedBox(width: feedbackWidth, child: child),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.55, child: child),
      child: highlighted,
    );
  }
}
