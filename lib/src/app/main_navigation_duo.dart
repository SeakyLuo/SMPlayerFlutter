part of 'main_navigation_view.dart';

extension _DuoNavigation on _MainNavigationViewState {
  Widget _buildDuoNavigation(BuildContext context) {
    const buttonSize = SmPlayerShellMetrics.navigationCollapsedButtonSize;
    const buttonRadius = buttonSize / 2;
    const edgeInset = 4.0;
    const spacing = DuoRailMetrics.spacing;

    Widget glassGroup(List<Widget> items) => NativeGlassSurface(
      borderRadius: buttonRadius + edgeInset,
      child: Padding(
        padding: const EdgeInsets.all(edgeInset),
        child: SizedBox(
          width: buttonSize,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: spacing,
            children: items,
          ),
        ),
      ),
    );

    Widget section(List<MainNavigationViewItem> items) =>
        _MainNavigationViewSection(
          collapsed: true,
          buttonRadius: buttonRadius,
          spacing: spacing,
          items: items,
          i18n: widget.i18n,
          currentPath: widget.currentPath,
          onItemInvoked: _invokeNavigationItem,
        );

    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: spacing,
      children: [
        glassGroup([
          SizedBox.square(
            dimension: buttonSize,
            child: IconButton(
              tooltip: widget.i18n.t('common.search'),
              iconSize: 21,
              onPressed: () => _openDuoSearch(context),
              icon: const Icon(FluentIcons.search_24_regular),
            ),
          ),
          section(_MainNavigationViewState._libraryItems),
        ]),
        glassGroup([section(_playbackItems)]),
        glassGroup([
          section(const [
            _MainNavigationViewState._playlistsItem,
            _MainNavigationViewState._settingsItem,
          ]),
        ]),
      ],
    );
  }

  void _openDuoSearch(BuildContext context) {
    final container = ProviderScope.containerOf(context, listen: false);
    Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder<void>(
        opaque: false,
        pageBuilder:
            (context, animation, secondaryAnimation) =>
                UncontrolledProviderScope(
                  container: container,
                  child: DuoSearchWorkspace(trailingInset: widget.duoRailWidth),
                ),
      ),
    );
  }
}
