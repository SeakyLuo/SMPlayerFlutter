import 'dart:io';
import 'dart:math' show min;

import '../remote/music_source_providers.dart';
import '../remote/music_share_access.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smplayer_flutter/src/app/main_navigation_view.dart';
import 'package:smplayer_flutter/src/app/shell_colors.dart';
import 'package:smplayer_flutter/src/app/shell_layout_state.dart';
import 'package:smplayer_flutter/src/app/shell_models.dart';
import 'package:smplayer_flutter/src/app/shell_widgets.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/data/library_models.dart';
import 'package:smplayer_flutter/src/library/data/library_providers.dart';

class ShellNavigationHost extends ConsumerWidget {
  const ShellNavigationHost({
    super.key,
    required this.layout,
    required this.colors,
    required this.searchText,
    required this.onPaneToggle,
    required this.onGoBack,
    required this.onSearchTextChanged,
    required this.onSearchCommitted,
    required this.onRecentSearchSelected,
    required this.onSearchCleared,
    required this.searchHistoryDismissEpoch,
    required this.searchFocusEpoch,
    required this.onSearchHistoryOpenChanged,
    required this.onItemInvoked,
    required this.onRecentSearchRemove,
    required this.onRecentSearchesClear,
    required this.onCreatePlaylist,
    required this.onDuplicatePlaylist,
    required this.onRenamePlaylist,
    required this.onDeletePlaylist,
    required this.onReorderPlaylists,
    required this.onPlaylistRandomPlay,
    required this.onWindowDragStart,
    required this.onWindowDragEnd,
    required this.onTitlebarTap,
  });

  final ShellLayoutState layout;
  final ShellThemeColors colors;
  final String searchText;
  final VoidCallback onPaneToggle;
  final VoidCallback onGoBack;
  final ValueChanged<String> onSearchTextChanged;
  final void Function(String value, [SearchHistoryType type]) onSearchCommitted;
  final void Function(String value, [SearchHistoryType type])
  onRecentSearchSelected;
  final VoidCallback onSearchCleared;
  final int searchHistoryDismissEpoch;
  final int searchFocusEpoch;
  final ValueChanged<bool> onSearchHistoryOpenChanged;
  final ValueChanged<String> onItemInvoked;
  final ValueChanged<int> onRecentSearchRemove;
  final VoidCallback onRecentSearchesClear;
  final VoidCallback? onCreatePlaylist;
  final ValueChanged<LibraryPlaylist>? onDuplicatePlaylist;
  final ValueChanged<LibraryPlaylist>? onRenamePlaylist;
  final ValueChanged<LibraryPlaylist>? onDeletePlaylist;
  final ValueChanged<List<int>>? onReorderPlaylists;
  final ValueChanged<int> onPlaylistRandomPlay;
  final VoidCallback? onWindowDragStart;
  final VoidCallback? onWindowDragEnd;
  final VoidCallback onTitlebarTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (layout.hasDuoRail) return _buildContent();
    if (layout.navigationMode == SmPlayerNavigationMode.minimal &&
        !layout.isNavigationPaneVisible) {
      return const SizedBox.shrink();
    }
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      left: 0,
      top: layout.navigationSurfaceTop,
      bottom: layout.playerHeight,
      width: layout.sidebarSurfaceWidth,
      child: _buildSurface(overlay: layout.isNavigationOverlaySurface),
    );
  }

  Widget _buildSurface({required bool overlay}) => ShellNavigationGlassSurface(
    key: SmPlayerShellKeys.sidebar,
    surface:
        overlay ? colors.navigationOverlaySurface : colors.navigationSurface,
    shadowColor:
        overlay
            ? layout.navigationMode == SmPlayerNavigationMode.minimal
                ? colors.navigationMinimalShadow
                : colors.navigationOverlayShadow
            : Colors.transparent,
    shadowBlur:
        layout.navigationMode == SmPlayerNavigationMode.minimal ? 42 : 48,
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(top: layout.navigationContentTopInset),
        child: _buildContent(),
      ),
    ),
  );

  Widget _buildContent() => _ShellNavigationContent(
    layout: layout,
    searchText: searchText,
    onPaneToggle: onPaneToggle,
    onGoBack: onGoBack,
    onSearchTextChanged: onSearchTextChanged,
    onSearchCommitted: onSearchCommitted,
    onRecentSearchSelected: onRecentSearchSelected,
    onSearchCleared: onSearchCleared,
    searchHistoryDismissEpoch: searchHistoryDismissEpoch,
    searchFocusEpoch: searchFocusEpoch,
    onSearchHistoryOpenChanged: onSearchHistoryOpenChanged,
    onItemInvoked: onItemInvoked,
    onRecentSearchRemove: onRecentSearchRemove,
    onRecentSearchesClear: onRecentSearchesClear,
    onCreatePlaylist: onCreatePlaylist,
    onDuplicatePlaylist: onDuplicatePlaylist,
    onRenamePlaylist: onRenamePlaylist,
    onDeletePlaylist: onDeletePlaylist,
    onReorderPlaylists: onReorderPlaylists,
    onPlaylistRandomPlay: onPlaylistRandomPlay,
    onWindowDragStart: onWindowDragStart,
    onWindowDragEnd: onWindowDragEnd,
    onTitlebarTap: onTitlebarTap,
  );
}

class _ShellNavigationContent extends ConsumerWidget {
  const _ShellNavigationContent({
    required this.layout,
    required this.searchText,
    required this.onPaneToggle,
    required this.onGoBack,
    required this.onSearchTextChanged,
    required this.onSearchCommitted,
    required this.onRecentSearchSelected,
    required this.onSearchCleared,
    required this.searchHistoryDismissEpoch,
    required this.searchFocusEpoch,
    required this.onSearchHistoryOpenChanged,
    required this.onItemInvoked,
    required this.onRecentSearchRemove,
    required this.onRecentSearchesClear,
    required this.onCreatePlaylist,
    required this.onDuplicatePlaylist,
    required this.onRenamePlaylist,
    required this.onDeletePlaylist,
    required this.onReorderPlaylists,
    required this.onPlaylistRandomPlay,
    required this.onWindowDragStart,
    required this.onWindowDragEnd,
    required this.onTitlebarTap,
  });

  final ShellLayoutState layout;
  final String searchText;
  final VoidCallback onPaneToggle;
  final VoidCallback onGoBack;
  final ValueChanged<String> onSearchTextChanged;
  final void Function(String value, [SearchHistoryType type]) onSearchCommitted;
  final void Function(String value, [SearchHistoryType type])
  onRecentSearchSelected;
  final VoidCallback onSearchCleared;
  final int searchHistoryDismissEpoch;
  final int searchFocusEpoch;
  final ValueChanged<bool> onSearchHistoryOpenChanged;
  final ValueChanged<String> onItemInvoked;
  final ValueChanged<int> onRecentSearchRemove;
  final VoidCallback onRecentSearchesClear;
  final VoidCallback? onCreatePlaylist;
  final ValueChanged<LibraryPlaylist>? onDuplicatePlaylist;
  final ValueChanged<LibraryPlaylist>? onRenamePlaylist;
  final ValueChanged<LibraryPlaylist>? onDeletePlaylist;
  final ValueChanged<List<int>>? onReorderPlaylists;
  final ValueChanged<int> onPlaylistRandomPlay;
  final VoidCallback? onWindowDragStart;
  final VoidCallback? onWindowDragEnd;
  final VoidCallback onTitlebarTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final share = ref.watch(musicShareProvider);
    final canCreate = canCreateSourcePlaylist();
    final snapshot = ref.watch(libraryContentDataProvider).valueOrNull;
    final playlistOverrides = ref.watch(libraryPlaylistOverridesProvider);
    final deletedPlaylistIds = ref.watch(libraryDeletedPlaylistIdsProvider);
    final playlistOrder = ref.watch(libraryPlaylistOrderProvider);
    final i18n =
        ref.watch(smPlayerI18nProvider).value ??
        const SmPlayerI18n(locale: smPlayerFallbackLocale, messages: {});
    final recentSearches =
        ref.watch(recentSearchesProvider).valueOrNull ??
        snapshot?.recentSearches ??
        const <SearchHistoryEntry>[];
    final playlists = applyLibraryPlaylistOverridesToPlaylists(
      ref.watch(currentLibraryPlaylistsProvider),
      playlistOverrides,
      deletedPlaylistIds,
      playlistOrder,
    );
    return MainNavigationView(
      playlistSource: share.selectedSource,
      duoRailWidth: layout.hasDuoRail ? layout.duoBar!.width : 0,
      onPlaylistsVisibilityChanged: (visible) {
        ref.read(libraryPlaylistSidebarVisibleProvider.notifier).state =
            visible;
      },
      isPaneOpen:
          layout.isNavigationPaneVisible ||
          (!layout.hasDuoRail &&
              layout.navigationMode == SmPlayerNavigationMode.minimal),
      showTitlebar:
          !Platform.isAndroid &&
          !Platform.isIOS &&
          layout.navigationMode != SmPlayerNavigationMode.minimal,
      currentPath: layout.currentPath,
      searchText: searchText,
      i18n: i18n,
      canGoBack: layout.canGoBack,
      playlists: playlists,
      recentSearches: recentSearches,
      onPaneToggle: onPaneToggle,
      onGoBack: onGoBack,
      onSearchTextChanged: onSearchTextChanged,
      onSearchCommitted: onSearchCommitted,
      onRecentSearchSelected: onRecentSearchSelected,
      onSearchCleared: onSearchCleared,
      searchHistoryDismissEpoch: searchHistoryDismissEpoch,
      searchFocusEpoch: searchFocusEpoch,
      onSearchHistoryOpenChanged: onSearchHistoryOpenChanged,
      onItemInvoked: onItemInvoked,
      onRecentSearchRemove: onRecentSearchRemove,
      onRecentSearchesClear: onRecentSearchesClear,
      onCreatePlaylist: onCreatePlaylist,
      onDuplicatePlaylist: onDuplicatePlaylist,
      onRenamePlaylist: onRenamePlaylist,
      onDeletePlaylist: onDeletePlaylist,
      onReorderPlaylists: canCreate ? onReorderPlaylists : null,
      onPlaylistRandomPlay: onPlaylistRandomPlay,
      onWindowDragStart: onWindowDragStart,
      onWindowDragEnd: onWindowDragEnd,
      onTitlebarTap: onTitlebarTap,
    );
  }
}

class ShellNavigationDismissLayer extends StatelessWidget {
  const ShellNavigationDismissLayer({
    super.key,
    required this.visible,
    required this.leftInset,
    required this.onDismiss,
  });

  final bool visible;
  final double leftInset;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    if (!visible) {
      return const SizedBox.shrink();
    }
    return Positioned(
      left: leftInset,
      top: 0,
      right: 0,
      bottom: 0,
      child: GestureDetector(
        key: SmPlayerShellKeys.navigationDismissLayer,
        behavior:
            Platform.isAndroid || Platform.isIOS
                ? HitTestBehavior.opaque
                : HitTestBehavior.translucent,
        onTap: onDismiss,
        child: const SizedBox.expand(),
      ),
    );
  }
}

class ShellNavigationPlayerBackdrop extends StatelessWidget {
  const ShellNavigationPlayerBackdrop({
    super.key,
    required this.layout,
    required this.colors,
  });

  final ShellLayoutState layout;
  final ShellThemeColors colors;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      bottom: 0,
      width: layout.sidebarSurfaceWidth,
      height: layout.playerHeight,
      child: ShellNavigationGlassSurface(
        surface:
            layout.isNavigationOverlaySurface
                ? colors.navigationOverlaySurface
                : colors.navigationSurface,
        shadowColor: Colors.transparent,
        shadowBlur: 0,
        child: const SizedBox.expand(),
      ),
    );
  }
}

class MobileShellNavigation extends StatefulWidget {
  const MobileShellNavigation({
    super.key,
    required this.workspace,
    required this.navigation,
    required this.dismissLayer,
    required this.searchHistoryOpen,
    required this.immersive,
  });

  final Widget workspace;
  final ShellNavigationHost navigation;
  final ShellNavigationDismissLayer dismissLayer;
  final bool searchHistoryOpen;
  final bool immersive;

  @override
  State<MobileShellNavigation> createState() => _MobileShellNavigationState();
}

class _MobileShellNavigationState extends State<MobileShellNavigation>
    with SingleTickerProviderStateMixin {
  ShellLayoutState get _layout => widget.navigation.layout;
  bool get _open => _layout.isNavigationPaneVisible;
  bool get _minimal => _layout.navigationMode == SmPlayerNavigationMode.minimal;
  bool get _enabled => !widget.immersive && !_layout.hasDuoRail;
  double get _width =>
      min(SmPlayerShellMetrics.sidebarWidth, MediaQuery.sizeOf(context).width);

  late final AnimationController _slide;
  double _distance = 0;
  double _startPosition = 0;

  @override
  void initState() {
    super.initState();
    _slide = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      value: _open ? 1 : 0,
    );
  }

  @override
  void didUpdateWidget(MobileShellNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.navigation.layout;
    if (previous.navigationMode != _layout.navigationMode ||
        previous.hasDuoRail != _layout.hasDuoRail ||
        widget.immersive != oldWidget.immersive) {
      _distance = 0;
      _slide.value = _open ? 1 : 0;
    } else if (previous.isNavigationPaneVisible != _open ||
        oldWidget.searchHistoryOpen != widget.searchHistoryOpen) {
      _settle();
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  void _settle() {
    _distance = 0;
    if (_minimal) {
      _slide.animateTo(_open ? 1 : 0, curve: Curves.easeOutCubic);
    }
  }

  void _start(DragStartDetails details) {
    _distance = 0;
    _startPosition = _slide.value;
  }

  void _drag(DragUpdateDetails details) {
    _distance += details.delta.dx;
    if (_minimal && !widget.searchHistoryOpen) {
      _slide.value = (_startPosition + _distance / _width).clamp(0.0, 1.0);
    }
  }

  void _end(DragEndDetails details) {
    final direction = _open ? -1 : 1;
    final velocity = details.velocity.pixelsPerSecond.dx * direction;
    final travel = _distance * direction;
    final change = velocity.abs() >= 450 ? velocity > 0 : travel >= 72;
    if (!change || travel <= 0) {
      _settle();
      return;
    }
    if (widget.searchHistoryOpen || _layout.isNavigationOverlaySurface) {
      widget.dismissLayer.onDismiss();
    } else {
      widget.navigation.onPaneToggle();
    }
  }

  Widget _swipeArea(Widget child) => GestureDetector(
    supportedDevices: const {PointerDeviceKind.touch},
    excludeFromSemantics: true,
    behavior: HitTestBehavior.translucent,
    dragStartBehavior: DragStartBehavior.down,
    onHorizontalDragStart: _enabled ? _start : null,
    onHorizontalDragUpdate: _enabled ? _drag : null,
    onHorizontalDragEnd: _enabled ? _end : null,
    child: child,
  );

  Widget _drawer() => Positioned(
    left: 0,
    top: _layout.navigationSurfaceTop,
    bottom: _layout.playerHeight,
    width: _width,
    child: AnimatedBuilder(
      animation: _slide,
      child: widget.navigation._buildSurface(overlay: true),
      builder: (context, child) {
        if (_slide.value == 0) return const SizedBox.shrink();
        return FractionalTranslation(
          translation: Offset(_slide.value - 1, 0),
          child: IgnorePointer(ignoring: !_open, child: child),
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    return _swipeArea(
      Stack(
        fit: StackFit.expand,
        children: [
          widget.workspace,
          // Let horizontal controls win everywhere except this narrow strip.
          // Its translucent hit test still passes taps and vertical scrolls.
          if (_enabled && _minimal && !_open)
            Positioned(
              left: MediaQuery.systemGestureInsetsOf(context).left,
              width: 28,
              top: _layout.workspaceTop,
              bottom: _layout.playerHeight,
              child: _swipeArea(const SizedBox.expand()),
            ),
          widget.dismissLayer,
          if (!_layout.hasDuoRail) _minimal ? _drawer() : widget.navigation,
        ],
      ),
    );
  }
}
