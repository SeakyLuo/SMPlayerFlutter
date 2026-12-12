part of 'media_control.dart';

class MediaControlPlayerFrame extends StatelessWidget {
  const MediaControlPlayerFrame({
    super.key,
    required this.artworkPath,
    required this.child,
    this.borderRadius = const BorderRadius.vertical(top: Radius.circular(18)),
    this.preserveWideBackground = false,
    this.showBackground = true,
  });

  final String? artworkPath;
  final Widget child;
  final BorderRadius borderRadius;
  final bool preserveWideBackground;
  final bool showBackground;

  @override
  Widget build(BuildContext context) {
    if (!showBackground) {
      return Material(type: MaterialType.transparency, child: child);
    }
    return Material(
      color: Colors.transparent,
      child: LayoutBuilder(
        builder: (context, outerConstraints) {
          final compact = outerConstraints.maxWidth <= _playerCompactBreakpoint;
          return _PlayerBarShadowFrame(
            compact: compact,
            child: ClipRRect(
              borderRadius: borderRadius,
              child: _PlayerLiquidGlassFrame(
                compact: compact,
                child: _PlayerTintedFrame(
                  artworkPath: artworkPath,
                  preserveWideBackground: preserveWideBackground,
                  child: child,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PlayerBarShadowFrame extends StatelessWidget {
  const _PlayerBarShadowFrame({required this.compact, required this.child});

  final bool compact;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = MediaControlThemeColors.of(context);
    return DecoratedBox(
      key: const ValueKey('MediaControl.PlayerFrameShadow'),
      decoration: BoxDecoration(
        boxShadow:
            compact
                ? [
                  BoxShadow(
                    color: colors.compactPlayerShadow,
                    offset: Offset(0, colors.compactShadowOffsetY),
                    blurRadius: colors.compactShadowBlur,
                  ),
                ]
                : [
                  BoxShadow(
                    color: colors.playerShadow,
                    offset: Offset(0, colors.wideShadowOffsetY),
                    blurRadius: colors.wideShadowBlur,
                  ),
                ],
      ),
      child: child,
    );
  }
}

class _PlayerLiquidGlassFrame extends StatelessWidget {
  const _PlayerLiquidGlassFrame({required this.compact, required this.child});

  final bool compact;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = MediaControlThemeColors.of(context);
    return SmPlayerGlass(
      useOwnLayer: true,
      quality: GlassQuality.minimal,
      shape: const LiquidRoundedRectangle(borderRadius: 0),
      settings: LiquidGlassSettings(
        blur: 46,
        thickness: 20,
        lightIntensity: 0.1,
        chromaticAberration: 0,
        saturation: 1.65,
        glassColor: colors.glassColor,
        standardOpacityMultiplier: 0.35,
      ),
      clipBehavior: Clip.hardEdge,
      allowElevation: false,
      child: child,
    );
  }
}

class _PlayerTintedFrame extends StatefulWidget {
  const _PlayerTintedFrame({
    required this.artworkPath,
    required this.preserveWideBackground,
    required this.child,
  });

  final String? artworkPath;
  final bool preserveWideBackground;
  final Widget child;

  @override
  State<_PlayerTintedFrame> createState() => _PlayerTintedFrameState();
}

class _PlayerTintedFrameState extends State<_PlayerTintedFrame> {
  var _accentColor = _defaultArtworkAccentColor;
  var _loadSerial = 0;

  @override
  void initState() {
    super.initState();
    _loadArtworkAccentColor();
  }

  @override
  void didUpdateWidget(covariant _PlayerTintedFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artworkPath != widget.artworkPath) {
      _loadArtworkAccentColor();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth <= _playerCompactBreakpoint;
        final colors = MediaControlThemeColors.of(context);
        final coverWash = _accentColor.withValues(alpha: colors.coverWashAlpha);
        final compactCoverWash = _accentColor.withValues(
          alpha: colors.compactCoverWashAlpha,
        );
        final useCompactBackground = compact && !widget.preserveWideBackground;
        final borderColor =
            compact ? colors.compactPlayerBorder : colors.playerBorder;
        final border =
            compact
                ? Border(top: BorderSide(color: borderColor))
                : Border.all(color: borderColor);

        return DecoratedBox(
          key: const ValueKey('MediaControl.PlayerFrameBorder'),
          decoration: BoxDecoration(border: border),
          child:
              useCompactBackground
                  ? _PlayerCompactTintedBackground(
                    colors: colors,
                    coverWash: compactCoverWash,
                    child: widget.child,
                  )
                  : _PlayerWideTintedBackground(
                    colors: colors,
                    coverWash: coverWash,
                    child: widget.child,
                  ),
        );
      },
    );
  }

  void _loadArtworkAccentColor() {
    final loadSerial = _loadSerial + 1;
    _loadSerial = loadSerial;
    final artworkPath = widget.artworkPath ?? '';
    if (artworkPath.isEmpty) {
      _setAccentColor(_defaultArtworkAccentColor);
      return;
    }

    unawaited(
      extractPlayerArtworkAccentColor(artworkPath).then((color) {
        if (!mounted || loadSerial != _loadSerial) {
          return;
        }
        _setAccentColor(color);
      }),
    );
  }

  void _setAccentColor(Color color) {
    if (_accentColor == color) {
      return;
    }
    setState(() {
      _accentColor = color;
    });
  }
}

class _PlayerWideTintedBackground extends StatelessWidget {
  const _PlayerWideTintedBackground({
    required this.colors,
    required this.coverWash,
    required this.child,
  });

  final MediaControlThemeColors colors;
  final Color coverWash;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Widget withInsetHighlight(Widget child) {
      return Stack(
        fit: StackFit.expand,
        children: [
          child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 1,
            child: ColoredBox(
              key: const ValueKey('MediaControl.PlayerFrameInsetHighlight'),
              color: colors.wideInsetHighlight,
            ),
          ),
        ],
      );
    }

    if (colors.coverWashMode == MediaControlCoverWashMode.radial) {
      return withInsetHighlight(
        DecoratedBox(
          key: const ValueKey('MediaControl.PlayerFrameBackground'),
          decoration: BoxDecoration(
            color: colors.wideSurface,
            gradient: RadialGradient(
              center: colors.coverWashAlignment,
              radius: colors.coverWashRadius,
              colors: [coverWash, Colors.transparent],
            ),
          ),
          child: child,
        ),
      );
    }
    return withInsetHighlight(
      DecoratedBox(
        key: const ValueKey('MediaControl.PlayerFrameBackground'),
        decoration: BoxDecoration(color: colors.wideSurface),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [coverWash, Colors.transparent],
              stops: [0, colors.wideWashStop],
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors.wideHighlightGradient,
                stops: colors.wideHighlightStops,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _PlayerCompactTintedBackground extends StatelessWidget {
  const _PlayerCompactTintedBackground({
    required this.colors,
    required this.coverWash,
    required this.child,
  });

  final MediaControlThemeColors colors;
  final Color coverWash;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (colors.coverWashMode == MediaControlCoverWashMode.radial) {
      return Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            key: const ValueKey('MediaControl.PlayerFrameBackground'),
            decoration: BoxDecoration(
              color: colors.compactSurface,
              gradient: RadialGradient(
                center: colors.coverWashAlignment,
                radius: colors.coverWashRadius,
                colors: [coverWash, Colors.transparent],
              ),
            ),
            child: child,
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 1,
            child: ColoredBox(
              key: const ValueKey('MediaControl.PlayerFrameInsetHighlight'),
              color: colors.compactInsetHighlight,
            ),
          ),
        ],
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          key: const ValueKey('MediaControl.PlayerFrameBackground'),
          decoration: BoxDecoration(color: colors.compactSurface),
          child: DecoratedBox(
            key: const ValueKey('MediaControl.PlayerCompactBaseGradient'),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: colors.compactBaseGradient,
                stops: colors.compactBaseGradientStops,
              ),
            ),
            child: DecoratedBox(
              key: const ValueKey('MediaControl.PlayerCompactCoverGradient'),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [coverWash, colors.compactWashEnd],
                  stops: [0, colors.compactWashStop],
                ),
              ),
              child: child,
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 1,
          child: ColoredBox(
            key: const ValueKey('MediaControl.PlayerFrameInsetHighlight'),
            color: colors.compactInsetHighlight,
          ),
        ),
      ],
    );
  }
}
