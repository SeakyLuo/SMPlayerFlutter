import 'dart:async';

import 'package:flutter/widgets.dart';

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
