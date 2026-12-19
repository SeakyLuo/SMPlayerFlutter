import 'package:flutter/material.dart';

bool mobileControls(BuildContext context) {
  final platform = Theme.of(context).platform;
  return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
}

Offset touchMenuAnchor(BuildContext context) {
  final box = context.findRenderObject() as RenderBox;
  return box.localToGlobal(box.size.center(Offset.zero));
}
