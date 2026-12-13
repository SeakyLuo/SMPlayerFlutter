part of 'immersive_mode_queue.dart';

class _ImmersiveModeQueuePanelStyle {
  const _ImmersiveModeQueuePanelStyle({
    required this.color,
    required this.borderColor,
    required this.shadowColor,
    required this.isNight,
  });

  final Color color;
  final Color borderColor;
  final Color shadowColor;
  final bool isNight;

  static const day = _ImmersiveModeQueuePanelStyle(
    color: Color(0xd1ffffff),
    borderColor: Color(0xc2ccd5e0),
    shadowColor: Color(0x2e445870),
    isNight: false,
  );

  static const nightMode = _ImmersiveModeQueuePanelStyle(
    color: Color(0xdb12100e),
    borderColor: Color(0x2effffff),
    shadowColor: Color(0x61000000),
    isNight: true,
  );

  static _ImmersiveModeQueuePanelStyle forNight(bool night) {
    return switch (night) {
      true => _ImmersiveModeQueuePanelStyle.nightMode,
      false => day,
    };
  }

  Gradient gradientFor(Color coverColor) {
    return switch (isNight) {
      true => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x70775b20), Color(0x2e14120e), Colors.transparent],
        stops: [0, 0.38, 0.64],
      ),
      false => RadialGradient(
        center: const Alignment(-0.6, -0.56),
        radius: 0.84,
        colors: [coverColor.withValues(alpha: 0.24), Colors.transparent],
        stops: const [0, 1],
      ),
    };
  }
}

class ImmersiveModeQueuePopoverHost extends StatefulWidget {
  const ImmersiveModeQueuePopoverHost({
    super.key,
    required this.open,
    required this.fullScreen,
    required this.child,
  });

  final bool open;
  final bool fullScreen;
  final Widget child;

  @override
  State<ImmersiveModeQueuePopoverHost> createState() =>
      ImmersiveModeQueuePopoverHostState();
}

class ImmersiveModeQueuePopoverHostState
    extends State<ImmersiveModeQueuePopoverHost> {
  var _mountedForAnimation = false;
  var _visibleForAnimation = false;

  @override
  void initState() {
    super.initState();
    _mountedForAnimation = widget.open;
    _visibleForAnimation = widget.open;
  }

  @override
  void didUpdateWidget(ImmersiveModeQueuePopoverHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open && !_mountedForAnimation) {
      setState(() {
        _mountedForAnimation = true;
        _visibleForAnimation = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.open) {
          setState(() {
            _visibleForAnimation = true;
          });
        }
      });
      return;
    }
    if (widget.open != oldWidget.open) {
      setState(() {
        _visibleForAnimation = widget.open;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_mountedForAnimation) {
      return const SizedBox.shrink();
    }

    return IgnorePointer(
      ignoring: !widget.open,
      child: ExcludeSemantics(
        excluding: !widget.open,
        child: AnimatedOpacity(
          key: const ValueKey('ImmersiveMode.QueuePopoverOpacity'),
          duration: const Duration(milliseconds: 180),
          opacity: _visibleForAnimation ? 1 : 0,
          child: AnimatedSlide(
            key: const ValueKey('ImmersiveMode.QueuePopoverSlide'),
            duration: const Duration(milliseconds: 260),
            curve: const Cubic(0.22, 1, 0.36, 1),
            offset:
                _visibleForAnimation
                    ? Offset.zero
                    : widget.fullScreen
                    ? const Offset(0, 1)
                    : const Offset(1.08, 0),
            onEnd: () {
              if (!widget.open && mounted) {
                setState(() {
                  _mountedForAnimation = false;
                });
              }
            },
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class ImmersiveModeQueueHeaderActionButton extends StatelessWidget {
  const ImmersiveModeQueueHeaderActionButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return SmPlayerTextIconButton(
      tooltip: tooltip,
      label: tooltip,
      showLabel: false,
      active: active,
      activeMatchesHover: true,
      onPressed: onPressed,
      icon: icon,
      iconSize: 20,
    );
  }
}

class ImmersiveModeQueueCloseButton extends StatelessWidget {
  const ImmersiveModeQueueCloseButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });

  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ImmersiveModeQueueHeaderActionButton(
      key: const ValueKey('ImmersiveMode.QueueCloseButton'),
      tooltip: tooltip,
      icon: FluentIcons.dismiss_20_regular,
      onPressed: onPressed,
    );
  }
}

String displayImmersiveModeFolderName(String path) {
  final normalized = path.replaceAll('\\', '/');
  final index = normalized.lastIndexOf('/');
  return index >= 0 ? normalized.substring(index + 1) : normalized;
}

List<int> insertImmersiveModeQueueSongs(
  List<int> queueSongIds,
  int insertIndex,
  List<int> insertedSongIds,
) {
  final index =
      insertIndex < 0
          ? 0
          : insertIndex > queueSongIds.length
          ? queueSongIds.length
          : insertIndex;
  return [
    ...queueSongIds.take(index),
    ...insertedSongIds,
    ...queueSongIds.skip(index),
  ];
}

class ImmersiveModeQueueEmptyState extends StatelessWidget {
  const ImmersiveModeQueueEmptyState({
    super.key,
    required this.i18n,
    required this.loading,
    required this.onQuickPlay,
    required this.onRandomPlay,
  });

  final SmPlayerI18n i18n;
  final bool loading;
  final VoidCallback onQuickPlay;
  final VoidCallback onRandomPlay;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const SmPlayerLoadingState(compact: true);
    }
    final colors = ImmersiveModeThemeColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              i18n.t('nowPlaying.queueEmpty'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.text,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                SmPlayerTextIconButton(
                  key: const ValueKey(
                    'ImmersiveMode.QueueEmptyQuickPlayButton',
                  ),
                  label: i18n.t('nowPlaying.quickPlay'),
                  icon: FluentIcons.play_20_regular,
                  onPressed: onQuickPlay,
                  minWidth: 118,
                  height: 42,
                  horizontalPadding: 16,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  borderRadius: 10,
                ),
                SmPlayerTextIconButton(
                  key: const ValueKey(
                    'ImmersiveMode.QueueEmptyRandomPlayButton',
                  ),
                  label: i18n.t('nowPlaying.randomPlay'),
                  iconWidget: const ShuffleIcon(),
                  onPressed: onRandomPlay,
                  minWidth: 118,
                  height: 42,
                  horizontalPadding: 16,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  borderRadius: 10,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
