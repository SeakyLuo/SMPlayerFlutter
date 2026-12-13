import 'package:flutter/material.dart';

bool mobileControls(BuildContext context) {
  final platform = Theme.of(context).platform;
  return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
}

Offset touchMenuAnchor(BuildContext context) {
  final box = context.findRenderObject() as RenderBox;
  return box.localToGlobal(box.size.center(Offset.zero));
}

class TouchReorderHandle extends StatelessWidget {
  const TouchReorderHandle({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 44,
    child: Icon(Icons.drag_handle, size: 20),
  );
}
