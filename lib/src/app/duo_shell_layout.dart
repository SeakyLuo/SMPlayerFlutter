import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef DuoTrailingBar = ({double width, double top, bool compact});

abstract final class DuoRailMetrics {
  // The compact status icons sit inward from the trailing safe area's center.
  static const rightInset = 6.0;
  static const spacing = 10.0;
}

const _duoLayoutChannel = MethodChannel('smplayer_flutter/duo_layout');

final duoTrailingBarProvider = FutureProvider.autoDispose
    .family<DuoTrailingBar?, (Size, EdgeInsets)>((ref, viewport) async {
      if (!Platform.isIOS || viewport.$2.right == 0) return null;
      final layout = await _duoLayoutChannel
          .invokeMapMethod<String, Object>('trailingBar')
          .onError<MissingPluginException>((_, _) => null);
      if (layout == null) return null;
      return (
        width: layout['width']! as double,
        top: layout['top']! as double,
        compact: layout['compact']! as bool,
      );
    });

class DuoWorkspaceInset extends InheritedWidget {
  const DuoWorkspaceInset({
    super.key,
    required this.trailing,
    required super.child,
  });

  final double trailing;

  static double of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<DuoWorkspaceInset>()
          ?.trailing ??
      0;

  @override
  bool updateShouldNotify(DuoWorkspaceInset oldWidget) =>
      trailing != oldWidget.trailing;
}
