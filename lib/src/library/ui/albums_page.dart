import 'library_scope_access.dart';
import '../../playback/source_group_play.dart';
import 'package:smplayer_flutter/src/library/ui/library_load_failure.dart';
import '../../remote/music_source_providers.dart';
import '../../remote/music_source_selector.dart';
import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/loading_state.dart';
import '../../app/shell_colors.dart';
import '../../app/shell_models.dart';
import '../../app/smplayer_auto_hide_scrollbar.dart';
import '../../app/undoable_notification.dart';
import '../../app/workspace_app_bar_portal.dart';
import '../../i18n/app_i18n.dart';
import '../../playback/playback_queue_actions.dart';
import '../../playback/now_playing_gallery_stage.dart'
    show AlbumShelfCase, GalleryAlbum;
import '../data/library_models.dart';
import '../data/library_providers.dart';
import 'album_artwork_dialog.dart';
import 'album_cover_hero.dart';
import 'album_tile.dart';
import 'artists_page_model.dart';
import 'collection_grid_columns.dart';
import 'command_bar.dart';
import 'menu_flyout.dart';
import 'menu_flyout_helpers.dart';
import 'multi_select_command_bar.dart';
import 'headered_playlist_model.dart' show getNextPlaylistName;
import 'library_page_actions.dart';
import 'library_quick_jump_panel.dart';
import 'page_search_history_panel.dart';
import 'page_selection_store.dart';
import 'quick_jump_tooltip.dart';
import 'quick_jump_rail_column.dart';

part 'albums_page_model.dart';
part 'albums_page_data.dart';
part 'albums_page_app_bar.dart';
part 'albums_grid_delegate.dart';
part 'albums_shelf.dart';
part 'albums_toolbar.dart';
part 'albums_app_bar_actions.dart';
part 'albums_quick_jump.dart';
part 'albums_progress.dart';
part 'albums_page_panel.dart';
part 'albums_empty_state.dart';
part 'albums_colors.dart';
part 'albums_page_search_actions.dart';
part 'albums_page_selection_actions.dart';
part 'albums_page_menu_actions.dart';
part 'albums_page_playback_actions.dart';
part 'albums_page_quick_jump_actions.dart';

class AlbumsPage extends ConsumerStatefulWidget {
  const AlbumsPage({super.key, this.targetAlbumName});

  final String? targetAlbumName;

  @override
  ConsumerState<AlbumsPage> createState() => _AlbumsPageState();
}

class _AlbumsPageState extends ConsumerState<AlbumsPage> {
  var _searchDraft = '';
  var _searchQuery = '';
  var _searchFocused = false;
  var _appBarSearchOpen = false;
  var _sortCriterion = AlbumSortCriterion.defaultSort;
  AlbumSortCriterion? _syncedAlbumsSort;
  var _reverseDisplayOrder = false;
  var _processing = false;
  var _targetApplied = false;
  var _albumScrollTop = 0.0;
  Map<String, double> _albumSectionOffsetMap = const {};
  String? _albumQuickJumpTargetKey;
  var _albumQuickJumpJumping = false;
  var _albumQuickJumpPanelOpen = false;
  AlbumView? _albumArtPreview;
  Timer? _processingTimer;
  String? _selectionSource;
  final _selection = PageSelectionController<String>.stored('albums');
  final _albumGridScrollController = ScrollController();
  final _appBarPortalOwner = Object();
  String? _appBarPortalSignature;
  late final StateController<WorkspaceAppBarPortalEntry?> _appBarPortalNotifier;

  void _updateState(VoidCallback callback) {
    setState(callback);
  }

  @override
  void initState() {
    super.initState();
    _appBarPortalNotifier = ref.read(workspaceAppBarPortalProvider.notifier);
    _albumGridScrollController.addListener(_handleAlbumGridScroll);
  }

  @override
  void didUpdateWidget(AlbumsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.targetAlbumName != widget.targetAlbumName) {
      _targetApplied = false;
    }
  }

  @override
  void dispose() {
    _clearAppBarPortalOwner();
    _processingTimer?.cancel();
    _albumGridScrollController.removeListener(_handleAlbumGridScroll);
    _albumGridScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectionSource =
        ref.watch(selectedLibraryDataSourceProvider).source.deviceId;
    if (_selectionSource != selectionSource) {
      _selectionSource = selectionSource;
      _selection.cancel();
    }
    if (!TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context)!) {
      return const SizedBox.shrink();
    }
    final i18nValue = ref.watch(smPlayerI18nProvider);
    listenLibraryPageFailure(
      ref,
      const LibraryDataQuery(LibraryQueryKind.albumIndex),
    );
    final snapshotValue = ref.watch(
      browsingLibraryPageProvider(
        const LibraryDataQuery(LibraryQueryKind.albumIndex),
      ),
    );
    final songOverrides = ref.watch(librarySongOverridesProvider);

    if (i18nValue.isLoading) {
      return const _AlbumsPagePanel(child: _AlbumsLoadingGrid());
    }

    final i18n = i18nValue.valueOrNull;
    if (i18n == null) {
      return const _AlbumsPagePanel(child: _AlbumsLoadingGrid());
    }

    final useWorkspaceAppBar = WorkspaceNavigationAppBarScope.of(context);
    final compactIndex =
        useWorkspaceAppBar ||
        _useAlbumQuickJumpPanel(MediaQuery.sizeOf(context).width);

    return snapshotValue.when(
      skipLoadingOnReload: true,
      loading: () {
        _dismissAlbumQuickJumpAfterLayout();
        _syncAppBarPortal(
          showPortal: widget.targetAlbumName == null,
          routePath: '/albums',
          title: i18n.t('library.allAlbums'),
          i18n: i18n,
          searchSuggestions: const [],
          searchHistoryEntries: const [],
          showQuickJump: false,
        );
        return _AlbumsPagePanel(
          child: Column(
            children: [
              if (!useWorkspaceAppBar)
                _AlbumsToolbar(
                  searchDraft: _searchDraft,
                  searchHasText:
                      _searchDraft.isNotEmpty || _searchQuery.isNotEmpty,
                  sortCriterion: _sortCriterion,
                  multiSelect: _selection.multiSelect,
                  i18n: i18n,
                  searchFocused: _searchFocused,
                  searchSuggestions: const [],
                  searchHistoryEntries: const [],
                  onSearchChanged: (value) {
                    setState(() {
                      _searchDraft = value;
                    });
                  },
                  onSearchFocusChanged: _changeSearchFocus,
                  onSearchSubmitted: () {
                    _submitSearch();
                  },
                  onClearSearch: _clearSearch,
                  onSelectSearchSuggestion: _selectSearchQuery,
                  onRemoveRecentSearch: _removeRecentSearch,
                  onClearRecentSearches: _clearRecentSearches,
                  onChangeAlbumSort: _changeAlbumSort,
                  onToggleMultiSelect: _toggleMultiSelect,
                ),
              const Expanded(child: _AlbumsLoadingGrid()),
            ],
          ),
        );
      },
      error: (_, _) {
        _dismissAlbumQuickJumpAfterLayout();
        _syncAppBarPortal(
          showPortal: widget.targetAlbumName == null,
          routePath: '/albums',
          title: i18n.t('library.allAlbums'),
          i18n: i18n,
          searchSuggestions: const [],
          searchHistoryEntries: const [],
          showQuickJump: false,
        );
        return Padding(
          padding: const EdgeInsets.only(
            bottom: SmPlayerShellMetrics.playerTopRadius,
          ),
          child: LibraryLoadFailure.forQuery(
            ref,
            const LibraryDataQuery(LibraryQueryKind.albumIndex),
          ),
        );
      },
      data: (rawPage) {
        final rawSnapshot = rawPage;
        final libraryData = ref.watch(
          _albumsLibraryDataProvider((
            snapshot: rawSnapshot,
            songOverrides: songOverrides,
            i18n: i18n,
          )),
        );
        final snapshot = libraryData.snapshot;
        final albums = libraryData.albums;
        if (_syncedAlbumsSort != snapshot.albumsSort) {
          _sortCriterion = snapshot.albumsSort;
          _syncedAlbumsSort = snapshot.albumsSort;
          _reverseDisplayOrder = false;
        }

        if (!_targetApplied && widget.targetAlbumName != null) {
          _targetApplied = true;
          final target = Uri.decodeComponent(widget.targetAlbumName!);
          if (albums.any((album) => album.name == target)) {
            _searchDraft = target;
            _searchQuery = target;
          }
        }

        final visibleData = ref.watch(
          _visibleAlbumsProvider((
            albums: albums,
            criterion: _sortCriterion,
            searchQuery: _searchQuery,
            reverse: _reverseDisplayOrder,
            libraryIndex: i18n.libraryIndex,
          )),
        );
        final visibleAlbums = visibleData.albums;
        final showSections = visibleData.sections.isNotEmpty;
        final useQuickJumpPanel = showSections && compactIndex;
        final showQuickJumpRail = showSections && !compactIndex;
        final selectedAlbums =
            visibleAlbums
                .where((album) => _selection.isSelected(album.selectionKey))
                .toList();
        final selectedData =
            selectedAlbums.isEmpty
                ? null
                : watchLibraryScopeIds(
                  ref,
                  LibraryDataQuery(
                    LibraryQueryKind.album,
                    source:
                        ref
                            .read(selectedLibraryDataSourceProvider)
                            .source
                            .deviceId,
                    albumNames: [
                      for (final album in selectedAlbums)
                        if (album.unknownArtistGroup == null)
                          album.preferenceId,
                    ],
                    unknownAlbumArtistGroups: [
                      for (final album in selectedAlbums)
                        if (album.unknownArtistGroup case final group?) group,
                    ],
                  ),
                );
        final selectedSongIds = selectedData?.valueOrNull ?? const <int>[];
        final songsById = libraryData.songsById;
        final albumSearchSuggestions = ref.watch(
          _albumSearchSuggestionsProvider((
            albums: albums,
            searchDraft: _searchDraft,
          )),
        );
        final albumSearchHistoryEntries = latestSearchHistoryEntries(
          ref.watch(recentSearchesProvider).valueOrNull ??
              snapshot.recentSearches,
          SearchHistoryType.albums,
        );
        final customPlaylists =
            snapshot.playlists
                .where((playlist) => !playlist.isBuiltIn)
                .map(
                  (playlist) => MultiSelectCommandBarPlaylist(
                    id: playlist.id,
                    name: playlist.name,
                    songIds: playlist.songIds,
                  ),
                )
                .toList();
        if (!useQuickJumpPanel) {
          _dismissAlbumQuickJumpAfterLayout();
        }
        _syncAppBarPortal(
          showPortal: widget.targetAlbumName == null,
          routePath: '/albums',
          title: _allAlbumsTitle(snapshot, albums, i18n),
          i18n: i18n,
          searchSuggestions: albumSearchSuggestions,
          searchHistoryEntries: albumSearchHistoryEntries,
          showQuickJump: useQuickJumpPanel,
        );
        if (visibleAlbums.isEmpty) {
          return _AlbumsPagePanel(
            child: Column(
              children: [
                if (!useWorkspaceAppBar)
                  _AlbumsToolbar(
                    searchDraft: _searchDraft,
                    searchHasText:
                        _searchDraft.isNotEmpty || _searchQuery.isNotEmpty,
                    sortCriterion: _sortCriterion,
                    multiSelect: _selection.multiSelect,
                    i18n: i18n,
                    searchFocused: _searchFocused,
                    searchSuggestions: albumSearchSuggestions,
                    searchHistoryEntries: albumSearchHistoryEntries,
                    onSearchChanged: (value) {
                      setState(() {
                        _searchDraft = value;
                      });
                    },
                    onSearchFocusChanged: _changeSearchFocus,
                    onSearchSubmitted: () {
                      _submitSearch();
                    },
                    onClearSearch: _clearSearch,
                    onSelectSearchSuggestion: _selectSearchQuery,
                    onRemoveRecentSearch: _removeRecentSearch,
                    onClearRecentSearches: _clearRecentSearches,
                    onChangeAlbumSort: _changeAlbumSort,
                    onToggleMultiSelect: _toggleMultiSelect,
                  ),
                Expanded(
                  child:
                      _processing
                          ? const _AlbumsLoadingGrid()
                          : LayoutBuilder(
                            builder: (context, constraints) {
                              return Align(
                                alignment: Alignment.topLeft,
                                child: SizedBox(
                                  width: constraints.maxWidth,
                                  child: _AlbumsEmptyState(
                                    title:
                                        _searchQuery.isEmpty
                                            ? i18n.t('collection.noAlbums')
                                            : i18n.t('albums.noMatch'),
                                    message:
                                        _searchQuery.isEmpty
                                            ? i18n.t('collection.scanFirst')
                                            : i18n.t('albums.noMatchCopy'),
                                  ),
                                ),
                              );
                            },
                          ),
                ),
              ],
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 720;
            final mobileColumns = _mobileAlbumColumns(context);
            final mobileGrid = mobileColumns != null;
            if (compact && _selection.multiSelect) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  setState(_selection.cancel);
                }
              });
            }
            final railGap =
                mobileGrid || compact
                    ? _albumCompactGridShellGap
                    : _albumGridShellGap;
            final gridWidth =
                constraints.maxWidth -
                _albumsPagePadding(context).horizontal -
                (showQuickJumpRail ? _albumQuickJumpWidth + railGap : 0);
            final gridPadding =
                mobileGrid
                    ? _albumMobileGridPadding
                    : EdgeInsets.fromLTRB(
                      14,
                      8,
                      8,
                      _selection.multiSelect
                          ? multiSelectCommandBarScrollSpacer
                          : 28,
                    );
            final columns =
                mobileColumns ??
                ((gridWidth - gridPadding.horizontal + _albumColumnGap) /
                        (_albumTileTrackWidth + _albumColumnGap))
                    .floor()
                    .clamp(1, 12);
            final shelfPadding = gridPadding.copyWith(left: 12, right: 12);
            final shelfMetrics = _AlbumShelfMetrics(
              width: gridWidth - shelfPadding.horizontal,
              columns: columns,
              caseSizeLimit:
                  mobileGrid ? double.infinity : _albumTileTrackWidth,
              textScaler: MediaQuery.textScalerOf(context),
            );
            final sectionOffsets = _albumSectionOffsets(
              visibleData.sections,
              columns: shelfMetrics.columns,
              rowHeight: shelfMetrics.rowHeight,
              topPadding: shelfPadding.top,
            );
            _albumSectionOffsetMap = sectionOffsets;
            final activeKey =
                showSections ? _getActiveAlbumQuickJumpKey(sectionOffsets) : '';
            final enabledKeys = sectionOffsets.keys.toSet();
            void jumpToSection(String key) {
              _jumpToAlbumKey(key, sectionOffsets[key]!);
            }

            return _AlbumsPagePanel(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Column(
                    children: [
                      if (!useWorkspaceAppBar)
                        _AlbumsToolbar(
                          quickJump:
                              useQuickJumpPanel
                                  ? _buildAlbumQuickJumpToggle(i18n)
                                  : null,
                          searchDraft: _searchDraft,
                          searchHasText:
                              _searchDraft.isNotEmpty ||
                              _searchQuery.isNotEmpty,
                          sortCriterion: _sortCriterion,
                          multiSelect: _selection.multiSelect,
                          i18n: i18n,
                          searchFocused: _searchFocused,
                          searchSuggestions: albumSearchSuggestions,
                          searchHistoryEntries: albumSearchHistoryEntries,
                          onSearchChanged: (value) {
                            setState(() {
                              _searchDraft = value;
                            });
                          },
                          onSearchFocusChanged: _changeSearchFocus,
                          onSearchSubmitted: () {
                            _submitSearch();
                          },
                          onClearSearch: _clearSearch,
                          onSelectSearchSuggestion: _selectSearchQuery,
                          onRemoveRecentSearch: _removeRecentSearch,
                          onClearRecentSearches: _clearRecentSearches,
                          onChangeAlbumSort: _changeAlbumSort,
                          onToggleMultiSelect: _toggleMultiSelect,
                        ),
                      if (_processing)
                        const _AlbumsProgress(key: ValueKey('Albums.Progress')),
                      Expanded(
                        child: Row(
                          children: [
                            if (showQuickJumpRail) ...[
                              _AlbumsQuickJump(
                                activeKey: activeKey,
                                keys: visibleData.indexKeys,
                                enabledKeys: enabledKeys,
                                i18n: i18n,
                                onJump: jumpToSection,
                              ),
                              SizedBox(width: railGap),
                            ],
                            Expanded(
                              child: _AlbumsShelf(
                                i18n: i18n,
                                controller: _albumGridScrollController,
                                albums: visibleAlbums,
                                sections: visibleData.sections,
                                metrics: shelfMetrics,
                                padding: shelfPadding,
                                multiSelect: _selection.multiSelect,
                                isSelected:
                                    (album) => _selection.isSelected(
                                      album.selectionKey,
                                    ),
                                onSelect: (album) {
                                  if (_selection.multiSelect) {
                                    _toggleAlbumSelection(album.selectionKey);
                                  } else {
                                    _openAlbum(album.coverTransition);
                                  }
                                },
                                onPlay: (album) {
                                  unawaited(_playAlbumSummary(album));
                                },
                                onAdd:
                                    (album, position) => _showAlbumAddToMenu(
                                      position,
                                      album,
                                      customPlaylists,
                                      snapshot,
                                      i18n,
                                    ),
                                onContextMenu: (album, position) {
                                  unawaited(
                                    _showAlbumContextMenu(
                                      position,
                                      album,
                                      customPlaylists,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (useQuickJumpPanel)
                    LibraryQuickJumpPanel(
                      keyPrefix: 'Albums',
                      visible: _albumQuickJumpPanelOpen,
                      activeKey: activeKey,
                      keys: visibleData.indexKeys,
                      enabledKeys: enabledKeys,
                      i18n: i18n,
                      underWorkspaceAppBar: useWorkspaceAppBar,
                      onDismiss: _closeAlbumQuickJump,
                      onJump: jumpToSection,
                    ),
                  MultiSelectCommandBar(
                    visible: _selection.multiSelect,
                    bottomInset: multiSelectCommandBarShellBottomInset,
                    horizontalBleed: 24,
                    selectedCount: selectedAlbums.length,
                    loading: selectedData?.isLoading ?? false,
                    enabled: !(selectedData?.hasError ?? false),
                    playlists: customPlaylists,
                    addToSongIds: selectedSongIds,
                    nowPlayingSongIds: snapshot.nowPlaying.songIds,
                    includeNowPlayingInAddTo: true,
                    includeFavoritesInAddTo: hasNotFavoriteSongs(
                      selectedSongIds,
                      songsById,
                    ),
                    onAddToNowPlaying:
                        selectedSongIds.isEmpty
                            ? null
                            : () {
                              _addSongsToNowPlayingWithUndo(selectedSongIds);
                              _hideSelectionAfterOperation(
                                snapshot
                                    .hideMultiSelectCommandBarAfterOperation,
                              );
                            },
                    onToggleFavorite:
                        selectedSongIds.isEmpty
                            ? null
                            : () {
                              _setSongsFavoriteWithUndo(selectedSongIds, true);
                              _hideSelectionAfterOperation(
                                snapshot
                                    .hideMultiSelectCommandBarAfterOperation,
                              );
                            },
                    onCreatePlaylist:
                        selectedSongIds.isEmpty
                            ? null
                            : () async {
                              await createPlaylistWithSongs(
                                context: context,
                                ref: ref,
                                i18n: i18n,
                                playlists: snapshot.playlists,
                                defaultName: getNextPlaylistName(
                                  i18n.t('common.albums'),
                                  snapshot.playlists,
                                ),
                                songIds: selectedSongIds,
                              );
                              if (mounted) {
                                _hideSelectionAfterOperation(
                                  snapshot
                                      .hideMultiSelectCommandBarAfterOperation,
                                );
                              }
                            },
                    onPlay:
                        selectedSongIds.isEmpty
                            ? null
                            : () {
                              _playSongIds(selectedSongIds);
                              _hideSelectionAfterOperation(
                                snapshot
                                    .hideMultiSelectCommandBarAfterOperation,
                              );
                            },
                    onAddToPlaylist: (playlistId) async {
                      await _addSongsToPlaylistWithUndo(
                        playlistId,
                        selectedSongIds,
                      );
                      _hideSelectionAfterOperation(
                        snapshot.hideMultiSelectCommandBarAfterOperation,
                      );
                    },
                    onSelectAll: () {
                      setState(() {
                        _selection.selectAll(
                          visibleAlbums.map((album) => album.selectionKey),
                        );
                      });
                    },
                    onReverseSelection: () {
                      setState(() {
                        _selection.reverseSelection(
                          visibleAlbums.map((album) => album.selectionKey),
                        );
                      });
                    },
                    onClearSelection: () {
                      setState(_selection.clearSelection);
                    },
                    onCancel: () {
                      setState(_selection.cancel);
                    },
                  ),
                  if (_albumArtPreview case final album?)
                    AlbumArtworkDialog(
                      albumName: album.name,
                      artworkUrl: album.artworkSong!.thumbnailPath,
                      songId: album.artworkSong!.id,
                      albumQuery:
                          album.unknownArtistGroup == null
                              ? null
                              : album.collectionQuery,
                      onClose: () {
                        setState(() {
                          _albumArtPreview = null;
                        });
                      },
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
