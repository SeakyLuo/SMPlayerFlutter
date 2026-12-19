import 'package:flutter/material.dart';

class DesktopLyricsLineStack extends StatefulWidget {
  const DesktopLyricsLineStack({
    super.key,
    required this.current,
    required this.next,
    required this.songKey,
    required this.index,
    required this.progress,
    required this.playing,
    required this.fontSize,
    required this.lineBuilder,
  });
  final String current, next, songKey;
  final int index;
  final double progress, fontSize;
  final bool playing;
  final Widget Function(String text, double scale) lineBuilder;
  @override
  State<DesktopLyricsLineStack> createState() => _DesktopLyricsLineStackState();
}

class _DesktopLyricsLineStackState extends State<DesktopLyricsLineStack>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );
  String _outgoing = '';
  @override
  void didUpdateWidget(DesktopLyricsLineStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index || old.songKey != widget.songKey) {
      final delta = widget.progress - old.progress;
      final advance =
          old.index >= 0 &&
          widget.index == old.index + 1 &&
          old.songKey == widget.songKey &&
          delta >= 0 &&
          delta < 2 &&
          widget.playing &&
          !MediaQuery.disableAnimationsOf(context);
      _outgoing = old.current;
      if (advance) {
        _animation.forward(from: 0);
      } else {
        _animation.value = 1;
      }
    } else if (!widget.playing) {
      _animation.stop();
    } else if (_animation.value < 1 && !_animation.isAnimating) {
      _animation.forward();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _animation,
    builder: (context, _) {
      final t = Curves.easeInOut.transform(_animation.value);
      final height = widget.fontSize * 1.42;
      Widget line(String text, double row, double scale, double opacity) =>
          Positioned(
            top: height * row,
            left: 0,
            right: 0,
            height: height,
            child: Center(
              child: Opacity(
                opacity: opacity,
                child: widget.lineBuilder(text, scale),
              ),
            ),
          );
      return SizedBox(
        height: height * 2,
        child: ClipRect(
          child: Stack(
            children: [
              if (t < 1) line(_outgoing, -t, 1, 1 - t),
              line(
                widget.current,
                t < 1 ? 1 - t : 0,
                .72 + .28 * t,
                .55 + .45 * t,
              ),
              line(widget.next, t < 1 ? 2 - t : 1, .72, .55 * t),
            ],
          ),
        ),
      );
    },
  );
}
