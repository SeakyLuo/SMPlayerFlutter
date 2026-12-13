import 'package:flutter/material.dart';
import '../app/text_icon_button.dart';

ButtonStyle songMetadataLinkStyle(
  BuildContext context, {
  required Color color,
  required TextStyle? textStyle,
  Size minimumSize = Size.zero,
  AlignmentGeometry? alignment,
}) {
  final accent = SmPlayerTextIconButtonColors.of(context).commandTextHover;
  return TextButton.styleFrom(
    textStyle: textStyle,
    enabledMouseCursor: SystemMouseCursors.click,
    splashFactory: NoSplash.splashFactory,
    padding: EdgeInsets.zero,
    minimumSize: minimumSize,
    alignment: alignment,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    overlayColor: Colors.transparent,
  ).copyWith(
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) =>
          states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused) ||
                  states.contains(WidgetState.pressed)
              ? accent
              : color,
    ),
  );
}
