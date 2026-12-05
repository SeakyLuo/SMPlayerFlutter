part of 'media_control.dart';

typedef MediaControlQueueWheelItem =
    ({int queueIndex, MediaControlTrack track});

double _queueWheelFooterHeight(double height) =>
    min(SmPlayerShellMetrics.mobilePlayerHeight, height * 0.23);

class _QueueWheelDragRegion extends StatefulWidget {
  const _QueueWheelDragRegion({
    required this.items,
    required this.currentQueueIndex,
    required this.onSelect,
    required this.child,
  });

  final List<MediaControlQueueWheelItem> items;
  final int currentQueueIndex;
  final ValueChanged<MediaControlQueueWheelItem> onSelect;
  final Widget child;

  @override
  State<_QueueWheelDragRegion> createState() => _QueueWheelDragRegionState();
}

class _QueueWheelDragRegionState extends State<_QueueWheelDragRegion> {
  static const _dragPerTrack = 44.0;
  final _position = ValueNotifier<double>(0);
  final _cancelArmed = ValueNotifier<bool>(false);
  OverlayEntry? _overlay;
  LocalHistoryEntry? _history;
  bool _dragActive = false;
  bool _leftCancelArea = false;
  Rect _cancelArea = Rect.zero;

  @override
  void didUpdateWidget(covariant _QueueWheelDragRegion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_overlay != null &&
        (widget.currentQueueIndex != oldWidget.currentQueueIndex ||
            !listEquals(_itemKeys(widget.items), _itemKeys(oldWidget.items)))) {
      _closeWheel();
    }
  }

  List<(int, int?)> _itemKeys(List<MediaControlQueueWheelItem> items) => [
    for (final item in items) (item.queueIndex, item.track.id),
  ];

  int get _currentPosition => widget.items.indexWhere(
    (item) => item.queueIndex == widget.currentQueueIndex,
  );

  void _beginDrag(DragStartDetails details) {
    final root = Overlay.of(context, rootOverlay: true);
    final box = root.context.findRenderObject() as RenderBox;
    final size = box.size;
    _cancelArea = Rect.fromPoints(
      box.localToGlobal(
        Offset(0, size.height - _queueWheelFooterHeight(size.height)),
      ),
      box.localToGlobal(Offset(size.width, size.height)),
    );
    _leftCancelArea = !_cancelArea.contains(details.globalPosition);
    _dragActive = true;
  }

  void _openWheel(double direction) {
    final items = widget.items;
    final current = _currentPosition;
    final container = ProviderScope.containerOf(context, listen: false);
    _cancelArmed.value = false;
    _position.value = current.toDouble();
    _overlay = OverlayEntry(
      builder:
          (_) => Positioned.fill(
            child: UncontrolledProviderScope(
              container: container,
              child: _QueueWheelOverlay(
                items: items,
                position: _position,
                entryDirection: direction,
                current: current,
                cancelArmed: _cancelArmed,
                onCancel: _closeWheel,
              ),
            ),
          ),
    );
    Overlay.of(context, rootOverlay: true).insert(_overlay!);
    final route = ModalRoute.of(context);
    if (route != null) {
      _history = LocalHistoryEntry(onRemove: _closeWheel);
      route.addLocalHistoryEntry(_history!);
    }
  }

  void _dragWheel(DragUpdateDetails details) {
    if (!_dragActive) return;
    if (_overlay == null) {
      if (details.delta.dy == 0) return;
      _openWheel(details.delta.dy.sign);
    }
    final insideCancelArea = _cancelArea.contains(details.globalPosition);
    if (!insideCancelArea) _leftCancelArea = true;
    final wasArmed = _cancelArmed.value;
    _cancelArmed.value = _leftCancelArea && insideCancelArea;
    if (_cancelArmed.value && !wasArmed) {
      unawaited(HapticFeedback.selectionClick());
    }
    if (_cancelArmed.value) return;
    final previous = _position.value;
    final next = (previous - details.delta.dy / _dragPerTrack).clamp(
      0.0,
      widget.items.length - 1.0,
    );
    if (previous.round() != next.round()) {
      unawaited(HapticFeedback.selectionClick());
    }
    _position.value = next;
  }

  void _selectTrack(DragEndDetails details) {
    _dragActive = false;
    if (_overlay == null) return;
    final canceled =
        _leftCancelArea && _cancelArea.contains(details.globalPosition);
    final item = widget.items[_position.value.round()];
    _closeWheel();
    if (!canceled && item.queueIndex != widget.currentQueueIndex) {
      widget.onSelect(item);
    }
  }

  void _closeWheel() {
    _dragActive = false;
    final overlay = _overlay;
    _overlay = null;
    overlay?.remove();
    overlay?.dispose();
    final history = _history;
    _history = null;
    history?.remove();
  }

  @override
  void dispose() {
    _closeWheel();
    _position.dispose();
    _cancelArmed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = _mediaControlI18n(context);
    final current = _currentPosition;
    return Semantics(
      customSemanticsActions: {
        if (current > 0)
          CustomSemanticsAction(label: i18n.t('player.previous')):
              () => widget.onSelect(widget.items[current - 1]),
        if (current < widget.items.length - 1)
          CustomSemanticsAction(label: i18n.t('player.next')):
              () => widget.onSelect(widget.items[current + 1]),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        excludeFromSemantics: true,
        onVerticalDragStart: _beginDrag,
        onVerticalDragUpdate: _dragWheel,
        onVerticalDragEnd: _selectTrack,
        onVerticalDragCancel: _closeWheel,
        child: SizedBox(width: double.infinity, child: widget.child),
      ),
    );
  }
}

class _QueueWheelOverlay extends ConsumerWidget {
  const _QueueWheelOverlay({
    required this.items,
    required this.position,
    required this.entryDirection,
    required this.current,
    required this.cancelArmed,
    required this.onCancel,
  });

  final List<MediaControlQueueWheelItem> items;
  final ValueListenable<double> position;
  final double entryDirection;
  final int current;
  final ValueListenable<bool> cancelArmed;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final isPlaying = ref.watch(
      mediaControlControllerProvider.select(
        (controller) => controller.state.isPlaying,
      ),
    );
    return BlockSemantics(
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final footerHeight = _queueWheelFooterHeight(constraints.maxHeight);
            final wheelHeight = min(
              360.0,
              constraints.maxHeight - footerHeight,
            );
            final cardWidth = min(340.0, constraints.maxWidth * 0.74);
            return Stack(
              fit: StackFit.expand,
              children: [
                ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: ModalBarrier(
                      dismissible: false,
                      color: colors.surface.withValues(
                        alpha: dark ? 0.55 : 0.58,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 0,
                  bottom: footerHeight,
                  height: wheelHeight,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration:
                        MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 230),
                    curve: Curves.easeOutCubic,
                    builder:
                        (context, entrance, _) => Opacity(
                          opacity: entrance,
                          child: ValueListenableBuilder<double>(
                            valueListenable: position,
                            builder:
                                (context, value, _) => _buildWheel(
                                  value: value,
                                  visualPosition:
                                      value +
                                      entryDirection * (1 - entrance) * 1.15,
                                  step: min(66.0, wheelHeight / 4.9),
                                  width: cardWidth,
                                  showNowPlaying: isPlaying,
                                ),
                          ),
                        ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: footerHeight,
                  child: _QueueWheelCancelFooter(
                    armed: cancelArmed,
                    onCancel: onCancel,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildWheel({
    required double value,
    required double visualPosition,
    required double step,
    required double width,
    required bool showNowPlaying,
  }) {
    final selected = value.round();
    final center = visualPosition.round().clamp(0, items.length - 1);
    final visible = [
      for (
        var index = max(0, center - 2);
        index <= min(items.length - 1, center + 2);
        index++
      )
        index,
    ]..sort(
      (a, b) =>
          (b - visualPosition).abs().compareTo((a - visualPosition).abs()),
    );
    double badgeSpacing(double index) =>
        showNowPlaying ? (index - current + 1).clamp(0.0, 1.0) * 25 : 0;
    final centerSpacing = badgeSpacing(visualPosition);
    return Stack(
      alignment: Alignment.centerLeft,
      clipBehavior: Clip.none,
      children: [
        for (final index in visible)
          _positionCard(
            items[index],
            distance: index - visualPosition,
            step: step,
            width: width,
            selected: index == selected,
            showNowPlaying: showNowPlaying && index == current,
            verticalInset: badgeSpacing(index.toDouble()) - centerSpacing,
          ),
      ],
    );
  }

  Widget _positionCard(
    MediaControlQueueWheelItem item, {
    required double distance,
    required double step,
    required double width,
    required bool selected,
    required bool showNowPlaying,
    required double verticalInset,
  }) {
    final depth = distance.abs();
    final angle = distance * 0.3;
    return Transform.translate(
      key: ValueKey(item.queueIndex),
      offset: Offset(
        96 * (cos(angle) - 1),
        step * sin(angle) / sin(0.3) + verticalInset,
      ),
      child: Transform.rotate(
        angle: selected ? 0 : angle * 0.27,
        child: Transform.scale(
          scale: selected ? 1 : 0.94 - depth * 0.06,
          child: Opacity(
            opacity: selected ? 1 : 0.91 - depth * 0.11,
            child: SizedBox(
              width: width,
              child: _QueueWheelTrackCard(
                track: item.track,
                selected: selected,
                showNowPlaying: showNowPlaying,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QueueWheelCancelFooter extends StatelessWidget {
  const _QueueWheelCancelFooter({required this.armed, required this.onCancel});

  final ValueListenable<bool> armed;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final i18n = _mediaControlI18n(context);
    final label = i18n.t('player.cancelTrackChange');
    return Semantics(
      onDismiss: onCancel,
      child: ValueListenableBuilder<bool>(
        valueListenable: armed,
        builder: (context, active, _) {
          final accent = active ? colors.error : colors.primary;
          final foreground =
              active ? colors.onErrorContainer : colors.onPrimaryContainer;
          return AnimatedContainer(
            duration:
                MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 100),
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewPaddingOf(context).bottom,
            ),
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                accent.withValues(alpha: active ? 0.24 : 0.16),
                active ? colors.errorContainer : colors.surface,
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(18),
              ),
              border: Border.all(
                color: accent.withValues(alpha: active ? 0.65 : 0.27),
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  i18n.t('player.dragToCancel'),
                  style: TextStyle(
                    color: foreground.withValues(alpha: 0.8),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _QueueWheelTrackCard extends StatelessWidget {
  const _QueueWheelTrackCard({
    required this.track,
    required this.selected,
    required this.showNowPlaying,
  });

  final MediaControlTrack track;
  final bool selected;
  final bool showNowPlaying;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final card = Semantics(
      selected: selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            colors.primary.withValues(alpha: selected ? 0.055 : 0.035),
            colors.surface,
          ),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color:
                selected
                    ? colors.primary.withValues(alpha: 0.42)
                    : colors.outlineVariant.withValues(alpha: 0.65),
          ),
          boxShadow: [
            if (selected)
              BoxShadow(
                color: colors.shadow.withValues(alpha: 0.2),
                blurRadius: 24,
                offset: const Offset(0, 7),
              ),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: selected ? 10 : 8,
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: SizedBox.square(
                  dimension: 36,
                  child: _PlayerArtwork(
                    artworkPath: resolvePlayerArtworkPath(track, null),
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!showNowPlaying) return card;
    final label = _mediaControlI18n(context).t('common.nowPlaying');
    return Stack(
      clipBehavior: Clip.none,
      children: [
        card,
        Positioned(
          left: 8,
          top: -4,
          child: FractionalTranslation(
            translation: const Offset(0, -1),
            child: Semantics(
              label: label,
              excludeSemantics: true,
              child: SmPlayerTextIconButton(
                label: label,
                onPressed: null,
                tooltipEnabled: false,
                opacityWhenDisabled: 1,
                glassEnabled: false,
                height: 25,
                horizontalPadding: 8,
                iconSize: 13,
                iconGap: 4,
                fontSize: 11,
                icon: FluentIcons.headphones_20_regular,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
