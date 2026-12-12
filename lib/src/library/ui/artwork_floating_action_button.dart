import 'dart:async';
import '../../app/button_action_progress.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:smplayer_flutter/src/library/ui/artwork_overlay_glass.dart';

import '../../app/smplayer_glass.dart';

class ArtworkFloatingActionButton extends StatelessWidget {
  const ArtworkFloatingActionButton({
    super.key,
    required this.tooltip,
    this.showTooltip = true,
    required this.icon,
    required this.onPressed,
    this.size = 48,
    this.iconSize,
    this.hoverScale = 1.1,
    this.scaleKey,
    this.glassVisible = true,
  });

  final String tooltip;
  final bool showTooltip;
  final Widget icon;
  final FutureOr<void> Function()? onPressed;
  final double size;
  final double? iconSize;
  final double hoverScale;
  final Key? scaleKey;
  final bool glassVisible;

  @override
  Widget build(BuildContext context) {
    final surface = _ArtworkFloatingButtonSurface(
      icon: icon,
      onPressed: onPressed,
      size: size,
      iconSize: iconSize,
      hoverScale: hoverScale,
      scaleKey: scaleKey,
      glassVisible: glassVisible,
    );
    if (showTooltip) return Tooltip(message: tooltip, child: surface);
    return MergeSemantics(child: Semantics(label: tooltip, child: surface));
  }
}

class _ArtworkFloatingButtonSurface extends StatefulWidget {
  const _ArtworkFloatingButtonSurface({
    required this.icon,
    required this.onPressed,
    required this.size,
    required this.iconSize,
    required this.hoverScale,
    required this.scaleKey,
    required this.glassVisible,
  });

  final Widget icon;
  final FutureOr<void> Function()? onPressed;
  final double size;
  final double? iconSize;
  final double hoverScale;
  final Key? scaleKey;
  final bool glassVisible;

  @override
  State<_ArtworkFloatingButtonSurface> createState() =>
      _ArtworkFloatingButtonSurfaceState();
}

class _ArtworkFloatingButtonSurfaceState
    extends State<_ArtworkFloatingButtonSurface>
    with ButtonActionProgress<_ArtworkFloatingButtonSurface> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final button = SizedBox.square(
      dimension: widget.size,
      child: IconButton(
        padding: EdgeInsets.zero,
        iconSize: widget.iconSize ?? widget.size * 0.46,
        style: IconButton.styleFrom(
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white54,
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          minimumSize: Size.square(widget.size),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const CircleBorder(),
        ).copyWith(
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          splashFactory: NoSplash.splashFactory,
        ),
        onPressed:
            actionPending || widget.onPressed == null
                ? null
                : () => runButtonAction(widget.onPressed!),
        icon: IconTheme(
          data: IconThemeData(
            color: widget.onPressed == null ? Colors.white54 : Colors.white,
            size: widget.iconSize ?? widget.size * 0.46,
          ),
          child:
              actionPending
                  ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                  : widget.icon,
        ),
      ),
    );
    return MouseRegion(
      onEnter: (_) {
        setState(() {
          _hovered = true;
        });
      },
      onExit: (_) {
        setState(() {
          _hovered = false;
        });
      },
      child: AnimatedScale(
        key: widget.scaleKey,
        scale: widget.onPressed != null && _hovered ? widget.hoverScale : 1,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: Container(
          foregroundDecoration: const BoxDecoration(
            shape: BoxShape.circle,
            border: Border.fromBorderSide(
              BorderSide(color: artworkOverlayBorderColor),
            ),
          ),
          child:
              NativeGlassSurface.isSupported
                  ? ClipOval(
                    child: NativeGlassSurface(
                      borderRadius: widget.size / 2,
                      brightness: Brightness.dark,
                      glassVisible: widget.glassVisible,
                      child: button,
                    ),
                  )
                  : AdaptiveGlass(
                    shape: const LiquidOval(),
                    useOwnLayer: true,
                    quality: GlassQuality.minimal,
                    settings: artworkOverlayGlassSettings,
                    child: GlassGlow(
                      glowColor: artworkOverlayGlowColor,
                      glowRadius: widget.size * artworkOverlayGlowRadiusFactor,
                      child: button,
                    ),
                  ),
        ),
      ),
    );
  }
}
