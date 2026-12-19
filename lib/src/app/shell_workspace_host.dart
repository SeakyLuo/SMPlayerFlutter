import 'package:flutter/material.dart';
import 'touch_actions.dart';
import 'package:smplayer_flutter/src/app/shell_layout_state.dart';
import 'package:smplayer_flutter/src/app/shell_models.dart';
import 'package:smplayer_flutter/src/app/shell_workspace.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';

class ShellWorkspaceHost extends StatelessWidget {
  const ShellWorkspaceHost({
    super.key,
    required this.layout,
    required this.pageStorageBucket,
    required this.navigationMenuLabel,
    required this.onNavigationMenuPressed,
    required this.onGoBack,
    required this.immersiveOverlayVisible,
    required this.child,
  });

  final ShellLayoutState layout;
  final PageStorageBucket pageStorageBucket;
  final String navigationMenuLabel;
  final VoidCallback onNavigationMenuPressed;
  final VoidCallback onGoBack;
  final bool immersiveOverlayVisible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final pageExtendsUnderRail =
        layout.hasDuoRail &&
        const {
          '/settings',
          '/favorites',
          '/songs',
        }.contains(layout.currentPath);
    final reservedWidth = pageExtendsUnderRail ? layout.duoBar!.width : 0.0;
    final workspace = SmPlayerWorkspace(
      key: SmPlayerShellKeys.workspace,
      currentPath: layout.currentPath,
      currentLocation: layout.currentLocation,
      headerHeight: SmPlayerShellMetrics.workspaceHeaderHeight,
      showNavigationAppBar:
          layout.hasDuoRail ||
          layout.navigationMode == SmPlayerNavigationMode.minimal,
      navigationMenuLabel: navigationMenuLabel,
      onNavigationMenuPressed:
          layout.hasDuoRail ? null : onNavigationMenuPressed,
      onGoBack: mobileControls(context) && layout.canGoBack ? onGoBack : null,
      duoBar: layout.duoBar,
      duoWorkspaceInset: reservedWidth,
      navigationAppBarTopInset:
          layout.immersiveMinimalTitlebar ? layout.minimalTitlebarHeight : 0,
      child: PageStorage(bucket: pageStorageBucket, child: child),
    );
    // The overlay fades out over the current page. Keep its scrollables mounted.
    final workspaceContent = IgnorePointer(
      ignoring: immersiveOverlayVisible,
      child: ExcludeFocus(
        excluding: immersiveOverlayVisible,
        child: ExcludeSemantics(
          excluding: immersiveOverlayVisible,
          child: workspace,
        ),
      ),
    );
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      left: layout.shellSidebarWidth,
      top: layout.workspaceTop,
      right:
          layout.hasDuoRail && !pageExtendsUnderRail ? layout.duoBar!.width : 0,
      bottom: layout.playerHeight - SmPlayerShellMetrics.playerTopRadius,
      child: workspaceContent,
    );
  }
}

String shellNavigationMenuLabel({
  required BuildContext context,
  required bool navigationVisible,
}) {
  return navigationVisible
      ? context.smPlayerI18n.t('sidebar.collapseNavigation')
      : context.smPlayerI18n.t('sidebar.expandNavigation');
}
