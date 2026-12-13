part of 'now_playing_gallery_stage.dart';

const _removalTint = Color(0xff681327);
const _removalFade = Duration(milliseconds: 170);

// Only crossing the removal threshold changes the tint and icon animations.
// The painter listens directly to drag progress between crossings.
class _RemovalThreshold extends StatefulWidget {
  const _RemovalThreshold({
    required this.offset,
    required this.threshold,
    required this.builder,
  });

  final Animation<double> offset;
  final double threshold;
  final Widget Function(BuildContext, bool) builder;

  @override
  State<_RemovalThreshold> createState() => _RemovalThresholdState();
}

class _RemovalThresholdState extends State<_RemovalThreshold> {
  bool get _ready => -widget.offset.value >= widget.threshold;
  late bool _lastReady;

  @override
  void initState() {
    super.initState();
    _lastReady = _ready;
    widget.offset.addListener(_changed);
  }

  @override
  void didUpdateWidget(_RemovalThreshold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offset != widget.offset) {
      oldWidget.offset.removeListener(_changed);
      widget.offset.addListener(_changed);
    }
    _lastReady = _ready;
  }

  void _changed() {
    if (_ready != _lastReady) setState(() => _lastReady = _ready);
  }

  @override
  void dispose() {
    widget.offset.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _lastReady);
}

Widget _removalSpineTint(Animation<double> offset, double threshold) {
  return _RemovalThreshold(
    offset: offset,
    threshold: threshold,
    builder:
        (context, ready) => AnimatedContainer(
          duration:
              MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : _removalFade,
          curve: Curves.easeOutCubic,
          color: _removalTint.withValues(alpha: ready ? 0.82 : 0),
        ),
  );
}

class _GalleryRemovalFeedback extends StatelessWidget {
  const _GalleryRemovalFeedback({
    required this.outline,
    required this.center,
    required this.iconSize,
    required this.fillFace,
    required this.offset,
    required this.threshold,
  });

  final Path outline;
  final Offset center;
  final double iconSize;
  final bool fillFace;
  final Animation<double> offset;
  final double threshold;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final metric = outline.computeMetrics().first;
    return _RemovalThreshold(
      offset: offset,
      threshold: threshold,
      builder: (context, ready) {
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: ready ? 1 : 0),
          duration: reduceMotion ? Duration.zero : _removalFade,
          curve: Curves.easeOutCubic,
          builder:
              (context, reveal, _) => TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.48, end: ready ? 1 : 0.48),
                duration:
                    reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 340),
                curve: const ElasticOutCurve(0.48),
                builder:
                    (context, scale, _) => CustomPaint(
                      painter: _GalleryRemovalOutline(
                        outline: outline,
                        metric: metric,
                        center: center,
                        iconSize: iconSize * scale,
                        fillFace: fillFace,
                        offset: offset,
                        threshold: threshold,
                        reveal: reveal,
                      ),
                    ),
              ),
        );
      },
    );
  }
}

class _GalleryRemovalOutline extends CustomPainter {
  _GalleryRemovalOutline({
    required this.outline,
    required this.center,
    required this.iconSize,
    required this.fillFace,
    required this.metric,
    required this.offset,
    required this.threshold,
    required this.reveal,
  }) : super(repaint: offset);

  final Path outline;
  final Offset center;
  final double iconSize;
  final bool fillFace;
  final PathMetric metric;
  final Animation<double> offset;
  final double threshold;
  final double reveal;

  @override
  void paint(Canvas canvas, Size size) {
    final progress = (-offset.value / threshold).clamp(0.0, 1.0);
    if (progress == 0 && reveal == 0) return;
    final stroke =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round;
    if (fillFace && reveal > 0) {
      canvas.drawPath(
        outline,
        Paint()..color = _removalTint.withValues(alpha: 0.58 * reveal),
      );
    }
    if (progress > 0) {
      canvas.drawPath(outline, stroke..color = const Color(0x66421c23));
      canvas.drawPath(
        progress == 1
            ? outline
            : metric.extractPath(0, metric.length * progress),
        stroke..color = const Color(0xffff4756),
      );
    }
    if (reveal == 0) return;
    final radius = iconSize / 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = const Color(0xffff302f).withValues(alpha: reveal),
    );
    canvas.drawLine(
      center - Offset(radius * 0.5, 0),
      center + Offset(radius * 0.5, 0),
      stroke
        ..strokeWidth = radius * 0.20
        ..color = Colors.white.withValues(alpha: reveal),
    );
  }

  @override
  bool shouldRepaint(_GalleryRemovalOutline old) =>
      old.outline != outline ||
      old.offset != offset ||
      old.threshold != threshold ||
      old.reveal != reveal ||
      old.center != center ||
      old.fillFace != fillFace ||
      old.iconSize != iconSize;
}
