import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../app/hold_menu_drag.dart';

import '../../remote/music_share_access.dart';
import '../../remote/music_share_models.dart';
import 'local_folder_model.dart';

class LocalTouchDrag extends StatefulWidget {
  const LocalTouchDrag({
    super.key,
    required this.path,
    required this.title,
    required this.payload,
    required this.onMenu,
    required this.child,
  });

  final String path;
  final String title;
  final LocalItemsDragPayload payload;
  final FutureOr<void> Function(Offset)? onMenu;
  final Widget child;

  @override
  State<LocalTouchDrag> createState() => _LocalTouchDragState();
}

class _LocalTouchDragState extends State<LocalTouchDrag> {
  void _openMenu(Offset position) {
    if (mounted) widget.onMenu?.call(position);
  }

  @override
  Widget build(BuildContext context) {
    final canMove =
        !isRemoteMusicPath(widget.path) ||
        activeMusicShareAccess!.canWrite(widget.path);
    if (!canMove && widget.onMenu == null) return widget.child;
    final folder = widget.payload.folderPaths.isNotEmpty;
    final count =
        widget.payload.folderPaths.length + widget.payload.songIds.length;
    return _HeldDraggable(
      key: ValueKey((widget.path, canMove)),
      canMove: canMove,
      data: widget.payload,
      onMenu: _openMenu,
      feedback: FractionalTranslation(
        translation: const Offset(-0.5, -1.4),
        child: Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.6,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  folder ? Icons.folder_outlined : Icons.music_note_outlined,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (count > 1) Text(' × $count'),
              ],
            ),
          ),
        ),
      ),
      child: widget.child,
    );
  }
}

class _HeldDraggable extends Draggable<LocalItemsDragPayload> {
  const _HeldDraggable({
    super.key,
    required this.canMove,
    required super.data,
    required super.child,
    required super.feedback,
    required this.onMenu,
  }) : super(
         maxSimultaneousDrags: 1,
         dragAnchorStrategy: pointerDragAnchorStrategy,
       );

  final bool canMove;
  final ValueChanged<Offset> onMenu;

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) {
    return HoldMenuDragRecognizer(onMenu: onMenu, canMove: canMove)
      ..onStart = onStart;
  }
}
