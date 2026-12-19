import 'dart:io' show Platform;
import 'dart:math' show min;
import 'dart:ui' show ImageFilter;
import '../remote/remote_page_access.dart';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smplayer_flutter/src/app/duo_shell_layout.dart';
import 'package:smplayer_flutter/src/app/main_navigation_view.dart';
import 'package:smplayer_flutter/src/app/navigation_icon_button.dart';
import 'package:smplayer_flutter/src/app/shell_colors.dart';
import 'package:smplayer_flutter/src/app/shell_models.dart';
import 'package:smplayer_flutter/src/app/smplayer_glass.dart';
import 'package:smplayer_flutter/src/app/workspace_app_bar_portal.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/data/library_models.dart';
import 'package:smplayer_flutter/src/library/data/library_providers.dart';
import 'package:smplayer_flutter/src/library/ui/headered_playlist_app_bar_portal.dart';
import 'package:smplayer_flutter/src/library/ui/library_page_data_cache.dart';
import 'package:smplayer_flutter/src/library/ui/local_title_grid.dart';
import 'package:smplayer_flutter/src/remote/music_source_providers.dart';
import '../remote/remote_directory_provider.dart';
import '../library/ui/local_page_remote.dart';
import 'loading_state.dart';

part 'shell_workspace_app_bar_title.dart';
part 'shell_workspace_navigation_app_bar.dart';
part 'shell_workspace_titles.dart';

class SmPlayerShellWorkspaceKeys {
  const SmPlayerShellWorkspaceKeys._();

  static const navigationMenuButton = ValueKey(
    'SmPlayerShell.MinimalMenuButton',
  );
}

const _workspaceNavigationAppBarTopRowHeight = 40.0;
const _workspaceNavigationAppBarBottomPadding = 8.0;
const _duoFloatingAppBarTopPadding = 8.0;

class SmPlayerWorkspace extends ConsumerStatefulWidget {
  const SmPlayerWorkspace({
    super.key,
    required this.currentPath,
    required this.currentLocation,
    required this.headerHeight,
    required this.showNavigationAppBar,
    required this.navigationMenuLabel,
    required this.onNavigationMenuPressed,
    required this.onGoBack,
    required this.navigationAppBarTopInset,
    this.duoBar,
    this.duoWorkspaceInset = 0,
    this.child,
  });

  final String currentPath;
  final String currentLocation;
  final double headerHeight;
  final bool showNavigationAppBar;
  final String navigationMenuLabel;
  final VoidCallback? onNavigationMenuPressed;
  final VoidCallback? onGoBack;
  final double navigationAppBarTopInset;
  final DuoTrailingBar? duoBar;
  final double duoWorkspaceInset;
  final Widget? child;

  @override
  ConsumerState<SmPlayerWorkspace> createState() => _SmPlayerWorkspaceState();
}

class _SmPlayerWorkspaceState extends ConsumerState<SmPlayerWorkspace> {
  final _localDataCache = LibraryPageDataCache();
  final _workspaceAppBarPortals =
      <_WorkspaceAppBarPortalKey, WorkspaceAppBarPortalEntry>{};
  WorkspaceAppBarPortalEntry? _lastWorkspaceAppBarPortal;

  @override
  Widget build(BuildContext context) {
    ref.listen(musicShareProvider.select((share) => share.selectedSource), (
      _,
      _,
    ) {
      _workspaceAppBarPortals.clear();
      _lastWorkspaceAppBarPortal = ref.read(workspaceAppBarPortalProvider);
    });
    final shellColors = ShellThemeColors.of(context);
    final i18n =
        ref.watch(smPlayerI18nProvider).valueOrNull ?? context.smPlayerI18n;
    final snapshot = ref.watch(libraryContentDataProvider).valueOrNull;
    final browsingSnapshot = snapshot;
    final share = ref.watch(musicShareProvider);
    final title = _workspaceTitle(
      path: widget.currentPath,
      snapshot: snapshot,
      i18n: i18n,
    );
    final synchronousPortalTitle = _synchronousWorkspaceAppBarTitle(
      location: widget.currentLocation,
      snapshot: browsingSnapshot,
      i18n: i18n,
    );
    final rawHeaderedPlaylistAppBar = ref.watch(
      headeredPlaylistAppBarPortalProvider,
    );
    final headeredPlaylistAppBar = resolveHeaderedPlaylistAppBarForLocation(
      rawEntry: rawHeaderedPlaylistAppBar,
      currentLocation: widget.currentLocation,
    );
    final workspaceAppBarPortal = ref.watch(workspaceAppBarPortalProvider);
    _rememberWorkspaceAppBarPortal(workspaceAppBarPortal);
    final currentUri = Uri.parse(widget.currentLocation);
    final currentRoutePath = currentUri.path;
    final currentWorkspaceAppBarPortal = _workspaceAppBarPortalFor(
      routePath: currentRoutePath,
      routeLocation: widget.currentLocation,
    );
    var pathSnapshot = share.selectedSource == 'local' ? snapshot : null;
    var directoryFailed = false;
    if (currentRoutePath == '/local' &&
        share.selectedSource != 'local' &&
        TickerMode.valuesOf(context).enabled) {
      final directory = ref.watch(
        remoteDirectoryProvider(share.selectedSource),
      );
      directoryFailed = directory.hasError && !directory.hasValue;
      pathSnapshot =
          directory.hasValue && browsingSnapshot != null
              ? remoteDirectorySnapshot(
                browsingSnapshot,
                directory.value!,
                share.selectedSource,
              )
              : null;
    }
    final localTitleContent =
        currentRoutePath == '/local'
            ? pathSnapshot != null && pathSnapshot.rootPath.isNotEmpty
                ? LocalTitleGrid(
                  nodes: _localDataCache.folders(pathSnapshot).nodes,
                  i18n: i18n,
                  rootPath: pathSnapshot.rootPath,
                  currentRelativePath: currentUri.queryParameters['path'] ?? '',
                  compact: widget.showNavigationAppBar,
                  onOpenFolder: (targetRelativePath) {
                    final query = <String, String>{};
                    if (targetRelativePath.isNotEmpty) {
                      query['path'] = targetRelativePath;
                    }
                    final searchQuery = currentUri.queryParameters['query'];
                    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
                      query['query'] = searchQuery.trim();
                    }
                    context.go(
                      Uri(path: '/local', queryParameters: query).toString(),
                    );
                  },
                )
                : directoryFailed ||
                    (share.selectedSource == 'local' && pathSnapshot != null)
                ? Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    i18n.t('common.local'),
                    style: TextStyle(
                      fontSize: widget.showNavigationAppBar ? 18 : 24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
                : _LocalBreadcrumbPlaceholder(
                  compact: widget.showNavigationAppBar,
                )
            : null;
    final routeSurface =
        widget.showNavigationAppBar || widget.duoBar != null
            ? shellColors.workspaceSolidSurface
            : shellColors.workspaceSurface;
    final page = _WorkspacePageSurface(
      title: title,
      synchronousPortalTitle: synchronousPortalTitle,
      headerHeight: widget.headerHeight,
      showNavigationAppBar: widget.showNavigationAppBar,
      navigationMenuLabel: widget.navigationMenuLabel,
      onNavigationMenuPressed: widget.onNavigationMenuPressed,
      onGoBack: widget.onGoBack,
      routeSurface: routeSurface,
      workspaceAppBarPortal: currentWorkspaceAppBarPortal,
      localTitleContent: localTitleContent,
      headeredPlaylistAppBar: headeredPlaylistAppBar,
      navigationAppBarTopInset: widget.navigationAppBarTopInset,
      duoBar: widget.duoBar,
      duoWorkspaceInset: widget.duoWorkspaceInset,
      child: RemotePageAccess(
        device: share.selectedSource,
        location: widget.currentLocation,
        child: widget.child ?? const SizedBox.shrink(),
      ),
    );
    final workspace = DecoratedBox(
      decoration:
          widget.duoBar == null
              ? _workspaceDecoration(shellColors: shellColors)
              : const BoxDecoration(),
      child: ClipRect(child: page),
    );
    return RepaintBoundary(child: workspace);
  }

  void _rememberWorkspaceAppBarPortal(WorkspaceAppBarPortalEntry? entry) {
    if (identical(entry, _lastWorkspaceAppBarPortal)) {
      return;
    }
    _lastWorkspaceAppBarPortal = entry;
    if (entry == null) {
      return;
    }
    _workspaceAppBarPortals[_WorkspaceAppBarPortalKey(
          routePath: entry.routePath,
          routeLocation: entry.routeLocation,
        )] =
        entry;
  }

  WorkspaceAppBarPortalEntry? _workspaceAppBarPortalFor({
    required String routePath,
    required String routeLocation,
  }) {
    return _workspaceAppBarPortals[_WorkspaceAppBarPortalKey(
          routePath: routePath,
          routeLocation: routeLocation,
        )] ??
        _workspaceAppBarPortals[_WorkspaceAppBarPortalKey(
          routePath: routePath,
          routeLocation: null,
        )];
  }
}

class _WorkspaceAppBarPortalKey {
  const _WorkspaceAppBarPortalKey({
    required this.routePath,
    required this.routeLocation,
  });

  final String routePath;
  final String? routeLocation;

  @override
  bool operator ==(Object other) {
    return other is _WorkspaceAppBarPortalKey &&
        other.routePath == routePath &&
        other.routeLocation == routeLocation;
  }

  @override
  int get hashCode => Object.hash(routePath, routeLocation);
}

BoxDecoration _workspaceDecoration({required ShellThemeColors shellColors}) {
  return BoxDecoration(
    boxShadow: [
      BoxShadow(
        color: shellColors.workspaceShadow,
        offset: const Offset(0, 22),
        blurRadius: 56,
      ),
    ],
  );
}

class _WorkspacePageSurface extends StatelessWidget {
  const _WorkspacePageSurface({
    required this.title,
    required this.synchronousPortalTitle,
    required this.headerHeight,
    required this.showNavigationAppBar,
    required this.navigationMenuLabel,
    required this.onNavigationMenuPressed,
    required this.onGoBack,
    required this.routeSurface,
    required this.workspaceAppBarPortal,
    required this.localTitleContent,
    required this.headeredPlaylistAppBar,
    required this.navigationAppBarTopInset,
    required this.duoBar,
    required this.duoWorkspaceInset,
    required this.child,
  });

  final String title;
  final String? synchronousPortalTitle;
  final double headerHeight;
  final bool showNavigationAppBar;
  final String navigationMenuLabel;
  final VoidCallback? onNavigationMenuPressed;
  final VoidCallback? onGoBack;
  final Color routeSurface;
  final WorkspaceAppBarPortalEntry? workspaceAppBarPortal;
  final Widget? localTitleContent;
  final HeaderedPlaylistAppBarPortalEntry? headeredPlaylistAppBar;
  final double navigationAppBarTopInset;
  final DuoTrailingBar? duoBar;
  final double duoWorkspaceInset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final overlayNavigationAppBar =
        showNavigationAppBar && headeredPlaylistAppBar != null;
    final headeredTopInset =
        navigationAppBarTopInset + MediaQuery.paddingOf(context).top;
    final headeredPlaylistCommandBar = headeredPlaylistAppBar?.commandBarBuilder
        ?.call(context);
    final pageTitle =
        headeredPlaylistAppBar?.title ??
        (workspaceAppBarPortal?.replacesTitle == true
            ? ''
            : workspaceAppBarPortal?.title ?? synchronousPortalTitle ?? title);
    final workspaceAppBarBottomPadding =
        workspaceAppBarPortal?.bottomPadding ??
        _workspaceNavigationAppBarBottomPadding;
    final workspaceNavigationAppBar =
        showNavigationAppBar && !overlayNavigationAppBar
            ? _WorkspaceNavigationAppBar(
              headeredPlaylistAppBar: headeredPlaylistAppBar,
              title:
                  localTitleContent != null ||
                          pageTitle.isEmpty &&
                              workspaceAppBarPortal?.replacesTitle == true
                      ? ''
                      : pageTitle,
              titleTooltip: workspaceAppBarPortal?.titleTooltip,
              navigationMenuLabel: navigationMenuLabel,
              onNavigationMenuPressed: onNavigationMenuPressed,
              onGoBack: onGoBack,
              titleContent:
                  localTitleContent ??
                  (workspaceAppBarPortal?.replacesTitle == true
                      ? workspaceAppBarPortal?.content
                      : null),
              actions:
                  headeredPlaylistCommandBar ??
                  (workspaceAppBarPortal?.replacesTitle == true
                      ? null
                      : workspaceAppBarPortal?.content),
              bottomContent: workspaceAppBarPortal?.bottomContent,
              bottomPadding: workspaceAppBarBottomPadding,
              topInset: 0,
            )
            : null;
    final workspaceNavigationAppBarHeight =
        workspaceNavigationAppBar == null
            ? 0.0
            : workspaceAppBarPortal?.bottomContent == null
            ? _workspaceNavigationAppBarTopRowHeight +
                workspaceAppBarBottomPadding
            : _workspaceNavigationAppBarTopRowHeight * 2;
    final expandedBar = duoBar?.compact == false ? duoBar : null;
    final floatingHeader = duoBar?.compact == true;
    final headerTrailingInset = expandedBar?.width ?? duoWorkspaceInset;
    final header =
        workspaceNavigationAppBar != null
            ? SizedBox(height: workspaceNavigationAppBarHeight)
            : overlayNavigationAppBar
            ? null
            : localTitleContent != null
            ? _WorkspaceLocalHeader(child: localTitleContent!)
            : pageTitle.isEmpty
            ? null
            : _WorkspaceHeader(
              title: pageTitle,
              tooltip: workspaceAppBarPortal?.titleTooltip,
              height: headerHeight,
            );
    final content = WorkspaceNavigationAppBarScope(
      active: showNavigationAppBar || localTitleContent != null,
      child: _WorkspaceContentMediaQuery(
        trailingInset: duoWorkspaceInset,
        child: child,
      ),
    );
    return ColoredBox(
      color: routeSurface,
      child: SafeArea(
        top: headeredPlaylistAppBar == null,
        bottom: false,
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (expandedBar != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: expandedBar.top),
                    child: Padding(
                      padding: EdgeInsets.only(right: headerTrailingInset),
                      child: header ?? const SizedBox.shrink(),
                    ),
                  )
                else if (header != null)
                  header,
                Expanded(child: content),
              ],
            ),
            if (workspaceNavigationAppBar != null)
              Positioned(
                top: 0,
                left: 0,
                right: headerTrailingInset,
                height: workspaceNavigationAppBarHeight,
                child: workspaceNavigationAppBar,
              ),
            if (overlayNavigationAppBar)
              Positioned(
                top: 0,
                left: 0,
                right: headerTrailingInset,
                height:
                    headeredTopInset +
                    _workspaceNavigationAppBarTopRowHeight +
                    (floatingHeader
                        ? _duoFloatingAppBarTopPadding
                        : headeredTopInset == 0
                        ? _workspaceNavigationAppBarBottomPadding
                        : 0),
                child: _WorkspaceNavigationAppBar(
                  headeredPlaylistAppBar: headeredPlaylistAppBar,
                  title: headeredPlaylistAppBar!.title,
                  titleTooltip: null,
                  navigationMenuLabel: navigationMenuLabel,
                  onNavigationMenuPressed: onNavigationMenuPressed,
                  onGoBack: onGoBack,
                  titleContent: null,
                  actions: headeredPlaylistCommandBar,
                  bottomContent: null,
                  bottomPadding: _workspaceNavigationAppBarBottomPadding,
                  topInset: headeredTopInset,
                  floating: floatingHeader,
                ),
              ),
            if (!showNavigationAppBar && headeredPlaylistAppBar != null)
              _HeaderedPlaylistAppBarPortal(
                entry: headeredPlaylistAppBar!,
                trailingInset: headerTrailingInset,
              ),
          ],
        ),
      ),
    );
  }
}

class _HeaderedPlaylistAppBarPortal extends StatelessWidget {
  const _HeaderedPlaylistAppBarPortal({
    required this.entry,
    required this.trailingInset,
  });

  final HeaderedPlaylistAppBarPortalEntry entry;
  final double trailingInset;

  @override
  Widget build(BuildContext context) {
    final shellColors = ShellThemeColors.of(context);
    return Positioned(
      key: const ValueKey('HeaderedPlaylist.AppBarPortal'),
      top: 8,
      left: 16,
      right: 8 + trailingInset,
      height: 44,
      child: Row(
        children: [
          Expanded(
            child: Text(
              entry.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: shellColors.headerText,
                fontSize: 18,
                height: 1.1,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: entry.commandBarBuilder?.call(context),
          ),
        ],
      ),
    );
  }
}

String? _synchronousWorkspaceAppBarTitle({
  required String location,
  required LibraryContentData? snapshot,
  required SmPlayerI18n i18n,
}) {
  final uri = Uri.parse(location);
  final path = uri.path;
  final isDetailRoute =
      path == '/albums' && uri.queryParameters.containsKey('album') ||
      path == '/artists' && uri.queryParameters.containsKey('artist');
  if (isDetailRoute) {
    return null;
  }

  if (snapshot == null) {
    return switch (path) {
      '/songs' => i18n.t('library.allSongs'),
      '/albums' => i18n.t('library.allAlbums'),
      '/artists' => i18n.t('library.allArtists'),
      '/playlists' => i18n.t('common.playlists'),
      '/now-playing' => i18n.t('common.nowPlaying'),
      '/search' => _searchWorkspaceTitle(uri, i18n),
      _ => null,
    };
  }

  return switch (path) {
    '/artists' => i18n.t('library.allArtists'),
    '/songs' => i18n.t('library.allSongs'),
    '/albums' => i18n.t('library.allAlbums'),
    '/playlists' =>
      snapshot.showCount
          ? i18n.t('search.playlistsWithCount', {
            'count':
                snapshot.playlists
                    .where((playlist) => !playlist.isBuiltIn)
                    .length,
          })
          : i18n.t('common.playlists'),
    '/now-playing' =>
      snapshot.showCount
          ? i18n.t('nowPlaying.titleWithCount', {
            'count': snapshot.nowPlaying.songIds.length,
          })
          : i18n.t('common.nowPlaying'),
    '/search' => _searchWorkspaceTitle(uri, i18n),
    _ => null,
  };
}

class _LocalBreadcrumbPlaceholder extends StatelessWidget {
  const _LocalBreadcrumbPlaceholder({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: compact ? 36 : 42,
    child: Row(
      children: [
        if (!compact) ...[
          Text(
            context.smPlayerI18n.t('local.currentPath'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 12),
        ],
        const Expanded(
          child: SmPlayerSkeletonShimmer(
            child: SmPlayerSkeletonBlock(height: 36, radius: 8),
          ),
        ),
        if (!compact) const SizedBox(width: 54),
      ],
    ),
  );
}
