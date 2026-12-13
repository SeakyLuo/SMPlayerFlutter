import '../library/data/library_repository.dart';
import 'package:smplayer_flutter/src/remote/music_source_selector.dart';
import 'source_random_play.dart';
import 'package:smplayer_flutter/src/playback/source_quick_play.dart';
import 'package:smplayer_flutter/src/library/ui/library_load_failure.dart';
import 'package:smplayer_flutter/src/library/ui/library_scope_access.dart';
import 'dart:async';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'now_playing_gallery_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smplayer_flutter/src/app/shell_colors.dart';
import 'package:smplayer_flutter/src/app/loading_state.dart';
import 'package:smplayer_flutter/src/app/smplayer_vector_icons.dart';
import 'now_playing_view_switch.dart';
import 'package:smplayer_flutter/src/app/undoable_notification.dart';
import 'package:smplayer_flutter/src/app/workspace_app_bar_portal.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/data/library_models.dart';
import 'package:smplayer_flutter/src/library/data/library_providers.dart';
import 'package:smplayer_flutter/src/library/ui/command_bar.dart';
import 'package:smplayer_flutter/src/library/ui/menu_flyout.dart';
import 'package:smplayer_flutter/src/library/ui/menu_flyout_helpers.dart';
import 'package:smplayer_flutter/src/library/ui/multi_select_command_bar.dart';
import 'package:smplayer_flutter/src/library/ui/library_page_actions.dart';
import 'package:smplayer_flutter/src/library/ui/music_dialog.dart';
import 'package:smplayer_flutter/src/library/ui/page_selection_store.dart';
import 'package:smplayer_flutter/src/library/ui/song_display_helpers.dart';
import 'package:smplayer_flutter/src/platform/desktop_feature_service.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_model.dart';
import 'package:smplayer_flutter/src/playback/media_control_provider.dart';
import 'package:smplayer_flutter/src/playback/now_playing_gallery.dart';
import 'package:smplayer_flutter/src/playback/now_playing_queue_view.dart';
import 'package:smplayer_flutter/src/playback/playback_queue_actions.dart';
import 'package:smplayer_flutter/src/settings/settings_controller.dart';
import 'package:smplayer_flutter/src/settings/settings_model.dart'
    show NowPlayingDisplayMode;
import 'playlist_control_item.dart';

part 'now_playing_page_actions.dart';
part 'now_playing_page_query.dart';

const _queueScrollbarGutter = EdgeInsets.only(right: 8);

class NowPlayingPage extends ConsumerStatefulWidget {
  const NowPlayingPage({
    super.key,
    this.searchQuery = '',
    this.initialGallery = false,
    this.settingsController,
  });

  final String searchQuery;
  final bool initialGallery;
  final SettingsController? settingsController;

  @override
  ConsumerState<NowPlayingPage> createState() => _NowPlayingPageState();
}

class _NowPlayingPageState extends ConsumerState<NowPlayingPage> {
  static const quickPlayLimit = 100;

  final _selection = PageSelectionController<int>.stored('now-playing');
  final _listController = ScrollController();
  final _appBarPortalOwner = Object();
  String? _appBarPortalSignature;
  late final StateController<WorkspaceAppBarPortalEntry?> _appBarPortalNotifier;
  late bool _showGallery = _initialGallery;
  late int _galleryLocateRevision = 0;
  MusicDialogEntry? _songDialog;
  final _attemptedWindows = <int>{};
  LibraryDataQuery? _windowQuery;
  List<int> _queueReadIds = const [];

  bool get _initialGallery =>
      widget.initialGallery ||
      widget.settingsController?.snapshot.nowPlayingDisplayMode ==
          NowPlayingDisplayMode.gallery;

  @override
  void initState() {
    super.initState();
    _appBarPortalNotifier = ref.read(workspaceAppBarPortalProvider.notifier);
    _listController.addListener(_attemptedWindows.clear);
  }

  @override
  void didUpdateWidget(covariant NowPlayingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialGallery != widget.initialGallery) {
      _showGallery = _initialGallery;
      if (_showGallery) {
        _selection.cancel();
        _songDialog = null;
      }
    }
  }

  @override
  void dispose() {
    clearWorkspaceAppBarPortalOwnerAfterDispose(
      _appBarPortalNotifier,
      _appBarPortalOwner,
    );
    _listController.dispose();
    super.dispose();
  }

  void _syncAppBarPortal({
    required bool showPortal,
    required String routePath,
    required String title,
    required Widget content,
    required int queueLength,
    required int currentVisibleIndex,
    required bool libraryCommandsEnabled,
    required bool compact,
  }) {
    final signature =
        '$showPortal:$routePath:$title:$queueLength:$currentVisibleIndex:$libraryCommandsEnabled:$compact:$_showGallery:${_selection.multiSelect}';
    if (_appBarPortalSignature == signature) {
      return;
    }
    _appBarPortalSignature = signature;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final notifier = ref.read(workspaceAppBarPortalProvider.notifier);
      if (!showPortal) {
        if (notifier.state?.owner == _appBarPortalOwner) {
          notifier.state = null;
        }
        return;
      }
      notifier.state = WorkspaceAppBarPortalEntry(
        owner: _appBarPortalOwner,
        routePath: routePath,
        title: title,
        content: content,
      );
    });
  }

  void _updateNowPlayingPageState(VoidCallback update) => setState(update);

  @override
  Widget build(BuildContext context) {
    final loadingContent =
        _showGallery
            ? const NowPlayingGallerySkeleton()
            : const SmPlayerLoadingState();
    final queueOverride = ref.watch(nowPlayingQueueOverrideProvider);
    final contextValue = ref.watch(libraryContentDataProvider);
    if (!contextValue.hasValue) {
      return contextValue.hasError
          ? LibraryLoadFailure(
            onRetry: () => ref.invalidate(libraryLoadedDataProvider),
          )
          : loadingContent;
    }
    final queueSongIds =
        queueOverride ?? contextValue.requireValue.nowPlaying.songIds;
    final positions = _queueReadPositions(queueSongIds, _queueReadIds);
    if (positions == null) {
      _queueReadIds = queueSongIds;
    }
    final searchQuery = LibraryDataQuery(
      LibraryQueryKind.queue,
      songIds: _queueReadIds,
      text: widget.searchQuery,
    );
    final searchValue =
        widget.searchQuery.isEmpty
            ? AsyncData(_queueReadIds)
            : ref.watch(_queueSearchIdsProvider(searchQuery));
    if (!searchValue.hasValue) {
      return searchValue.hasError
          ? LibraryLoadFailure(
            onRetry: () => ref.invalidate(_queueSearchIdsProvider(searchQuery)),
          )
          : loadingContent;
    }
    final (
      matchingIndexes,
      visibleSongIds,
      readSongIds,
      readPositions,
    ) = _queueViewRows(
      queueSongIds,
      _queueReadIds,
      positions,
      widget.searchQuery.isEmpty ? null : searchValue.requireValue,
    );
    final query = LibraryDataQuery(
      LibraryQueryKind.queue,
      limit: 200,
      useSongIds: true,
      songIds: readSongIds,
    );
    if (_windowQuery != query) {
      _windowQuery = query;
      _attemptedWindows.clear();
    }
    final snapshotValue = ref.watch(libraryPagedQueryProvider(query));
    listenLibraryPageFailure(ref, query);
    ref.watch(libraryPlaylistOverridesProvider);
    ref.watch(libraryDeletedPlaylistIdsProvider);
    ref.watch(libraryPlaylistOrderProvider);
    final mediaState = ref.watch(
      mediaControlControllerProvider.select(
        (controller) => (
          trackId: controller.state.track.id,
          selectedQueueIndex: controller.state.selectedQueueIndex,
          isPlaying: controller.state.isPlaying,
        ),
      ),
    );
    final i18n = context.smPlayerI18n;
    final compact = MediaQuery.sizeOf(context).width <= 720;

    return snapshotValue.when(
      skipLoadingOnReload: true,
      skipError: true,
      loading: () => _NowPlayingPagePanel(child: loadingContent),
      error:
          (_, _) => _NowPlayingPagePanel(
            child: LibraryLoadFailure.forQuery(ref, query),
          ),
      data: (data) {
        final snapshot = _applyQueueSongOverrides(data);
        final visibleEntries = [
          for (final (index, readIndex) in readPositions.indexed)
            if (snapshot.songRows[readIndex] case final song?)
              (matchingIndexes[index], song),
        ];
        final queueSongs = [for (final (_, song) in visibleEntries) song];
        final songsById = {for (final song in queueSongs) song.id: song};
        final visibleQueueIndexes = matchingIndexes;
        final selectedVisibleQueueIndexes =
            visibleQueueIndexes.where(_selection.isSelected).toList();
        final selectedVisibleSongIds =
            selectedVisibleQueueIndexes
                .map((index) => queueSongIds[index])
                .toList();
        final currentVisibleIndex = _visibleCurrentQueueIndex(
          visibleSongIds,
          matchingIndexes,
          mediaState.trackId,
          mediaState.selectedQueueIndex,
        );
        final canLocateCurrent = currentVisibleIndex >= 0;
        final folders =
            snapshot.folders
                .map(
                  (folder) => MenuFlyoutFolder(
                    id: folder.id,
                    name: _displayPathName(folder.path),
                    path: folder.path,
                    parentId: folder.parentId,
                  ),
                )
                .toList();
        final effectivePlaylists = _effectivePlaylists(snapshot.playlists);
        final customPlaylists =
            effectivePlaylists
                .where((playlist) => !playlist.isBuiltIn)
                .map(
                  (playlist) => MultiSelectCommandBarPlaylist(
                    id: playlist.id,
                    name: playlist.name,
                    songIds: playlist.songIds,
                  ),
                )
                .toList();
        Future<void> playQueueTrack(LibrarySong song, int index) =>
            _playQueueTrack(song, queueSongIds, index);
        void removeQueueTrack(int index, LibrarySong song) =>
            _removeQueueIndex(queueSongIds, index, song);
        Future<void> openAddToPlaylist(BuildContext button, LibrarySong song) =>
            _showQueueAddToPlaylistMenu(
              button,
              song,
              customPlaylists,
              effectivePlaylists,
              songsById,
            );
        Future<void> openQueueMenu(
          Offset position,
          LibrarySong song,
          int index,
        ) => _showQueueContextMenu(
          position,
          song,
          queueSongIds,
          index,
          customPlaylists,
          folders,
          effectivePlaylists,
          songsById,
        );
        final addQueueToItem = buildAddToPlaylistMenuFlyoutItem(
          i18n: i18n,
          songIds: queueSongIds,
          playlists: customPlaylists,
          currentPlaylistName: i18n.t('common.nowPlaying'),
          includeFavorites: queueSongIds.isNotEmpty,
          onToggleFavorite:
              queueSongIds.isNotEmpty
                  ? () {
                    _addSongsToFavorites(queueSongIds, songsById);
                  }
                  : null,
          onCreatePlaylist: () {
            unawaited(
              createPlaylistWithSongs(
                context: context,
                ref: ref,
                i18n: i18n,
                playlists: _effectivePlaylists(snapshot.playlists),
                defaultName: getDefaultNewPlaylistName(
                  i18n,
                  _effectivePlaylists(snapshot.playlists),
                ),
                songIds: queueSongIds,
              ),
            );
          },
          onAddToPlaylist: (playlistId) async {
            await _addSongsToPlaylistWithUndo(
              playlistId,
              queueSongIds,
              _effectivePlaylists(snapshot.playlists),
              songsById,
            );
          },
        );
        final useWorkspaceAppBar = WorkspaceNavigationAppBarScope.of(context);
        final viewSwitch = nowPlayingViewSwitch(
          i18n: i18n,
          mode:
              _showGallery
                  ? NowPlayingDisplayMode.gallery
                  : NowPlayingDisplayMode.list,
          onChanged: _setDisplayMode,
        );
        final appBarOverflowItems =
            queueSongs.isEmpty
                ? const <MenuFlyoutItem>[]
                : [
                  if (addQueueToItem != null)
                    MenuFlyoutItem(
                      key: 'now-playing-appbar-add-to-playlist',
                      text: i18n.t('context.addToPlaylist'),
                      icon: FluentIcons.add_20_regular,
                      loadSubmenu: addQueueToItem.loadSubmenu,
                    ),
                  MenuFlyoutItem(
                    key: 'now-playing-appbar-multi-select',
                    text: i18n.t('common.multiSelect'),
                    icon: FluentIcons.multiselect_ltr_20_regular,
                    onPressed: _toggleMultiSelect,
                  ),
                  MenuFlyoutItem(
                    key: 'now-playing-appbar-clear-queue',
                    text: i18n.t('nowPlaying.clearQueue'),
                    icon: FluentIcons.broom_20_regular,
                    onPressed: () {
                      _clearQueue(queueSongIds);
                    },
                  ),
                  MenuFlyoutItem(
                    key: 'now-playing-appbar-locate-current',
                    text: i18n.t('nowPlaying.locateCurrent'),
                    icon: FluentIcons.headphones_20_regular,
                    disabled: !canLocateCurrent,
                    onPressed: () {
                      _locateCurrent(currentVisibleIndex);
                    },
                  ),
                  MenuFlyoutItem(
                    key: 'now-playing-appbar-view',
                    text: viewSwitch.label,
                    icon: viewSwitch.icon,
                    submenu: viewSwitch.overflowSubmenu,
                  ),
                ];
        final hasQueueCommands = queueSongs.isNotEmpty;
        final showQueueToolbar = hasQueueCommands || _showGallery;
        final appBarCommandBar =
            !showQueueToolbar
                ? const SizedBox.shrink()
                : CommandBar(
                  style: CommandBarStyleVariant.appBar,
                  overflowLabel: i18n.t('player.more'),
                  overflowItems: appBarOverflowItems,
                  children: [
                    if (hasQueueCommands) ...[
                      CommandBarButton(
                        icon: FluentIcons.play_20_regular,
                        label: i18n.t('nowPlaying.quickPlay'),
                        canOverflow: false,
                        showLabel: !compact,
                        onPressed: () => _quickPlay(),
                      ),
                      CommandBarButton(
                        iconWidget: const ShuffleIcon(),
                        useShuffleIcon: true,
                        label: i18n.t('nowPlaying.randomPlay'),
                        canOverflow: false,
                        showLabel: !compact,
                        onPressedWithContext: (buttonContext) {
                          _showShuffleMenu(
                            buttonContext: buttonContext,
                            queueSongs: queueSongs,
                          );
                        },
                      ),
                    ],
                    if (!hasQueueCommands) viewSwitch,
                  ],
                );
        _syncAppBarPortal(
          showPortal: true,
          routePath: '/now-playing',
          title:
              snapshot.showCount
                  ? i18n.t('nowPlaying.titleWithCount', {
                    'count': queueSongIds.length,
                  })
                  : i18n.t('common.nowPlaying'),
          content: appBarCommandBar,
          queueLength: queueSongIds.length,
          currentVisibleIndex: currentVisibleIndex,
          libraryCommandsEnabled: hasQueueCommands,
          compact: compact,
        );

        final multiSelectCommandBar = MultiSelectCommandBar(
          visible: _selection.multiSelect,
          bottomInset: multiSelectCommandBarShellBottomInset,
          selectedCount: selectedVisibleSongIds.length,
          showPlay: false,
          playlists: customPlaylists,
          addToSongIds: selectedVisibleSongIds,
          nowPlayingSongIds: queueSongIds,
          includeFavoritesInAddTo: selectedVisibleSongIds.isNotEmpty,
          removeLabel: i18n.t('nowPlaying.remove'),
          hideAfterOperation: snapshot.hideMultiSelectCommandBarAfterOperation,
          onToggleFavorite: () {
            _addSongsToFavorites(selectedVisibleSongIds, songsById);
          },
          onCreatePlaylist: () {
            unawaited(
              createPlaylistWithSongs(
                context: context,
                ref: ref,
                i18n: i18n,
                playlists: _effectivePlaylists(snapshot.playlists),
                defaultName: getDefaultNewPlaylistName(
                  i18n,
                  _effectivePlaylists(snapshot.playlists),
                ),
                songIds: selectedVisibleSongIds,
              ),
            );
          },
          onAddToPlaylist: (playlistId) async {
            await _addSongsToPlaylistWithUndo(
              playlistId,
              selectedVisibleSongIds,
              _effectivePlaylists(snapshot.playlists),
              songsById,
            );
          },
          onRemove:
              selectedVisibleSongIds.isEmpty
                  ? null
                  : () {
                    _removeSelectedQueueIndexes(
                      queueSongIds,
                      selectedVisibleQueueIndexes,
                      selectedVisibleSongIds,
                      songsById,
                    );
                    _clearSelection();
                  },
          onSelectAll: () {
            setState(() {
              _selection.selectAll(visibleQueueIndexes);
            });
          },
          onReverseSelection: () {
            setState(() {
              _selection.reverseSelection(visibleQueueIndexes);
            });
          },
          onClearSelection: () {
            setState(_selection.clearSelection);
          },
          onCancel: () {
            setState(_selection.cancel);
          },
        );

        return _NowPlayingPagePanel(
          overlay: multiSelectCommandBar,
          scrollbarGutter: _queueScrollbarGutter,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                children: [
                  if (!useWorkspaceAppBar && showQueueToolbar) ...[
                    Padding(
                      padding: _queueScrollbarGutter,
                      child: CommandBar(
                        overflowLabel: i18n.t('player.more'),
                        children: [
                          if (hasQueueCommands) ...[
                            CommandBarButton(
                              icon: FluentIcons.play_20_regular,
                              label: i18n.t('nowPlaying.quickPlay'),
                              showOverflowLoading: true,
                              onPressed: () => _quickPlay(),
                            ),
                            CommandBarButton(
                              iconWidget: const ShuffleIcon(),
                              useShuffleIcon: true,
                              label: i18n.t('nowPlaying.randomPlay'),
                              onPressedWithContext: (buttonContext) {
                                _showShuffleMenu(
                                  buttonContext: buttonContext,
                                  queueSongs: queueSongs,
                                );
                              },
                              onOverflowPressedWithContext: (buttonContext) {
                                unawaited(
                                  _showShuffleMenu(
                                    buttonContext: buttonContext,
                                    queueSongs: queueSongs,
                                  ),
                                );
                              },
                            ),
                          ],
                          if (queueSongs.isNotEmpty) ...[
                            CommandBarButton(
                              icon: FluentIcons.add_20_regular,
                              label: i18n.t('context.addToPlaylist'),
                              disabled: addQueueToItem == null,
                              onPressedWithContext: (buttonContext) {
                                if (addQueueToItem == null) {
                                  return;
                                }
                                showMenuFlyout(
                                  buttonContext,
                                  items: const [],
                                  loadItems:
                                      () => loadAddToMenuItems(
                                        buttonContext,
                                        addQueueToItem,
                                      ),
                                );
                              },
                              onOverflowPressedWithContext: (buttonContext) {
                                if (addQueueToItem == null) {
                                  return;
                                }
                                unawaited(
                                  showMenuFlyout(
                                    buttonContext,
                                    items: const [],
                                    loadItems:
                                        () => loadAddToMenuItems(
                                          buttonContext,
                                          addQueueToItem,
                                        ),
                                  ),
                                );
                              },
                            ),
                            CommandBarButton(
                              icon: FluentIcons.multiselect_ltr_20_regular,
                              label: i18n.t('common.multiSelect'),
                              active: _selection.multiSelect,
                              activeMatchesHover: true,
                              tooltip:
                                  _selection.multiSelect
                                      ? i18n.t('common.exitMultiSelectTooltip')
                                      : null,
                              onPressed: _toggleMultiSelect,
                            ),
                            CommandBarButton(
                              icon: FluentIcons.broom_20_regular,
                              label: i18n.t('nowPlaying.clearQueue'),
                              onPressed: () {
                                _clearQueue(queueSongIds);
                              },
                            ),
                            CommandBarButton(
                              icon: FluentIcons.headphones_20_regular,
                              label: i18n.t('nowPlaying.locateCurrent'),
                              disabled: !canLocateCurrent,
                              onPressed: () {
                                _locateCurrent(currentVisibleIndex);
                              },
                            ),
                          ],
                          viewSwitch,
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Expanded(
                    child:
                        _showGallery
                            ? NowPlayingGallery(
                              queueIds: visibleSongIds,
                              songsById: songsById,
                              currentVisibleIndex: currentVisibleIndex,
                              isPlaying: mediaState.isPlaying,
                              onFocusWindow: _galleryWindowLoader(
                                query,
                                readPositions,
                              ),
                              locateRevision: _galleryLocateRevision,
                              queueIndexes: matchingIndexes,
                              selectedIndexes:
                                  _selection.multiSelect
                                      ? _selection.selectedItems
                                      : null,
                              onToggleSelection: _toggleQueueSelection,
                              onRemoveQueueIndex: removeQueueTrack,
                              onPlayQueueTrack: playQueueTrack,
                              onOpenAddToPlaylist: openAddToPlaylist,
                              onOpenContextMenu: openQueueMenu,
                            )
                            : NowPlayingQueueView(
                              key: const PageStorageKey('now-playing-queue'),
                              queueSongs: queueSongs,
                              totalCount: matchingIndexes.length,
                              queueIndexAt: (index) => matchingIndexes[index],
                              songAt:
                                  (index) =>
                                      snapshot.songRows[readPositions[index]],
                              onAccessRow:
                                  (index) => _prefetchQueueRow(
                                    readPositions[index],
                                    query,
                                    snapshot,
                                  ),
                              visibleEntries: visibleEntries,
                              searchQuery: widget.searchQuery,
                              scrollController: _listController,
                              scrollbarGutter: _queueScrollbarGutter,
                              selectedQueueIndex: mediaState.selectedQueueIndex,
                              selectedTrackId: mediaState.trackId,
                              isPlaying: mediaState.isPlaying,
                              selectionMode: _selection.multiSelect,
                              isSelected: _selection.isSelected,
                              onReorderVisible: (oldIndex, newIndex) {
                                _moveVisibleQueueSongItem(
                                  queueSongIds,
                                  visibleQueueIndexes,
                                  oldIndex,
                                  newIndex,
                                );
                              },
                              onPlayQueueTrack: playQueueTrack,
                              onTogglePlayPause:
                                  ref
                                      .read(mediaControlControllerProvider)
                                      .onTogglePlayPause,
                              onToggleQueueSelection: _toggleQueueSelection,
                              onToggleFavorite: (song) async {
                                await setSongsFavoriteFromControl(ref, [
                                  song.id,
                                ], !song.favorite);
                              },
                              onOpenAddToPlaylist: openAddToPlaylist,
                              onRemoveQueueIndex: removeQueueTrack,
                              onOpenArtist: (artist) {
                                context.go(
                                  '/artists?artist=${Uri.encodeQueryComponent(artist)}',
                                );
                              },
                              onOpenAlbum: (album) {
                                context.go(
                                  '/albums?album=${Uri.encodeQueryComponent(album)}',
                                );
                              },
                              onOpenContextMenu: openQueueMenu,
                            ),
                  ),
                ],
              ),
              if (_songDialog case final dialog?)
                Padding(
                  padding: _queueScrollbarGutter,
                  child: MusicDialog(
                    onPlaySong: (songId) => playMusicDialogSong(ref, songId),
                    song: dialog.song,
                    initialMode: dialog.mode,
                    currentTrackId: mediaState.trackId,
                    isPlaying: mediaState.isPlaying,
                    onPlay:
                        ref
                            .read(mediaControlControllerProvider)
                            .onTogglePlayPause,
                    onReveal: _revealPath,
                    onSaved: () {
                      notifyLyricsSaved(ref, dialog.song.id);
                    },
                    onClose: () {
                      setState(() {
                        _songDialog = null;
                      });
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

bool _sameSongIds(List<int> left, List<int> right) {
  if (left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index += 1) {
    if (left[index] != right[index]) {
      return false;
    }
  }
  return true;
}

String _displayPathName(String path) {
  final normalized = path.replaceAll('\\', '/');
  final index = normalized.lastIndexOf('/');
  return index >= 0 ? normalized.substring(index + 1) : normalized;
}

class _NowPlayingPagePanel extends StatelessWidget {
  const _NowPlayingPagePanel({
    required this.child,
    this.overlay,
    this.scrollbarGutter = EdgeInsets.zero,
  });

  final Widget child;
  final Widget? overlay;
  final EdgeInsets scrollbarGutter;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width <= 720;
    final contentPadding =
        compact
            ? const EdgeInsets.fromLTRB(8, 0, 8, 0)
            : const EdgeInsets.fromLTRB(14, 12, 14, 24);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ShellThemeColors.of(context).workspaceSolidSurface,
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: contentPadding - scrollbarGutter,
            child: SizedBox.expand(child: child),
          ),
          if (overlay != null) Positioned.fill(child: overlay!),
        ],
      ),
    );
  }
}
