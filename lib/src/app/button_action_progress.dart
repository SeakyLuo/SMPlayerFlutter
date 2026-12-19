import 'dart:async';

import 'package:flutter/material.dart';

mixin ButtonActionProgress<T extends StatefulWidget> on State<T> {
  var _runningAction = false;
  var _actionPending = false;

  bool get actionPending => _actionPending;

  void runButtonAction(FutureOr<void> Function() action) {
    if (_runningAction) return;
    final result = action();
    if (result is Future<void>) unawaited(_trackAction(result));
  }

  Future<void> _trackAction(Future<void> action) async {
    _runningAction = true;
    final timer = Timer(const Duration(milliseconds: 150), () {
      if (mounted) setState(() => _actionPending = true);
    });
    try {
      await action;
    } finally {
      timer.cancel();
      _runningAction = false;
      if (mounted && actionPending) setState(() => _actionPending = false);
    }
  }
}

/// Only the idle content participates in layout, including intrinsic measurement.
Widget buttonProgressIcon(Widget icon, Color color, {double? progress}) {
  return Stack(
    children: [
      Opacity(opacity: 0, child: icon),
      Positioned.fill(
        child: CircularProgressIndicator(
          value: progress,
          strokeWidth: 2,
          color: color,
        ),
      ),
    ],
  );
}

Widget buttonProgressLabel(
  Widget label,
  Color color, {
  double? progress,
  Widget? pendingLabel,
}) {
  return Stack(
    clipBehavior: Clip.none,
    children: [
      if (pendingLabel == null)
        label
      else ...[
        Opacity(opacity: 0, child: label),
        Positioned.fill(
          child: FittedBox(fit: BoxFit.scaleDown, child: pendingLabel),
        ),
      ],
      Positioned(
        left: 0,
        right: 0,
        bottom: -4,
        child: LinearProgressIndicator(
          value: progress,
          minHeight: 2,
          color: color,
          backgroundColor: color.withValues(alpha: 0.2),
        ),
      ),
    ],
  );
}
