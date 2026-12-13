part of 'artists_page.dart';

// The compact detail replaces the list, so its next ScrollPosition must
// start at the same offset used by the letter index.
class _ArtistListController extends ScrollController {
  _ArtistListController() : super(keepScrollOffset: false);

  @override
  double initialScrollOffset = 0;
}

double _artistsPageWorkspaceWidth(BuildContext context) {
  final windowWidth = MediaQuery.sizeOf(context).width;
  final navigationMode = SmPlayerShellMetrics.navigationModeForWidth(
    windowWidth,
  );
  return navigationMode == SmPlayerNavigationMode.minimal
      ? windowWidth
      : windowWidth - SmPlayerShellMetrics.collapsedSidebarWidth;
}

bool _isArtistsPageCompactWorkspace(BuildContext context) {
  return _artistsPageWorkspaceWidth(context) <= 720;
}

void _listenForArtistsListRequests(_ArtistsPageState state) {
  state.ref.listen(artistsListRequestProvider, (_, _) {
    if (state._selectedArtistName.isEmpty) {
      return;
    }
    // ignore: invalid_use_of_protected_member
    state.setState(() {
      state._selectedArtistName = '';
      state._selection.cancel();
    });
  });
}

void _clearArtistsAppBarPortalOwner(_ArtistsPageState state) {
  clearWorkspaceAppBarPortalOwnerAfterDispose(
    state._appBarPortalNotifier,
    state._appBarPortalOwner,
  );
}

void _syncArtistsAppBarPortal(
  _ArtistsPageState state, {
  required bool showPortal,
  required String routePath,
  required Widget content,
  required String compactTitle,
  String? titleTooltip,
  required String layoutSignature,
  required int searchSuggestionCount,
  required int searchHistoryCount,
  Widget? bottomContent,
}) {
  final brightness = Theme.of(state.context).brightness;
  final signature =
      '$showPortal:$routePath:$layoutSignature:$brightness:${state._appBarSearchOpen}:${state._artistSearch}:${state._artistSearchFocused}:${state._artistSortCriterion}:${state._reverseArtistDisplayOrder}:$compactTitle:$titleTooltip:$searchSuggestionCount:$searchHistoryCount:${bottomContent != null}';
  if (state._appBarPortalSignature == signature) {
    return;
  }
  state._appBarPortalSignature = signature;

  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!state.mounted) {
      return;
    }
    final notifier = state.ref.read(workspaceAppBarPortalProvider.notifier);
    if (!showPortal) {
      if (notifier.state?.owner == state._appBarPortalOwner) {
        notifier.state = null;
      }
      return;
    }
    notifier.state = WorkspaceAppBarPortalEntry(
      owner: state._appBarPortalOwner,
      routePath: routePath,
      content: content,
      title: compactTitle.isEmpty ? null : compactTitle,
      titleTooltip: titleTooltip,
      bottomContent: bottomContent,
      replacesTitle: state._appBarSearchOpen,
    );
  });
}

void _recordLoadingArtistSearchForArtistsPage(_ArtistsPageState state) {
  final query = state._artistSearch.trim();
  if (query.isEmpty) {
    return;
  }

  final recentSearches = state.ref.read(recentSearchesProvider.notifier);
  unawaited(
    state.ref
        .read(libraryRepositoryProvider)
        .addRecentSearch(query, SearchHistoryType.artists)
        .then((entry) {
          if (entry != null) {
            return recentSearches.record(entry);
          }
        }),
  );
}

void _changeArtistSearchFocusForArtistsPage(
  _ArtistsPageState state,
  bool focused,
) {
  // ignore: invalid_use_of_protected_member
  state.setState(() {
    state._artistSearchFocused = focused;
  });
}

void _removeArtistRecentSearchForArtistsPage(
  _ArtistsPageState state,
  int entryId,
) {
  final recentSearches = state.ref.read(recentSearchesProvider.notifier);
  unawaited(
    state.ref
        .read(libraryRepositoryProvider)
        .removeRecentSearches([entryId])
        .then((_) {
          return recentSearches.remove([entryId]);
        }),
  );
}

void _clearArtistRecentSearchesForArtistsPage(_ArtistsPageState state) {
  final entryIds =
      state.ref
          .read(recentSearchesProvider)
          .value!
          .where((entry) => entry.type == SearchHistoryType.artists)
          .map((entry) => entry.id)
          .toList();
  final recentSearches = state.ref.read(recentSearchesProvider.notifier);
  unawaited(
    state.ref
        .read(libraryRepositoryProvider)
        .removeRecentSearches(entryIds)
        .then((_) {
          return recentSearches.remove(entryIds);
        }),
  );
}

void _openArtistDetailForArtistsPage(
  _ArtistsPageState state,
  String artistName,
) {
  // ignore: invalid_use_of_protected_member
  state.setState(() {
    state._selectedArtistName = artistName;
    state._selection.cancel();
  });
  state._recordBrowseAfterFrame(artistName);
  if (_isArtistsPageCompactWorkspace(state.context)) {
    state._pendingOpenedArtistRoute = artistName;
    state.context.go('/artists?artist=${Uri.encodeQueryComponent(artistName)}');
  }
  if (state._artistDetailController.hasClients) {
    state._artistDetailController.jumpTo(0);
  }
}

void _jumpToArtistKeyForArtistsPage(
  _ArtistsPageState state,
  Map<String, int> artistQuickJumpMap,
  String key,
) {
  final targetIndex = artistQuickJumpMap[key];
  if (targetIndex == null) {
    return;
  }

  // ignore: invalid_use_of_protected_member
  state.setState(() {
    state._artistQuickJumpPinnedKey = key;
    state._artistQuickJumpJumping = true;
  });
  state._artistListController.jumpTo(targetIndex * artistRowHeight);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (state.mounted) {
      // ignore: invalid_use_of_protected_member
      state.setState(() {
        state._artistQuickJumpJumping = false;
      });
    }
  });
}

void _scrollToArtistForArtistsPage(_ArtistsPageState state, String artistName) {
  final snapshot =
      state.ref
          .read(
            browsingLibraryPageProvider(
              const LibraryDataQuery(LibraryQueryKind.artistIndex),
            ),
          )
          .value!;
  final i18n = state.ref.read(smPlayerI18nProvider).valueOrNull!;
  final artistGroups = state._readArtistGroups(snapshot, i18n);
  final artistIndex = artistGroups.indexWhere(
    (artist) => artist.name == artistName,
  );
  if (artistIndex < 0 || !state._artistListController.hasClients) {
    return;
  }

  state._artistListController.animateTo(
    artistIndex * artistRowHeight,
    duration: const Duration(milliseconds: 180),
    curve: Curves.easeOutCubic,
  );
}

void _locateArtistForArtistsPage(_ArtistsPageState state, String artistName) {
  void triggerHighlight() {
    // ignore: invalid_use_of_protected_member
    state.setState(() {
      state._locatedArtistName = artistName;
      state._locateArtistPulse += 1;
    });
  }

  final currentUri = GoRouterState.of(state.context).uri;
  final shouldOpenArtistList =
      currentUri.path != '/artists' ||
      currentUri.queryParameters.containsKey('artist');
  if (!shouldOpenArtistList) {
    triggerHighlight();
    state._scrollToArtist(artistName);
    return;
  }

  // ignore: invalid_use_of_protected_member
  state.setState(() {
    state._selectedArtistName = '';
    state._selection.cancel();
  });
  state.context.go('/artists');
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (state.mounted) {
      triggerHighlight();
      state._scrollToArtist(artistName);
    }
  });
}

void _handleArtistListScrollForArtistsPage(_ArtistsPageState state) {
  if (state._artistListController.positions.length != 1) {
    return;
  }
  final nextScrollTop = state._artistListController.offset;
  if (nextScrollTop == state._artistListController.initialScrollOffset) {
    return;
  }

  // ignore: invalid_use_of_protected_member
  state.setState(() {
    state._artistListController.initialScrollOffset = nextScrollTop;
    if (!state._artistQuickJumpJumping) {
      state._artistQuickJumpPinnedKey = null;
    }
  });
}

String _getActiveArtistQuickJumpKeyForArtistsPage(
  _ArtistsPageState state,
  List<ArtistGroup> visibleArtists,
  ArtistSortCriterion sortCriterion, {
  required LibraryIndex libraryIndex,
}) {
  if (visibleArtists.isEmpty) {
    return '';
  }
  if (state._artistQuickJumpPinnedKey case final key?) {
    return key;
  }

  final activeIndex = min(
    visibleArtists.length - 1,
    max(
      0,
      (state._artistListController.initialScrollOffset / artistRowHeight)
          .floor(),
    ),
  );
  return getArtistQuickJumpBucketForSort(
    visibleArtists[activeIndex],
    sortCriterion,
    libraryIndex: libraryIndex,
  );
}

Future<void> _showGroupContextMenuForArtistsPage(
  _ArtistsPageState state, {
  required Offset position,
  required _ArtistGroupMenuType type,
  required String label,
  required List<LibrarySong> songs,
  bool showLocateArtist = false,
  String? unknownArtistGroup,
}) => showMenuFlyout(
  state.context,
  position: position,
  items: const [],
  loadItems: () async {
    final i18n = state.context.smPlayerI18n;
    final snapshot = state.ref.read(libraryContentDataProvider).value!;
    final source = state.ref.read(selectedLibraryDataSourceProvider);
    final songIds = await source.resolveSongIds(
      LibraryDataQuery(
        type == _ArtistGroupMenuType.artist
            ? LibraryQueryKind.artist
            : LibraryQueryKind.album,
        artists:
            type == _ArtistGroupMenuType.artist
                ? [label == i18n.t('common.artistUnknown') ? '' : label]
                : const [],
        album: label == i18n.t('common.albumUnknown') ? '' : label,
        unknownAlbumArtistGroups: [
          if (unknownArtistGroup != null) unknownArtistGroup,
        ],
      ),
    );
    if (!state.mounted) return const [];
    final customLibraryPlaylists =
        state.ref
            .read(currentLibraryPlaylistsProvider)
            .where(
              (playlist) =>
                  !playlist.isBuiltIn &&
                  playlist.source == source.source &&
                  canEditPlaylist(playlist),
            )
            .toList();
    final customPlaylists =
        customLibraryPlaylists
            .map(
              (playlist) => MultiSelectCommandBarPlaylist(
                id: playlist.id,
                name: playlist.name,
                songIds: playlist.songIds,
              ),
            )
            .toList();
    final notFavoriteIds = songIds;
    final addToItem = buildAddToPlaylistMenuFlyoutItem(
      i18n: i18n,
      songIds: songIds,
      playlists: customPlaylists,
      includeNowPlaying: shouldShowNowPlayingAddToTarget(
        songIds: songIds,
        nowPlayingSongIds: snapshot.nowPlaying.songIds,
        isNowPlayingContext: false,
      ),
      includeFavorites: notFavoriteIds.isNotEmpty,
      onAddToNowPlaying: () async {
        await addSongsToNowPlayingWithUndo(
          context: state.context,
          ref: state.ref,
          i18n: i18n,
          songIds: songIds,
        );
      },
      onToggleFavorite:
          notFavoriteIds.isEmpty
              ? null
              : () {
                setSongsFavoriteWithUndo(
                  context: state.context,
                  ref: state.ref,
                  i18n: i18n,
                  songIds: notFavoriteIds,
                  favorite: true,
                );
              },
      onCreatePlaylist: () async {
        await createPlaylistWithSongs(
          context: state.context,
          ref: state.ref,
          i18n: i18n,
          playlists: customLibraryPlaylists,
          defaultName: label,
          songIds: songIds,
        );
      },
      onAddToPlaylist: (playlistId) async {
        await addSongsToPlaylistWithUndo(
          context: state.context,
          ref: state.ref,
          i18n: i18n,
          playlistId: playlistId,
          songIds: songIds,
        );
      },
    );

    return [
      MenuFlyoutItem(
        key: 'shuffle',
        text: i18n.t('nowPlaying.randomPlay'),
        useShuffleIcon: true,
        onPressed: () {
          state._playShuffledSongIds(
            songIds,
            artistName: type == _ArtistGroupMenuType.artist ? label : null,
            albumName:
                type == _ArtistGroupMenuType.album && unknownArtistGroup == null
                    ? label
                    : null,
          );
        },
      ),
      if (addToItem != null) addToItem,
      MenuFlyoutItem(
        key: type == _ArtistGroupMenuType.artist ? 'multi-select' : 'select',
        text:
            type == _ArtistGroupMenuType.artist
                ? i18n.t('common.multiSelect')
                : i18n.t('context.select'),
        icon: FluentIcons.multiselect_ltr_20_regular,
        onPressed: () {
          // ignore: invalid_use_of_protected_member
          state.setState(() {
            if (type == _ArtistGroupMenuType.artist) {
              state._selection.enterMultiSelect();
              state._selection.clearSelection();
            } else {
              state._selection.selectAll(songIds);
            }
          });
        },
      ),
      if (unknownArtistGroup == null)
        state._buildGroupPreferenceMenuItem(
          i18n,
          type,
          label,
          source.source.deviceId,
        ),
      if (type == _ArtistGroupMenuType.artist && showLocateArtist)
        MenuFlyoutItem(
          key: 'locate-artist',
          text: i18n.t('artists.locateArtist'),
          icon: FluentIcons.apps_list_detail_20_regular,
          onPressed: () {
            state._locateArtist(label);
          },
        ),
      if (type == _ArtistGroupMenuType.album)
        MenuFlyoutItem(
          key: 'see-album',
          text: i18n.t('context.seeAlbum'),
          useAlbumIcon: true,
          onPressed: () {
            state.context.go(
              albumDetailLocation(
                label,
                unknownArtistGroup: unknownArtistGroup,
              ),
            );
          },
        ),
    ];
  },
);

MenuFlyoutItem _buildGroupPreferenceMenuItemForArtistsPage(
  _ArtistsPageState state,
  SmPlayerI18n i18n,
  _ArtistGroupMenuType type,
  String label,
  String device,
) {
  final preferenceType =
      type == _ArtistGroupMenuType.artist ? 'artist' : 'album';
  return buildPreferenceMenuFlyoutItem(
    i18n: i18n,
    key: 'preference',
    preferenceLevel: null,
    loadPreferenceLevel:
        () => state.ref
            .read(libraryRepositoryProvider)
            .getPreferenceLevel(preferenceType, label, source: device),
    onUndoPreference:
        () => state.ref
            .read(libraryRepositoryProvider)
            .removePreferenceItem(preferenceType, label, source: device),
    onSetPreference: (level) async {
      await state.ref
          .read(libraryRepositoryProvider)
          .addPreferenceItem(
            preferenceType,
            label,
            label,
            level,
            source: device,
          );
    },
  );
}

Future<void> _showSongContextMenuForArtistsPage(
  _ArtistsPageState state,
  Offset position,
  LibrarySong song,
  List<int> queueSongIds,
  List<MultiSelectCommandBarPlaylist> playlists,
) async {
  final i18n = state.context.smPlayerI18n;
  final snapshot = state.ref.read(libraryContentDataProvider).value!;
  final mediaState = state.ref.read(mediaControlControllerProvider).state;
  final currentTrackId = mediaState.track.id;
  await showMenuFlyout(
    state.context,
    position: position,
    items: buildMusicMenuFlyoutItems(
      i18n: i18n,
      songId: song.id,
      songTitle: song.title,
      isFavorite: song.favorite,
      isCurrentTrack: song.id == currentTrackId,
      isPlaying: mediaState.isPlaying,
      currentTrackId: currentTrackId,
      nowPlayingSongIds: snapshot.nowPlaying.songIds,
      songPath: song.path,
      playlists: playlists,
      loadPreferenceLevel:
          () => state.ref
              .read(libraryRepositoryProvider)
              .getPreferenceLevel('song', '${song.id}'),
      onUndoPreference:
          () => state.ref
              .read(libraryRepositoryProvider)
              .removePreferenceItem('song', '${song.id}'),
      onPlay: () {
        state._moveToMusicOrPlay(song.id);
      },
      onTogglePlayPause:
          state.ref.read(mediaControlControllerProvider).onTogglePlayPause,
      onPlayNext: () {
        state._playNext(song.id);
      },
      onAddToNowPlaying: () async {
        await addSongsToNowPlayingWithUndo(
          context: state.context,
          ref: state.ref,
          i18n: i18n,
          songIds: [song.id],
        );
      },
      onRequestCreatePlaylist: () {
        unawaited(_requestSongContextPlaylistForArtistsPage(state, i18n, song));
      },
      onCreatePlaylist: () async {
        await createPlaylistAndSync(
          context: state.context,
          ref: state.ref,
          i18n: i18n,
          name: song.title,
          songIds: [song.id],
        );
      },
      onAddToPlaylist: (playlistId) async {
        await addSongsToPlaylistWithUndo(
          context: state.context,
          ref: state.ref,
          i18n: i18n,
          playlistId: playlistId,
          songIds: [song.id],
        );
      },
      onRemove: () {},
      onSelect: () {
        // ignore: invalid_use_of_protected_member
        state.setState(() {
          state._selection.enterMultiSelect();
          state._selection.selectSingle(song.id);
        });
      },
      onToggleFavorite: () async {
        await setSongsFavoriteWithUndo(
          context: state.context,
          ref: state.ref,
          i18n: i18n,
          songIds: [song.id],
          favorite: true,
        );
      },
      onSetPreference: (level) async {
        await state.ref
            .read(libraryRepositoryProvider)
            .addPreferenceItem('song', '${song.id}', song.title, level);
      },
      onDelete: () {
        requestDeleteSongFromDisk(
          context: state.context,
          ref: state.ref,
          i18n: i18n,
          song: song,
        );
      },
      onSeeArtist: () {
        final artists = getSongArtists(song);
        final artist =
            artists.isEmpty ? i18n.t('common.artistUnknown') : artists.first;
        state.context.go('/artists?artist=${Uri.encodeQueryComponent(artist)}');
      },
      onSeeAlbum: () {
        state.context.go(
          '/albums?album=${Uri.encodeQueryComponent(displayAlbum(song, i18n))}',
        );
      },
      onSeeMusicInfo: () {
        state._openMusicDialog(song, SongDialogMode.properties);
      },
      onSeeLyrics: () {
        state._openMusicDialog(song, SongDialogMode.lyrics);
      },
      onSeeAlbumArt: () {
        state._openMusicDialog(song, SongDialogMode.albumArt);
      },
      onLocateLocal: () => locateSongInLocal(state.context, song.id),
      onSeeLocal: () {
        unawaited(revealItemInFolder(song.path));
      },
    ),
  );
}

Future<void> _requestSongContextPlaylistForArtistsPage(
  _ArtistsPageState state,
  SmPlayerI18n i18n,
  LibrarySong song,
) async {
  final context = state.context;
  await Future<void>.delayed(Duration.zero);
  if (!context.mounted) {
    return;
  }
  final name = await showSmPlayerInputDialog(
    context: context,
    i18n: i18n,
    title: i18n.t('playlists.createNew'),
    defaultValue: song.title,
    placeholder: i18n.t('playlists.namePlaceholder'),
    confirmText: i18n.t('playlists.create'),
  );
  if (name == null || !context.mounted) {
    return;
  }
  await createPlaylistAndSync(
    context: context,
    ref: state.ref,
    i18n: i18n,
    name: name,
    songIds: [song.id],
  );
}

Future<void> _showSongAddToMenuForArtistsPage(
  _ArtistsPageState state,
  BuildContext buttonContext,
  LibrarySong song,
) async {
  final snapshot = state.ref.read(libraryContentDataProvider).value!;
  final customLibraryPlaylists =
      state.ref
          .read(currentLibraryPlaylistsProvider)
          .where((playlist) => !playlist.isBuiltIn && canEditPlaylist(playlist))
          .toList();
  final i18n = state.context.smPlayerI18n;
  final playlists =
      customLibraryPlaylists
          .map(
            (playlist) => MultiSelectCommandBarPlaylist(
              id: playlist.id,
              name: playlist.name,
              songIds: playlist.songIds,
            ),
          )
          .toList();
  final addToItem = buildAddToPlaylistMenuFlyoutItem(
    i18n: i18n,
    songIds: [song.id],
    playlists: playlists,
    includeNowPlaying: shouldShowNowPlayingAddToTarget(
      songIds: [song.id],
      nowPlayingSongIds: snapshot.nowPlaying.songIds,
      isNowPlayingContext: false,
    ),
    includeFavorites: !song.favorite,
    onAddToNowPlaying: () async {
      await addSongsToNowPlayingWithUndo(
        context: state.context,
        ref: state.ref,
        i18n: i18n,
        songIds: [song.id],
      );
    },
    onToggleFavorite:
        song.favorite
            ? null
            : () {
              setSongsFavoriteWithUndo(
                context: state.context,
                ref: state.ref,
                i18n: i18n,
                songIds: [song.id],
                favorite: true,
              );
            },
    onCreatePlaylist: () async {
      await createPlaylistWithSongs(
        context: state.context,
        ref: state.ref,
        i18n: i18n,
        playlists: customLibraryPlaylists,
        defaultName: song.title,
        songIds: [song.id],
      );
    },
    onAddToPlaylist: (playlistId) async {
      await addSongsToPlaylistWithUndo(
        context: state.context,
        ref: state.ref,
        i18n: i18n,
        playlistId: playlistId,
        songIds: [song.id],
      );
    },
  );
  if (addToItem == null) {
    return;
  }
  await showMenuFlyout(
    buttonContext,
    items: const [],
    loadItems: () => loadAddToMenuItems(buttonContext, addToItem),
  );
}
