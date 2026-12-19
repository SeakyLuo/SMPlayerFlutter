part of 'equalizer_dialog.dart';

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(
    this.title,
    this.action,
    this.icon,
    this.onPressed, {
    this.open,
  });
  final ValueChanged<BuildContext>? open;
  final String title, action;
  final IconData icon;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final c = PopupDialogColors.resolve(context);
    final actionStyle = TextButton.styleFrom(
      minimumSize: const Size(44, 36),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: EdgeInsets.zero,
      overlayColor: Colors.transparent,
    ).copyWith(
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused) ||
                    states.contains(WidgetState.pressed)
                ? c.activeButtonText
                : c.textStrong,
      ),
    );
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child:
                open == null
                    ? Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: c.textStrong,
                      ),
                    )
                    : Builder(
                      builder:
                          (anchor) => TextButton(
                            onPressed: () => open!(anchor),
                            style: actionStyle.copyWith(
                              alignment: Alignment.centerLeft,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    title,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                const Icon(
                                  FluentIcons.chevron_down_16_regular,
                                  size: 16,
                                ),
                              ],
                            ),
                          ),
                    ),
          ),
        ),
        TextButton(
          onPressed: onPressed,
          style: actionStyle.copyWith(alignment: Alignment.centerRight),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 6),
              Text(action),
            ],
          ),
        ),
      ],
    );
  }
}

class _PresetStrip extends StatefulWidget {
  const _PresetStrip(this.eq);
  final EqualizerController eq;
  @override
  State<_PresetStrip> createState() => _PresetStripState();
}

class _PresetStripState extends State<_PresetStrip> {
  final scroll = ScrollController();
  (int, double)? last;
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final eq = widget.eq;
    final i18n = context.smPlayerI18n;
    final keys = [
      'manual',
      for (final name in eq.saved.keys) 'user:$name',
      ...equalizerPresets.keys,
    ];
    return SizedBox(
      height: 76,
      child: LayoutBuilder(
        builder: (context, box) {
          final count = (box.maxWidth / 94).floor().clamp(2, 6);
          final extent = box.maxWidth / (count + 0.32);
          final index = keys.indexOf(eq.preset);
          if (last != (index, extent)) {
            last = (index, extent);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!scroll.hasClients) return;
              final start = index * extent;
              final end = start + extent - box.maxWidth;
              if (start < scroll.offset || end > scroll.offset + 0.1) {
                scroll.animateTo(
                  (start < scroll.offset ? start : end).clamp(
                    0,
                    scroll.position.maxScrollExtent,
                  ),
                  duration: const Duration(milliseconds: 190),
                  curve: Curves.easeOut,
                );
              }
            });
          }
          return ListView.builder(
            controller: scroll,
            scrollDirection: Axis.horizontal,
            itemExtent: extent,
            itemCount: keys.length,
            itemBuilder: (context, i) {
              final key = keys[i];
              final label =
                  key.startsWith('user:')
                      ? key.substring(5)
                      : i18n.t('eq.$key');
              return Padding(
                padding: const EdgeInsets.only(right: 7),
                child: _PresetCard(
                  label,
                  eq.curveFor(key),
                  key == eq.preset,
                  () => eq.select(key),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _PresetCard extends StatelessWidget {
  const _PresetCard(
    this.label,
    this.gains,
    this.selected,
    this.onTap, {
    this.actions,
  });
  final Widget? actions;
  final String label;
  final List<int> gains;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = PopupDialogColors.resolve(context);
    final color = selected ? c.activeButtonText : c.textMuted;
    final radius = BorderRadius.circular(11);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? c.activeButtonSurface : c.buttonSurface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? color : c.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Tooltip(
            triggerMode: actions == null ? null : TooltipTriggerMode.manual,
            message: label,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding:
                        actions == null
                            ? const EdgeInsets.fromLTRB(9, 13, 9, 8)
                            : const EdgeInsets.fromLTRB(7, 38, 7, 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(double.infinity, 26),
                          painter: _MiniCurve(gains, color, shaded: true),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected ? color : c.textStrong,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (actions != null)
                  Positioned(top: 1, right: 2, child: actions!),
                if (selected)
                  Positioned(
                    top: 4,
                    left: 5,
                    child: Icon(
                      FluentIcons.checkmark_circle_16_filled,
                      size: 15,
                      color: color,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniCurve extends CustomPainter {
  const _MiniCurve(this.gains, this.color, {this.shaded = false});
  final bool shaded;
  final List<int> gains;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final points = [
      for (int i = 1; i <= 10; i++)
        Offset((i - 1) * size.width / 9, size.height * (.5 - gains[i] / 26)),
    ];
    final curve = _gainPath(points);
    if (shaded) {
      final fill =
          Path.from(curve)
            ..lineTo(size.width, size.height)
            ..lineTo(0, size.height)
            ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.24), color.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      );
    }
    canvas.drawPath(
      curve,
      Paint()
        ..color = color
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_MiniCurve old) =>
      old.gains != gains || old.color != color || old.shaded != shaded;
}

bool _validPresetName(
  EqualizerController eq,
  SmPlayerI18n i18n,
  String name, {
  String? old,
}) {
  final names = [
    i18n.t('eq.manual'),
    for (final key in equalizerPresets.keys) i18n.t('eq.$key'),
    ...eq.saved.keys.where((key) => key != old),
  ];
  return name.isNotEmpty &&
      !names.any((n) => n.toLowerCase() == name.toLowerCase());
}

class _PresetManager extends StatelessWidget {
  const _PresetManager(
    this.eq, {
    required this.rename,
    required this.delete,
    required this.create,
  });
  final EqualizerController eq;
  final ValueChanged<String> rename, delete;
  final VoidCallback create;

  Widget savedCard(BuildContext context, String name, int index, double width) {
    final key = 'user:$name';
    final touch = Platform.isAndroid || Platform.isIOS;
    final c = PopupDialogColors.resolve(context);
    final i18n = context.smPlayerI18n;
    const height = 116.0;
    Widget button(
      String label,
      IconData icon,
      Color color,
      VoidCallback callback,
    ) => IconButton(
      tooltip: i18n.t(label),
      onPressed: callback,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      icon: Icon(icon, size: 18, color: color),
    );
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(
          'playlists.rename',
          FluentIcons.edit_20_regular,
          c.textStrong,
          () => rename(name),
        ),
        button(
          'common.delete',
          FluentIcons.delete_20_regular,
          c.destructive,
          () => delete(name),
        ),
      ],
    );
    final card = _PresetCard(
      name,
      eq.curveFor(key),
      eq.preset == key,
      () => Navigator.pop(context, key),
      actions: controls,
    );
    Widget draggable() {
      if (eq.saved.length == 1) return card;
      final feedback = SizedBox(
        width: width,
        height: height,
        child: _PresetCard(name, eq.curveFor(key), eq.preset == key, () {}),
      );
      final placeholder = Opacity(opacity: 0.3, child: card);
      return touch
          ? LongPressDraggable<int>(
            data: index,
            feedback: feedback,
            childWhenDragging: placeholder,
            child: card,
          )
          : Draggable<int>(
            data: index,
            feedback: feedback,
            childWhenDragging: placeholder,
            child: card,
          );
    }

    return SizedBox(
      key: ValueKey(name),
      width: width,
      height: height,
      child: DragTarget<int>(
        onWillAcceptWithDetails: (details) => details.data != index,
        onAcceptWithDetails:
            (details) => eq.reorderPresets(details.data, index),
        builder:
            (context, candidates, _) => DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                border:
                    candidates.isEmpty
                        ? null
                        : Border.all(color: c.activeButtonText, width: 2),
              ),
              child: draggable(),
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final c = PopupDialogColors.resolve(context);
    final title = i18n.t('eq.effects');
    return PopupDialog(
      navLabel: title,
      navChildren: [Expanded(child: PopupDialogTitle(title))],
      width: 540,
      height: 430,
      onClose: () => Navigator.pop(context),
      child: Material(
        type: MaterialType.transparency,
        child: ListenableBuilder(
          listenable: eq,
          builder: (context, _) {
            final entries = eq.saved.entries.toList();
            Widget heading(String key) => Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Text(
                i18n.t(key),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: c.textStrong,
                ),
              ),
            );
            return LayoutBuilder(
              builder: (context, box) {
                const gap = 8.0;
                final available = box.maxWidth - 32;
                final columns =
                    available >= 390
                        ? 3
                        : available >= 258
                        ? 2
                        : 1;
                final width = (available - gap * (columns - 1)) / columns;
                return ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  children: [
                    heading('eq.mine'),
                    if (entries.isEmpty)
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              i18n.t('eq.empty'),
                              style: TextStyle(color: c.textMuted),
                            ),
                            const SizedBox(height: 12),
                            PopupDialogActionButton(
                              label: i18n.t('eq.saveAs'),
                              icon: FluentIcons.save_20_regular,
                              primary: true,
                              onPressed: create,
                            ),
                          ],
                        ),
                      ),
                    if (entries.isNotEmpty)
                      Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final entry in entries.indexed)
                            savedCard(context, entry.$2.key, entry.$1, width),
                        ],
                      ),
                    const SizedBox(height: 12),
                    heading('eq.builtIn'),
                    Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final key in equalizerPresets.keys)
                          SizedBox(
                            width: width,
                            height: 82,
                            child: _PresetCard(
                              i18n.t('eq.$key'),
                              eq.curveFor(key),
                              eq.preset == key,
                              () => Navigator.pop(context, key),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
