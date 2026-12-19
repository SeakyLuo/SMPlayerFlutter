part of 'equalizer_dialog.dart';

String _db(int n) => '${n > 0 ? '+' : ''}$n';

class _EqualizerBank extends StatelessWidget {
  const _EqualizerBank(this.eq, this.height);
  final EqualizerController eq;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = PopupDialogColors.resolve(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final style = TextStyle(
      fontSize: 11,
      color: c.textMuted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors:
              dark
                  ? const [Color(0xff363a40), Color(0xff202328)]
                  : const [Color(0xfff9fbff), Color(0xffe3e8ef)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 12, 6, 12),
        child: Row(
          children: [
            SizedBox(
              width: 29,
              child: DefaultTextStyle(
                style: style,
                child: Column(
                  children: [
                    const Text('dB'),
                    SizedBox(
                      height: height,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 7),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [Text('+12'), Text('0'), Text('−12')],
                        ),
                      ),
                    ),
                    const Text('Hz'),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  for (final row in [0, 1, 2])
                    if (row == 1)
                      SizedBox(
                        height: height,
                        child: CustomPaint(
                          painter: _BankPainter(
                            eq.gains,
                            eq.enabled ? c.activeButtonText : c.textMuted,
                            dark,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final (i, hz)
                                  in equalizerFrequencies.indexed)
                                Expanded(
                                  child: _GainControl(
                                    eq,
                                    i + 1,
                                    i + 2,
                                    '$hz Hz',
                                  ),
                                ),
                            ],
                          ),
                        ),
                      )
                    else
                      Row(
                        children: [
                          for (final (i, hz) in equalizerFrequencies.indexed)
                            Expanded(
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    row == 0
                                        ? _db(eq.gains[i + 1])
                                        : hz >= 1000
                                        ? '${hz ~/ 1000}K'
                                        : '$hz',
                                    style: style.copyWith(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color:
                                          !eq.enabled ||
                                                  (row == 0 &&
                                                      eq.gains[i + 1] == 0)
                                              ? c.textMuted
                                              : row == 0
                                              ? c.activeButtonText
                                              : c.textStrong,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _DialRange {
  gain(-12, 12, 1, 'dB'),
  reverb(0, 100, 1, '%'),
  decay(200, 3000, 10, 'ms');

  const _DialRange(this.min, this.max, this.step, this.unit);
  final int min, max, step;
  final String unit;
  String display(int n) => switch (this) {
    gain => '${_db(n)} dB',
    reverb => '$n%',
    decay => '$n ms',
  };
}

class _GainControl extends StatefulWidget {
  const _GainControl(
    this.eq,
    this.start,
    this.end,
    this.label, {
    super.key,
    this.onMove,
  });
  final EqualizerController eq;
  final int start, end;
  final String label;
  final ValueChanged<int>? onMove;
  bool get dial => onMove != null;
  @override
  State<_GainControl> createState() => _GainControlState();
}

class _GainControlState extends State<_GainControl> {
  final editor = GlobalKey<_GainInputState>();
  bool editing = false;
  bool focused = false;
  bool dragging = false;
  late List<int> initial;
  double distance = 0;
  List<int> get bands => widget.eq.gains.sublist(widget.start, widget.end);
  _DialRange get range => switch (widget.start) {
    reverbIndex => _DialRange.reverb,
    decayIndex => _DialRange.decay,
    _ => _DialRange.gain,
  };
  int mean(List<int> values) =>
      (values.reduce((a, b) => a + b) / values.length).round();
  void shift(List<int> base, int delta) {
    widget.eq.adjust(widget.start, [
      for (final n in base) (n + delta).clamp(range.min, range.max),
    ]);
  }

  void edit() {
    setState(() => editing = true);
    Scrollable.ensureVisible(
      context,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
    Scrollable.ensureVisible(
      context,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    );
  }

  void enterGain(int target) {
    setState(() => editing = false);
    final base = bands;
    final delta = target - mean(base);
    if (delta == 0) return;
    final values = [
      for (final n in base) (n + delta).clamp(range.min, range.max),
    ];
    // Redistribute clipped gain across bands with headroom so the dial
    // reads the requested value even at the ends of its range.
    if (mean(values) != target) {
      var residual = target * values.length - values.reduce((a, b) => a + b);
      while (residual != 0) {
        for (var i = 0; i < values.length && residual != 0; i++) {
          final step = residual.sign;
          if (values[i] == step * 12) continue;
          values[i] += step;
          residual -= step;
        }
      }
    }
    widget.eq.adjust(widget.start, values);
  }

  void position(double y) {
    final height = context.size!.height;
    widget.eq.adjust(widget.start, [
      (12 - 24 * (y - 14) / (height - 28)).round().clamp(-12, 12),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = PopupDialogColors.resolve(context);
    final value = mean(bands);
    final accent = widget.eq.enabled ? c.activeButtonText : c.textMuted;
    void up() => shift(bands, range.step);
    void down() => shift(bands, -range.step);
    void reset() => widget.eq.adjust(
      widget.start,
      equalizerPresets['flat']!.sublist(widget.start, widget.end),
    );
    final label =
        widget.end - widget.start > 1
            ? '${widget.label}, ${equalizerFrequencies[widget.start - 1]}–${equalizerFrequencies[widget.end - 2]} Hz'
            : widget.label;
    return Semantics(
      label: label,
      value: range.display(value),
      excludeSemantics: !editing,
      onIncrease: up,
      onDecrease: down,
      child: CallbackShortcuts(
        bindings:
            editing
                ? {
                  const SingleActivator(LogicalKeyboardKey.arrowUp):
                      () => editor.currentState!.step(1),
                  const SingleActivator(LogicalKeyboardKey.arrowDown):
                      () => editor.currentState!.step(-1),
                  const SingleActivator(LogicalKeyboardKey.arrowLeft):
                      () => editor.currentState!.submit(-1),
                  const SingleActivator(LogicalKeyboardKey.arrowRight):
                      () => editor.currentState!.submit(1),
                }
                : {
                  const SingleActivator(LogicalKeyboardKey.arrowUp): up,
                  const SingleActivator(LogicalKeyboardKey.arrowDown): down,
                  const SingleActivator(LogicalKeyboardKey.home): reset,
                  if (widget.dial)
                    const SingleActivator(LogicalKeyboardKey.enter): edit,
                },
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.resizeUpDown,
          onShowFocusHighlight: (v) => setState(() => focused = v),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTap:
                editing
                    ? null
                    : widget.dial
                    ? edit
                    : reset,
            onTapUp: widget.dial ? null : (e) => position(e.localPosition.dy),
            onVerticalDragStart:
                editing
                    ? null
                    : (e) {
                      setState(() => dragging = true);
                      initial = bands;
                      distance = 0;
                      if (!widget.dial) position(e.localPosition.dy);
                    },
            onVerticalDragEnd:
                editing ? null : (_) => setState(() => dragging = false),
            onVerticalDragCancel:
                editing ? null : () => setState(() => dragging = false),
            onVerticalDragUpdate:
                editing
                    ? null
                    : (e) {
                      if (widget.dial) {
                        distance -= e.delta.dy;
                        shift(
                          initial,
                          ((distance *
                                          (range.max - range.min) /
                                          (120 * range.step))
                                      .round() *
                                  range.step)
                              .clamp(
                                range.min - mean(initial),
                                range.max - mean(initial),
                              ),
                        );
                      } else {
                        position(e.localPosition.dy);
                      }
                    },
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: focused ? Border.all(color: accent) : null,
              ),
              child:
                  widget.dial
                      ? Column(
                        children: [
                          SizedBox(
                            height: 21,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                widget.label,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: c.textStrong,
                                ),
                              ),
                            ),
                          ),
                          TextFieldTapRegion(
                            groupId: editor,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap:
                                  editing
                                      ? () => editor.currentState!.submit()
                                      : null,
                              child: SizedBox(
                                height: 70,
                                width: 70,
                                child: CustomPaint(
                                  painter: _DialPainter(
                                    value,
                                    range,
                                    accent,
                                    Theme.of(context).brightness ==
                                        Brightness.dark,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            height: 32,
                            child: Center(
                              child:
                                  editing
                                      ? _GainInput(
                                        key: editor,
                                        group: editor,
                                        value: value,
                                        range: range,
                                        onSubmit: enterGain,
                                        onMove: widget.onMove!,
                                        onCancel:
                                            () =>
                                                setState(() => editing = false),
                                      )
                                      : FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          range.display(value),
                                          style: TextStyle(
                                            color: accent,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                            ),
                          ),
                        ],
                      )
                      : LayoutBuilder(
                        builder: (context, box) {
                          if (!dragging) return const SizedBox.expand();
                          final y =
                              box.maxHeight / 2 -
                              value * (box.maxHeight / 2 - 14) / 12;
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                top: y - 11,
                                left: box.maxWidth / 2 - 11,
                                child: Container(
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: accent, width: 2),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: y < 40 ? y + 14 : y - 39,
                                left:
                                    widget.start == 10
                                        ? box.maxWidth - 58
                                        : box.maxWidth / 2 - 29,
                                width: 58,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: c.accent,
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      range.display(value),
                                      textAlign: TextAlign.center,
                                      textScaler: TextScaler.noScaling,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
            ),
          ),
        ),
      ),
    );
  }
}

void _disc(Canvas canvas, Offset center, double radius, {bool dark = false}) {
  final bounds = Rect.fromCircle(center: center, radius: radius);
  canvas.drawCircle(
    center.translate(0, 2),
    radius,
    Paint()
      ..color = const Color(0x66000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
  );
  canvas.drawCircle(
    center,
    radius,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors:
            dark
                ? const [Color(0xff71767d), Color(0xff31353b)]
                : const [Colors.white, Color(0xffb6c5d6)],
      ).createShader(bounds),
  );
  canvas.drawCircle(
    center,
    radius - 0.5,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.32),
  );
}

Path _gainPath(List<Offset> points) {
  final w = points[1].dx - points.first.dx;
  final path = Path()..moveTo(points.first.dx, points.first.dy);
  for (int i = 1; i < points.length; i++) {
    final a = points[i - 1], b = points[i];
    path.cubicTo(a.dx + w * .4, a.dy, b.dx - w * .4, b.dy, b.dx, b.dy);
  }
  return path;
}

class _BankPainter extends CustomPainter {
  const _BankPainter(this.gains, this.color, this.dark);
  final List<int> gains;
  final Color color;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / 10;
    final middle = size.height / 2;
    final range = middle - 14;
    final line = Paint()..strokeCap = StrokeCap.round;
    for (int i = -4; i <= 4; i++) {
      final y = middle + range * i / 4;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        line
          ..strokeWidth = 0.8
          ..color = (dark ? Colors.white : Colors.black).withValues(
            alpha: i == 0 ? 0.32 : 0.08,
          ),
      );
    }
    final points = <Offset>[];
    for (int i = 0; i < 10; i++) {
      final x = (i + .5) * w;
      final top = Offset(x, 14), bottom = Offset(x, size.height - 14);
      canvas.drawLine(
        top,
        bottom.translate(0, 1),
        line
          ..strokeWidth = 5
          ..color = Colors.white.withValues(alpha: 0.22),
      );
      canvas.drawLine(
        top,
        bottom,
        line
          ..strokeWidth = 4
          ..color = dark ? const Color(0xff171a1e) : const Color(0xffbec8d3),
      );
      points.add(Offset(x, middle - gains[i + 1] * range / 12));
    }
    final path = _gainPath(points);
    canvas.drawPath(
      Path.from(path)
        ..lineTo(points.last.dx, middle)
        ..lineTo(points.first.dx, middle)
        ..close(),
      Paint()..color = color.withValues(alpha: 0.14),
    );
    canvas.drawPath(
      path,
      line
        ..style = PaintingStyle.stroke
        ..color = color.withValues(alpha: .72)
        ..strokeWidth = 1.6,
    );
    for (final p in points) {
      _disc(canvas, p, math.min(8, w * .33));
      canvas.drawCircle(p, 2.5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_BankPainter old) =>
      old.gains != gains || old.color != color || old.dark != dark;
}

class _DialPainter extends CustomPainter {
  const _DialPainter(this.value, this.range, this.color, this.dark);
  final _DialRange range;
  final int value;
  final Color color;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final origin = range == _DialRange.gain ? -math.pi / 2 : -math.pi * 1.25;
    final angle =
        math.pi * (-1.25 + 1.5 * (value - range.min) / (range.max - range.min));
    final arc = Rect.fromCircle(center: center, radius: radius * .83);
    final line =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2.5;
    canvas.drawArc(
      arc,
      math.pi * .75,
      math.pi * 1.5,
      false,
      line..color = dark ? Colors.white24 : Colors.black12,
    );
    canvas.drawArc(arc, origin, angle - origin, false, line..color = color);
    _disc(canvas, center, radius * .69, dark: dark);
    canvas.drawLine(
      center + Offset.fromDirection(angle, radius * .31),
      center + Offset.fromDirection(angle, radius * .55),
      line..color = dark ? Colors.white : const Color(0xff354250),
    );
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.range != range ||
      old.value != value ||
      old.color != color ||
      old.dark != dark;
}

class _GainInput extends StatefulWidget {
  const _GainInput({
    required super.key,
    required this.group,
    required this.range,
    required this.value,
    required this.onSubmit,
    required this.onMove,
    required this.onCancel,
  });
  final Object group;
  final _DialRange range;
  final int value;
  final ValueChanged<int> onSubmit;
  final ValueChanged<int> onMove;
  final VoidCallback onCancel;
  @override
  State<_GainInput> createState() => _GainInputState();
}

class _GainInputState extends State<_GainInput> {
  late final controller = TextEditingController(text: widget.value.toString());
  final focus = FocusNode();
  @override
  void initState() {
    super.initState();
    selectAll();
    // Let the previous field detach before requesting focus in an earlier row.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focus.requestFocus();
    });
  }

  void selectAll() {
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );
  }

  @override
  void dispose() {
    focus.dispose();
    controller.dispose();
    super.dispose();
  }

  int? readValue() {
    final n = int.tryParse(controller.text.trim(), radix: 10);
    if (n == null || n < widget.range.min || n > widget.range.max) {
      showAppNotification(
        context: context,
        message: context.smPlayerI18n.t('eq.range', {
          'min': widget.range.min.toString(),
          'max': widget.range.max.toString(),
        }),
      );
      selectAll();
      focus.requestFocus();
      return null;
    }
    return n;
  }

  void step(int direction) {
    final n = readValue();
    if (n == null) return;
    final range = widget.range;
    final next = (n + direction * range.step).clamp(range.min, range.max);
    controller.text = next.toString();
    selectAll();
  }

  void submit([int direction = 0]) {
    final n = readValue();
    if (n == null) return;
    widget.onSubmit(n);
    if (direction != 0) widget.onMove(direction);
  }

  @override
  Widget build(BuildContext context) {
    final c = PopupDialogColors.resolve(context);
    return SizedBox(
      width: 80,
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            widget.onCancel();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        onFocusChange: (focused) {
          if (!focused && mounted) widget.onCancel();
        },
        child: TextField(
          groupId: widget.group,
          focusNode: focus,
          controller: controller,
          keyboardType:
              Platform.isIOS
                  ? TextInputType.text
                  : const TextInputType.numberWithOptions(signed: true),
          textInputAction: TextInputAction.done,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: c.textStrong,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            isDense: true,
            suffixText: widget.range.unit,
            suffixStyle: TextStyle(color: c.textMuted, fontSize: 12),
            contentPadding: const EdgeInsets.symmetric(
              vertical: 5,
              horizontal: 5,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(7)),
          ),
          onEditingComplete: () {},
          onSubmitted: (_) => submit(),
          onTapOutside: (_) => widget.onCancel(),
        ),
      ),
    );
  }
}
