part of 'mini_mode_surface.dart';

class _MiniModeTrackCopy extends StatelessWidget {
  const _MiniModeTrackCopy({
    required this.title,
    required this.artist,
    required this.lyricLine,
  });

  final String title;
  final String artist;
  final String? lyricLine;

  @override
  Widget build(BuildContext context) {
    final lyricLine = this.lyricLine;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Color(0xd1ffffff),
            fontSize: 13,
            fontWeight: FontWeight.w500,
            height: 1.2,
          ),
        ),
        if (lyricLine != null) ...[
          const SizedBox(height: 3),
          SizedBox(
            height: 17,
            width: double.infinity,
            child: _MiniModeLyricText(lyricLine),
          ),
        ],
      ],
    );
  }
}

class _MiniModeLyricsStrip extends StatelessWidget {
  const _MiniModeLyricsStrip({required this.lyricLine});

  final String lyricLine;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0x9e000000), Color(0x61000000), Color(0x00000000)],
          stops: [0, 0.48, 1],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 22, 14, 11),
        child: Align(
          alignment: Alignment.bottomLeft,
          child: _MiniModeLyricText(lyricLine),
        ),
      ),
    );
  }
}

class _MiniModeLyricText extends StatefulWidget {
  const _MiniModeLyricText(this.text);

  final String text;

  @override
  State<_MiniModeLyricText> createState() => _MiniModeLyricTextState();
}

class _MiniModeLyricTextState extends State<_MiniModeLyricText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  String? _measuredText;
  double? _measuredScaledFontSize;
  TextDirection? _measuredDirection;
  double _measuredTextWidth = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      animationBehavior: AnimationBehavior.preserve,
    );
  }

  @override
  void didUpdateWidget(covariant _MiniModeLyricText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      color: Color(0xefffffff),
      fontSize: 13,
      fontWeight: FontWeight.w600,
      height: 17 / 13,
      shadows: [
        Shadow(offset: Offset(0, 1), blurRadius: 5, color: Color(0xb8000000)),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final textDirection = Directionality.of(context);
        final textScaler = MediaQuery.textScalerOf(context);
        final textWidth = _textWidth(style, textDirection, textScaler);
        final overflowDistance = max(0.0, textWidth - constraints.maxWidth);
        if (overflowDistance == 0) {
          _controller.stop();
          return Text(
            widget.text,
            key: ValueKey(widget.text),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: style,
          );
        }

        _controller.duration = Duration(
          seconds: min(8, max(3, (overflowDistance / 44).round() + 2)),
        );

        if (!_controller.isAnimating) {
          _controller.forward();
        }
        return ClipRect(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final progress = _controller.value;
              final scrollProgress =
                  progress <= 0.16
                      ? 0.0
                      : progress >= 0.84
                      ? 1.0
                      : Curves.easeInOut.transform((progress - 0.16) / 0.68);
              return Transform.translate(
                offset: Offset(-overflowDistance * scrollProgress, 0),
                child: child,
              );
            },
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: SizedBox(
                width: textWidth,
                child: Text(
                  widget.text,
                  key: ValueKey(widget.text),
                  maxLines: 1,
                  overflow: TextOverflow.visible,
                  textAlign: TextAlign.left,
                  style: style,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  double _textWidth(
    TextStyle style,
    TextDirection textDirection,
    TextScaler textScaler,
  ) {
    final scaledFontSize = textScaler.scale(style.fontSize!);
    if (_measuredText == widget.text &&
        _measuredScaledFontSize == scaledFontSize &&
        _measuredDirection == textDirection) {
      return _measuredTextWidth;
    }

    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: style),
      maxLines: 1,
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout();
    _measuredText = widget.text;
    _measuredScaledFontSize = scaledFontSize;
    _measuredDirection = textDirection;
    _measuredTextWidth = painter.width;
    return _measuredTextWidth;
  }
}

class _MiniModeProgressSlider extends StatefulWidget {
  const _MiniModeProgressSlider({
    required this.value,
    required this.max,
    required this.disabled,
    required this.onBeginSeek,
    required this.onChanged,
    required this.onEndSeek,
  });

  final double value;
  final double max;
  final bool disabled;
  final VoidCallback onBeginSeek;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onEndSeek;

  @override
  State<_MiniModeProgressSlider> createState() =>
      _MiniModeProgressSliderState();
}

class _MiniModeProgressSliderState extends State<_MiniModeProgressSlider> {
  var _hovered = false;
  var _focused = false;
  var _dragging = false;

  @override
  Widget build(BuildContext context) {
    final showThumb = _hovered || _focused || _dragging;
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
      child: Focus(
        onFocusChange: (focused) {
          setState(() {
            _focused = focused;
          });
        },
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 2,
            // Showing the thumb must not move the track endpoints.
            trackShape: const MediaControlProgressTrackShape(),
            thumbShape: RoundSliderThumbShape(
              enabledThumbRadius: showThumb ? 5 : 0,
              disabledThumbRadius: 0,
            ),
            overlayShape: SliderComponentShape.noOverlay,
            activeTrackColor: Colors.white.withValues(alpha: 0.96),
            inactiveTrackColor: Colors.white.withValues(alpha: 0.32),
            thumbColor: Colors.white,
          ),
          child: Transform.translate(
            offset: const Offset(0, -3),
            child: Slider(
              key: const ValueKey('MiniMode.ProgressSlider'),
              min: 0,
              max: widget.max,
              value: widget.value,
              onChangeStart:
                  widget.disabled
                      ? null
                      : (_) {
                        setState(() {
                          _dragging = true;
                        });
                        widget.onBeginSeek();
                      },
              onChanged: widget.disabled ? null : widget.onChanged,
              onChangeEnd:
                  widget.disabled
                      ? null
                      : (value) {
                        widget.onEndSeek(value);
                        setState(() {
                          _dragging = false;
                        });
                      },
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniModeVolumePopover extends StatelessWidget {
  const _MiniModeVolumePopover({
    required this.value,
    required this.disabled,
    required this.onChange,
  });

  final int value;
  final bool disabled;
  final ValueChanged<int> onChange;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xf5222222),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.42),
            offset: const Offset(0, 16),
            blurRadius: 36,
          ),
        ],
      ),
      child: SizedBox(
        width: 48,
        height: 116,
        child: Center(
          child: VolumeSlider(
            key: const ValueKey('MiniMode.VolumeSlider'),
            value: value,
            disabled: disabled,
            onChange: onChange,
            orientation: VolumeSliderOrientation.vertical,
            verticalHeight: 116,
            verticalTrackLength: 96,
            trackHeight: 2,
            thumbRadius: 6,
            overlayRadius: 8,
            verticalTooltipSide: VolumeSliderVerticalTooltipSide.left,
            activeTrackColor: Colors.white.withValues(alpha: 0.96),
            inactiveTrackColor: Colors.white.withValues(alpha: 0.32),
            thumbColor: Colors.white,
            overlayColor: Colors.white.withValues(alpha: 0.18),
            tooltipBackgroundColor: const Color(0xf5222222),
            tooltipForegroundColor: Colors.white,
            tooltipBorderColor: const Color(0x2effffff),
            tooltipShadow: const BoxShadow(
              color: Color(0x57000000),
              offset: Offset(0, 8),
              blurRadius: 18,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniModeArtwork extends StatelessWidget {
  const _MiniModeArtwork({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: SongArtwork(
        artworkPath: path,
        fallback: const DefaultAlbumArtwork(logoOpacity: 0.9),
      ),
    );
  }
}

void _showMiniModePlaybackModeMenu(
  BuildContext context, {
  required SmPlayerI18n i18n,
  required PlaybackMode mode,
  required VoidCallback onToggleShuffle,
  required VoidCallback onToggleRepeat,
  required VoidCallback onToggleRepeatOne,
}) {
  showMenuFlyout(
    context,
    anchorPlacement: MenuFlyoutAnchorPlacement.above,
    avoidPlayerBar: false,
    items: buildPlaybackModeMenuFlyoutItems(
      i18n: i18n,
      mode: mode,
      onToggleShuffle: onToggleShuffle,
      onToggleRepeat: onToggleRepeat,
      onToggleRepeatOne: onToggleRepeatOne,
    ),
  );
}
