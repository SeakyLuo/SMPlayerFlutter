part of 'shell_workspace.dart';

class _WorkspaceNavigationAppBar extends StatelessWidget {
  const _WorkspaceNavigationAppBar({
    required this.headeredPlaylistAppBar,
    required this.title,
    required this.titleTooltip,
    required this.navigationMenuLabel,
    required this.onNavigationMenuPressed,
    required this.onGoBack,
    required this.titleContent,
    required this.actions,
    required this.bottomContent,
    required this.bottomPadding,
    required this.topInset,
    this.floating = false,
  });

  final HeaderedPlaylistAppBarPortalEntry? headeredPlaylistAppBar;
  final String title;
  final String? titleTooltip;
  final String navigationMenuLabel;
  final VoidCallback? onNavigationMenuPressed;
  final VoidCallback? onGoBack;
  final Widget? titleContent;
  final Widget? actions;
  final Widget? bottomContent;
  final double bottomPadding;
  final double topInset;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final shellColors = ShellThemeColors.of(context);
    final navigationColors = MainNavigationViewColors.of(context);
    final isHeaderedPlaylist = headeredPlaylistAppBar != null;
    final titleColor =
        isHeaderedPlaylist
            ? _immersiveAppBarForeground(context)
            : shellColors.headerText;
    final effectiveActions =
        _isEmptyWorkspaceAppBarActions(actions) ? null : actions;
    final topRow = SizedBox(
      height: _workspaceNavigationAppBarTopRowHeight,
      child: Padding(
        padding: const EdgeInsets.only(
          left: SmPlayerShellMetrics.navigationPaneHorizontalPadding,
          right: 14,
        ),
        child: Row(
          children: [
            if (onGoBack case final back?)
              Semantics(
                button: true,
                label: context.smPlayerI18n.t('sidebar.back'),
                child: SmPlayerNavigationIconButton(
                  key: const ValueKey('MainNavigationView.BackButton'),
                  icon: FluentIcons.arrow_left_24_regular,
                  tooltip: context.smPlayerI18n.t('sidebar.back'),
                  onPressed: back,
                  foreground: titleColor,
                  mutedForeground: navigationColors.textMuted,
                  hoverForeground: navigationColors.highlightText,
                  hoverColor: navigationColors.iconButtonHover,
                  collapsedHoverColor: navigationColors.collapsedHover,
                ),
              ),
            if (onNavigationMenuPressed case final onPressed?)
              SmPlayerNavigationIconButton(
                key: SmPlayerShellWorkspaceKeys.navigationMenuButton,
                icon: FluentIcons.line_horizontal_3_24_regular,
                tooltip: navigationMenuLabel,
                onPressed: onPressed,
                foreground: navigationColors.textStrong,
                mutedForeground: navigationColors.textMuted,
                hoverForeground: navigationColors.highlightText,
                hoverColor: navigationColors.iconButtonHover,
                collapsedHoverColor: navigationColors.collapsedHover,
              ),
            if (onGoBack != null || onNavigationMenuPressed != null)
              SizedBox(width: onGoBack == null ? 10 : 4),
            Expanded(
              child:
                  titleContent != null
                      ? titleContent!
                      : effectiveActions == null
                      ? _WorkspaceNavigationAppBarTitle(
                        title: title,
                        tooltip: titleTooltip,
                        color: titleColor,
                      )
                      : LayoutBuilder(
                        builder: (context, constraints) {
                          if (title.isEmpty) {
                            return Align(
                              alignment: Alignment.centerRight,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: constraints.maxWidth,
                                ),
                                child: effectiveActions,
                              ),
                            );
                          }
                          final titleActionsGap = min(
                            12.0,
                            constraints.maxWidth,
                          );
                          final actionsMaxWidth =
                              constraints.maxWidth - titleActionsGap;
                          return Row(
                            children: [
                              Expanded(
                                child: _WorkspaceNavigationAppBarTitle(
                                  title: title,
                                  tooltip: titleTooltip,
                                  color: titleColor,
                                ),
                              ),
                              SizedBox(width: titleActionsGap),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: actionsMaxWidth,
                                ),
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  widthFactor: 1,
                                  child: effectiveActions,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
            ),
          ],
        ),
      ),
    );
    if (floating) {
      if (title.isEmpty && onGoBack == null) return const SizedBox.shrink();
      return Padding(
        padding: EdgeInsets.fromLTRB(
          10,
          topInset + _duoFloatingAppBarTopPadding,
          10,
          0,
        ),
        child: NativeGlassSurface(
          key: const ValueKey('WorkspaceNavigationAppBar.FloatingSurface'),
          borderRadius: _workspaceNavigationAppBarTopRowHeight / 2,
          child: Material(color: Colors.transparent, child: topRow),
        ),
      );
    }

    final appBarContent =
        bottomContent == null
            ? SizedBox(
              height:
                  topInset +
                  _workspaceNavigationAppBarTopRowHeight +
                  (topInset == 0 ? bottomPadding : 0),
              child: Column(
                children: [
                  if (topInset > 0) SizedBox(height: topInset),
                  topRow,
                  if (topInset == 0) SizedBox(height: bottomPadding),
                ],
              ),
            )
            : SizedBox(
              height: _workspaceNavigationAppBarTopRowHeight * 2,
              child: Column(
                children: [
                  topRow,
                  SizedBox(
                    key: const ValueKey('WorkspaceNavigationAppBar.Bottom'),
                    height: _workspaceNavigationAppBarTopRowHeight,
                    child: Material(
                      color: Colors.transparent,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: bottomContent!,
                      ),
                    ),
                  ),
                ],
              ),
            );
    if (!isHeaderedPlaylist) {
      return Material(
        key: const ValueKey('WorkspaceNavigationAppBar.Surface'),
        color: shellColors.workspaceSolidSurface,
        child: appBarContent,
      );
    }

    final entry = headeredPlaylistAppBar!;
    final progress = entry.collapseProgress.clamp(0.0, 1.0);
    final useNativeGlass =
        Platform.isMacOS && NativeGlassSurface.isSupported && progress == 1;
    return ClipRect(
      child: BackdropFilter(
        key: const ValueKey('WorkspaceNavigationAppBar.ImmersiveSurface'),
        enabled: !useNativeGlass,
        filter: ImageFilter.blur(sigmaX: 18 * progress, sigmaY: 18 * progress),
        child: Material(
          color: Colors.transparent,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              if (useNativeGlass)
                const Positioned.fill(
                  child: NativeGlassSurface(
                    borderRadius: 0,
                    child: SizedBox.expand(),
                  ),
                ),
              DecoratedBox(
                decoration: _immersiveAppBarDecoration(context, entry),
                child: appBarContent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

BoxDecoration _immersiveAppBarDecoration(
  BuildContext context,
  HeaderedPlaylistAppBarPortalEntry entry,
) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final progress = entry.collapseProgress.clamp(0.0, 1.0);
  final surface = dark ? const Color(0xff101419) : const Color(0xfff6f9fc);
  final shadowColor =
      dark
          ? Colors.white.withValues(alpha: 0.05 * progress)
          : const Color(0xff111827).withValues(alpha: 0.05 * progress);
  final highlight = Colors.white.withValues(alpha: 0.08 * progress);
  return BoxDecoration(
    color: surface.withValues(alpha: 0.20 * progress),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color.alphaBlend(
          highlight,
          entry.coverColor,
        ).withValues(alpha: 0.24 * progress),
        entry.coverColor.withValues(alpha: 0.14 * progress),
      ],
    ),
    boxShadow: [BoxShadow(color: shadowColor, offset: const Offset(0, 1))],
  );
}

Color _immersiveAppBarForeground(BuildContext context) {
  return Theme.of(context).brightness == Brightness.dark
      ? const Color(0xfff6f9fc)
      : const Color(0xff111827);
}

bool _isEmptyWorkspaceAppBarActions(Widget? actions) {
  return actions is SizedBox && actions.width == 0 && actions.height == 0;
}
