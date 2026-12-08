part of 'mini_mode_surface.dart';

class _MiniModeButton extends StatefulWidget {
  const _MiniModeButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.disabled,
    required this.onPressed,
    required this.size,
    required this.padding,
    this.onLongPress,
    this.primary = false,
    this.active = false,
    this.favorite = false,
    this.loading = false,
  });

  final String tooltip;
  final _MiniModeIconName icon;
  final bool disabled;
  final VoidCallback onPressed;
  final VoidCallback? onLongPress;
  final double size;
  final double padding;
  final bool primary;
  final bool active;
  final bool favorite;
  final bool loading;

  @override
  State<_MiniModeButton> createState() => _MiniModeButtonState();
}

class _MiniModeButtonState extends State<_MiniModeButton> {
  static const _favoriteAccent = SmPlayerFavoriteIcon.activeColor;
  static const _electronActiveGlassColor = Color(0x2effffff);
  static const _electronHoverGlassColor = Color(0x33ffffff);

  LiquidGlassSettings _glassSettings(Color glassColor) {
    return LiquidGlassSettings(
      glassColor: glassColor,
      thickness: 20,
      blur: 46,
      chromaticAberration: 0,
      lightIntensity: 0.1,
      ambientStrength: 0.08,
      refractiveIndex: 1.06,
      saturation: 1.65,
      glowIntensity: 0.04,
      standardOpacityMultiplier: 0.35,
    );
  }

  var _hovered = false;
  var _pressed = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.favorite ? _favoriteAccent : Colors.white;
    final showGlass =
        !widget.disabled && (widget.primary || widget.active || _hovered);
    final glassColor =
        _hovered && !widget.primary && !widget.active && !widget.favorite
            ? _electronHoverGlassColor
            : _electronActiveGlassColor;
    final icon = _MiniModeIcon(
      icon: widget.icon,
      color: color,
      size: widget.size - widget.padding * 2,
    );
    final content = IconTheme(
      data: IconThemeData(color: color),
      child:
          widget.loading
              ? const CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              )
              : icon,
    );
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor:
            widget.disabled
                ? SystemMouseCursors.basic
                : SystemMouseCursors.click,
        onEnter: (_) {
          setState(() {
            _hovered = true;
          });
        },
        onExit: (_) {
          setState(() {
            _hovered = false;
            _pressed = false;
          });
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.disabled ? null : widget.onPressed,
          onLongPress: widget.disabled ? null : widget.onLongPress,
          onTapDown:
              widget.disabled
                  ? null
                  : (_) {
                    setState(() {
                      _pressed = true;
                    });
                  },
          onTapCancel:
              widget.disabled
                  ? null
                  : () {
                    setState(() {
                      _pressed = false;
                    });
                  },
          onTapUp:
              widget.disabled
                  ? null
                  : (_) {
                    setState(() {
                      _pressed = false;
                    });
                  },
          child: AnimatedScale(
            scale:
                _pressed && !widget.disabled
                    ? 0.97
                    : _hovered && !widget.disabled
                    ? 1.08
                    : 1,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            child: Opacity(
              opacity: widget.disabled ? 0.48 : 1,
              child: SizedBox(
                width: widget.size,
                height: widget.size,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeOutCubic,
                  child:
                      showGlass
                          ? IgnorePointer(
                            key: const ValueKey('glass'),
                            child:
                                NativeGlassSurface.isSupported
                                    ? NativeGlassSurface(
                                      borderRadius: widget.size / 2,
                                      brightness: Brightness.dark,
                                      child: Padding(
                                        padding: EdgeInsets.all(widget.padding),
                                        child: content,
                                      ),
                                    )
                                    : GlassIconButton(
                                      size: widget.size,
                                      iconSize:
                                          widget.size - widget.padding * 2,
                                      useOwnLayer: true,
                                      settings: _glassSettings(glassColor),
                                      glowColor: Colors.white.withValues(
                                        alpha: 0.18,
                                      ),
                                      glowRadius: widget.size * 0.44,
                                      onPressed: () {},
                                      icon: content,
                                    ),
                          )
                          : Padding(
                            key: const ValueKey('plain'),
                            padding: EdgeInsets.all(widget.padding),
                            child:
                                widget.loading
                                    ? const CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    )
                                    : icon,
                          ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
