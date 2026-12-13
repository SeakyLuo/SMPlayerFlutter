import 'package:flutter/material.dart';
import '../i18n/app_i18n.dart';
import 'shell_models.dart';

class MacOSFullScreenControls extends StatelessWidget {
  const MacOSFullScreenControls({
    super.key,
    required this.onClose,
    required this.onExitFullScreen,
    this.visible = true,
  });

  final VoidCallback? onClose;
  final VoidCallback? onExitFullScreen;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 5,
      top: 0,
      height: SmPlayerShellMetrics.minimalTitlebarHeight,
      child: IgnorePointer(
        ignoring: !visible,
        child: ExcludeFocus(
          excluding: !visible,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: Row(
              spacing: 3,
              children: [
                _MacOSFullScreenButton(
                  color: const Color(0xffff5f57),
                  icon: Icons.close,
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: onClose,
                ),
                _MacOSFullScreenButton(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.25),
                  icon: Icons.remove,
                ),
                _MacOSFullScreenButton(
                  color: const Color(0xff28c840),
                  icon: Icons.fullscreen_exit,
                  tooltip: context.smPlayerI18n.t(
                    'nowPlaying.exitFullScreenItem',
                  ),
                  onPressed: onExitFullScreen,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MacOSFullScreenButton extends StatelessWidget {
  const _MacOSFullScreenButton({
    required this.color,
    required this.icon,
    this.tooltip,
    this.onPressed,
  });

  final Color color;
  final IconData icon;
  final String? tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 20,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ).copyWith(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused) ||
                    states.contains(WidgetState.pressed)
                ? const Color(0xaf000000)
                : Colors.transparent;
          }),
        ),
        icon: DecoratedBox(
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: 14),
        ),
      ),
    );
  }
}
