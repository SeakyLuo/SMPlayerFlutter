part of 'mini_mode_surface.dart';

class _MiniModeToolbar extends StatelessWidget {
  const _MiniModeToolbar({
    required this.i18n,
    required this.activePanel,
    required this.onLyrics,
    required this.onQueue,
    required this.onMore,
    required this.moreOpen,
    required this.buttonHeight,
    required this.onExit,
  });

  final SmPlayerI18n i18n;
  final MiniModePanel? activePanel;
  final VoidCallback onLyrics;
  final VoidCallback onQueue;
  final ValueChanged<BuildContext> onMore;
  final bool moreOpen;
  final double buttonHeight;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    return SmPlayerGlass(
      shape: const LiquidOval(),
      brightness: Brightness.dark,
      settings: const LiquidGlassSettings(
        glassColor: Color(0x88414b57),
        blur: 18,
        chromaticAberration: 0,
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MiniModeToolbarAction(
              height: buttonHeight,
              tooltip: i18n.t('context.seeLyrics'),
              icon: FluentIcons.comment_text_20_regular,
              selected: activePanel == MiniModePanel.lyrics,
              onPressed: onLyrics,
            ),
            _MiniModeToolbarAction(
              height: buttonHeight,
              tooltip: i18n.t('nowPlaying.title'),
              icon: nowPlayingQueueIcon,
              selected: activePanel == MiniModePanel.queue,
              onPressed: onQueue,
            ),
            _MiniModeToolbarAction(
              key: const ValueKey('MiniMode.ExitButton'),
              height: buttonHeight,
              tooltip: i18n.t('player.exitMiniMode'),
              glyph: _MiniModeIcon(
                icon:
                    Theme.of(context).platform == TargetPlatform.macOS
                        ? _MiniModeIconName.expand
                        : _MiniModeIconName.arrowLeft,
                color: Colors.white,
                size: 18,
              ),
              onPressed: onExit,
            ),
            Builder(
              builder:
                  (anchor) => _MiniModeToolbarAction(
                    key: const ValueKey('MiniMode.MoreButton'),
                    height: buttonHeight,
                    tooltip: i18n.t('player.more'),
                    icon: FluentIcons.more_horizontal_20_regular,
                    selected: moreOpen,
                    onPressed: () => onMore(anchor),
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniModeToolbarAction extends StatelessWidget {
  const _MiniModeToolbarAction({
    super.key,
    required this.tooltip,
    required this.height,
    this.icon,
    this.glyph,
    this.selected = false,
    required this.onPressed,
  });

  final String tooltip;
  final double height;
  final IconData? icon;
  final Widget? glyph;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      style: IconButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor:
            selected ? Theme.of(context).colorScheme.primary : null,
        minimumSize: Size(32, height),
        fixedSize: Size(32, height),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.zero,
        iconSize: 18,
      ),
      onPressed: onPressed,
      icon: glyph ?? Icon(icon),
    );
  }
}
