part of 'recent_page.dart';

// ignore_for_file: invalid_use_of_protected_member

extension _RecentPageMenus on _RecentPageState {
  List<LibraryPlaylist> _currentPlaylists(RecentPageData snapshot) {
    return applyLibraryPlaylistOverridesToPlaylists(
      snapshot.playlists,
      ref.read(libraryPlaylistOverridesProvider),
      ref.read(libraryDeletedPlaylistIdsProvider),
      ref.read(libraryPlaylistOrderProvider),
    );
  }

  Future<void> _showSongContextMenu(
    Offset position,
    LibrarySong song,
    List<int> queueSongIds,
    List<MultiSelectCommandBarPlaylist> playlists,
  ) async {
    final i18n = context.smPlayerI18n;
    final mediaState = ref.read(mediaControlControllerProvider).state;
    final currentTrackId = mediaState.track.id;
    final snapshot = ref.read(recentPageDataProvider).value!;
    final canRemove =
        _activeTab == RecentTab.played &&
        _activePlayedFilter == RecentPlayedFilter.songs;
    await showMenuFlyout(
      context,
      position: position,
      items: buildMusicMenuFlyoutItems(
        i18n: i18n,
        songId: song.id,
        songTitle: song.title,
        isFavorite: song.favorite,
        isCurrentTrack: song.id == currentTrackId,
        isPlaying: mediaState.isPlaying,
        currentTrackId: currentTrackId,
        nowPlayingSongIds: effectiveNowPlayingSongIds(
          ref,
          snapshot.nowPlaying.songIds,
        ),
        songPath: song.path,
        playlists: playlists,

        loadPreferenceLevel:
            () => ref
                .read(libraryRepositoryProvider)
                .getPreferenceLevel('song', '${song.id}'),
        onUndoPreference:
            () => ref
                .read(libraryRepositoryProvider)
                .removePreferenceItem('song', '${song.id}'),
        showRemove: canRemove,
        onPlay: () {
          _playSong(song, queueSongIds, queueSongIds.indexOf(song.id));
        },
        onTogglePlayPause:
            ref.read(mediaControlControllerProvider).onTogglePlayPause,
        onPlayNext: () {
          _playNext(song.id);
        },
        onAddToNowPlaying: () async {
          await addSongsToNowPlayingWithUndo(
            context: context,
            ref: ref,
            i18n: i18n,
            songIds: [song.id],
          );
        },
        onCreatePlaylist: () async {
          final currentPlaylists = _currentPlaylists(snapshot);
          await createPlaylistWithSongs(
            context: context,
            ref: ref,
            i18n: i18n,
            playlists: currentPlaylists,
            defaultName: getNextPlaylistName(song.title, currentPlaylists),
            songIds: [song.id],
          );
        },
        onAddToPlaylist: (playlistId) async {
          await addSongsToPlaylistWithUndo(
            context: context,
            ref: ref,
            i18n: i18n,
            playlistId: playlistId,
            songIds: [song.id],
          );
        },
        onRemove: () {
          _removeRecentPlayedWithUndo([song.id]);
        },
        onSelect: () {
          setState(() {
            _multiSelect = true;
            _selectedSongIds.add(song.id);
          });
        },
        onToggleFavorite: () async {
          await setSongsFavoriteWithUndo(
            context: context,
            ref: ref,
            i18n: i18n,
            songIds: [song.id],
            favorite: !song.favorite,
          );
        },
        onSetPreference: (level) async {
          await ref
              .read(libraryRepositoryProvider)
              .addPreferenceItem('song', '${song.id}', song.title, level);
        },
        onMoveToFolder: (folderPath) {
          moveSongToFolderWithUndo(
            context: context,
            ref: ref,
            i18n: i18n,
            song: song,
            folderPath: folderPath,
          );
        },
        onDelete: () {
          requestDeleteSongFromDisk(
            context: context,
            ref: ref,
            i18n: i18n,
            song: song,
          );
        },
        onSeeArtist: () {
          context.go(
            '/artists?artist=${Uri.encodeQueryComponent(displayArtists(song, i18n))}',
          );
        },
        onSeeAlbum: () {
          context.go(
            '/albums?album=${Uri.encodeQueryComponent(_displayAlbum(song, i18n))}',
          );
        },
        onSeeMusicInfo: () {
          _openMusicDialog(song, SongDialogMode.properties);
        },
        onSeeLyrics: () {
          _openMusicDialog(song, SongDialogMode.lyrics);
        },
        onSeeAlbumArt: () {
          _openMusicDialog(song, SongDialogMode.albumArt);
        },
        onLocateLocal: () => locateSongInLocal(context, song.id),
        onSeeLocal: () {
          unawaited(revealItemInFolder(song.path));
        },
      ),
    );
  }

  void _openMusicDialog(LibrarySong song, SongDialogMode mode) {
    setState(() {
      _musicDialog = (song: song, mode: mode);
    });
  }

  Future<void> _showCollectionAddToMenu(
    Offset position,
    String title,
    List<int> songIds,
    List<MultiSelectCommandBarPlaylist> playlists,
  ) async {
    final i18n = context.smPlayerI18n;
    final songsById = {
      for (final song in ref.read(recentPageDataProvider).value!.songs)
        song.id: song,
    };
    final addToItem = buildAddToPlaylistMenuFlyoutItem(
      i18n: i18n,
      songIds: songIds,
      playlists: playlists,
      includeNowPlaying: shouldShowNowPlayingAddToTarget(
        songIds: songIds,
        nowPlayingSongIds:
            ref.read(recentPageDataProvider).value!.nowPlaying.songIds,
        isNowPlayingContext: false,
      ),
      includeFavorites: hasNotFavoriteSongs(songIds, songsById),
      onAddToNowPlaying: () async {
        await addSongsToNowPlayingWithUndo(
          context: context,
          ref: ref,
          i18n: i18n,
          songIds: songIds,
        );
      },
      onToggleFavorite: () async {
        await setSongsFavoriteWithUndo(
          context: context,
          ref: ref,
          i18n: i18n,
          songIds: notFavoriteSongIds(songIds, songsById),
          favorite: true,
        );
      },
      onCreatePlaylist: () async {
        final snapshot = ref.read(recentPageDataProvider).value!;
        final currentPlaylists = _currentPlaylists(snapshot);
        await createPlaylistWithSongs(
          context: context,
          ref: ref,
          i18n: i18n,
          playlists: currentPlaylists,
          defaultName: getNextPlaylistName(title, currentPlaylists),
          songIds: songIds,
        );
      },
      onAddToPlaylist: (playlistId) async {
        await addSongsToPlaylistWithUndo(
          context: context,
          ref: ref,
          i18n: i18n,
          playlistId: playlistId,
          songIds: songIds,
        );
      },
    );
    if (addToItem == null) {
      return;
    }

    await showMenuFlyout(
      context,
      position: position,
      items: const [],
      loadItems: () => loadAddToMenuItems(context, addToItem),
    );
  }

  Future<void> _showArtistContextMenu(
    Offset position,
    RecentArtistView artist,
    List<MultiSelectCommandBarPlaylist> playlists,
  ) async {
    final source = ref.read(selectedLibraryDataSourceProvider).source.deviceId;
    final i18n = context.smPlayerI18n;
    final snapshot = ref.read(recentPageDataProvider).value!;
    final songIds = artist.songs.map((song) => song.id).toList();
    final favoriteSongIds =
        artist.songs
            .where((song) => !song.favorite)
            .map((song) => song.id)
            .toList();
    final addToItem = buildAddToPlaylistMenuFlyoutItem(
      i18n: i18n,
      songIds: songIds,
      playlists: playlists,
      includeNowPlaying: shouldShowNowPlayingAddToTarget(
        songIds: songIds,
        nowPlayingSongIds: effectiveNowPlayingSongIds(
          ref,
          snapshot.nowPlaying.songIds,
        ),
        isNowPlayingContext: false,
      ),
      includeFavorites: favoriteSongIds.isNotEmpty,
      onAddToNowPlaying: () async {
        await addSongsToNowPlayingWithUndo(
          context: context,
          ref: ref,
          i18n: i18n,
          songIds: songIds,
        );
      },
      onToggleFavorite:
          favoriteSongIds.isEmpty
              ? null
              : () {
                setSongsFavoriteWithUndo(
                  context: context,
                  ref: ref,
                  i18n: i18n,
                  songIds: favoriteSongIds,
                  favorite: true,
                );
              },
      onCreatePlaylist: () async {
        final currentPlaylists = _currentPlaylists(snapshot);
        await createPlaylistWithSongs(
          context: context,
          ref: ref,
          i18n: i18n,
          playlists: currentPlaylists,
          defaultName: getNextPlaylistName(artist.name, currentPlaylists),
          songIds: songIds,
        );
      },
      onAddToPlaylist: (playlistId) async {
        await addSongsToPlaylistWithUndo(
          context: context,
          ref: ref,
          i18n: i18n,
          playlistId: playlistId,
          songIds: songIds,
        );
      },
    );

    await showMenuFlyout(
      context,
      position: position,
      items: [
        MenuFlyoutItem(
          key: 'shuffle',
          text: i18n.t('nowPlaying.randomPlay'),
          useShuffleIcon: true,
          onPressed: () {
            _recordRecentCollectionPlayed(
              () => recordRecentArtistPlayback(ref, artist.name),
            );
            _playShuffledSongIds(songIds);
          },
        ),
        if (addToItem != null) addToItem,
        MenuFlyoutItem(
          key: 'multi-select',
          text: i18n.t('common.multiSelect'),
          icon: FluentIcons.multiselect_ltr_20_regular,
          onPressed: () {
            setState(() {
              _multiSelect = true;
              _selectedCollectionKeys.add('artists:${artist.name}');
            });
          },
        ),
        buildPreferenceMenuFlyoutItem(
          i18n: i18n,
          key: 'preference',
          preferenceLevel: null,
          loadPreferenceLevel:
              () => ref
                  .read(libraryRepositoryProvider)
                  .getPreferenceLevel('artist', artist.name, source: source),
          onUndoPreference:
              () => ref
                  .read(libraryRepositoryProvider)
                  .removePreferenceItem('artist', artist.name, source: source),
          onSetPreference: (level) async {
            await ref
                .read(libraryRepositoryProvider)
                .addPreferenceItem(
                  'artist',
                  artist.name,
                  artist.name,
                  level,
                  source: source,
                );
          },
        ),
      ],
    );
  }

  Future<void> _removeRecentSearchesWithUndo(List<int> entryIds) =>
      runMusicShareAction(
        context,
        showLoading:
            ref.read(selectedLibraryDataSourceProvider).source.deviceId !=
            'local',
        () async {
          final repository = ref.read(libraryRepositoryProvider);
          final recentSearches = ref.read(recentSearchesProvider.notifier);
          final entryIdSet = entryIds.toSet();
          final entries =
              ref
                  .read(recentSearchesProvider)
                  .value!
                  .where((entry) => entryIdSet.contains(entry.id))
                  .toList();
          await repository.removeRecentSearches(entryIds);
          await recentSearches.remove(entryIds);
          if (!mounted) {
            return;
          }
          showUndoableNotification(
            context: context,
            i18n: context.smPlayerI18n,
            message: context.smPlayerI18n.t('notification.operationDone'),
            onUndo:
                () => runMusicShareAction(context, () async {
                  await repository.restoreRecentSearches(entries);
                  await recentSearches.restore(entries);
                }),
          );
        },
      );

  Future<void> _removeRecentBrowsesWithUndo(List<int> entryIds) =>
      runMusicShareAction(
        context,
        showLoading:
            ref.read(selectedLibraryDataSourceProvider).source.deviceId !=
            'local',
        () async {
          final repository = ref.read(libraryRepositoryProvider);
          final recentBrowses = ref.read(recentBrowsesProvider.notifier);
          final entryIdSet = entryIds.toSet();
          final entries =
              ref
                  .read(recentBrowsesProvider)
                  .value!
                  .where((entry) => entryIdSet.contains(entry.id))
                  .toList();
          await repository.removeRecentBrowses(entryIds);
          await recentBrowses.remove(entryIds);
          if (!mounted) {
            return;
          }
          showUndoableNotification(
            context: context,
            i18n: context.smPlayerI18n,
            message: context.smPlayerI18n.t('notification.operationDone'),
            onUndo:
                () => runMusicShareAction(context, () async {
                  await repository.restoreRecentBrowses(entryIds);
                  await recentBrowses.restore(entries);
                }),
          );
        },
      );

  Future<void> _removeRecentPlayedWithUndo(List<int> songIds) =>
      runMusicShareAction(
        context,
        showLoading:
            ref.read(selectedLibraryDataSourceProvider).source.deviceId !=
            'local',
        () async {
          final repository = ref.read(libraryRepositoryProvider);
          final recentSongs = ref.read(recentSongsProvider.notifier);
          final songIdSet = songIds.toSet();
          final removedSongs =
              ref
                  .read(recentSongsProvider)
                  .where((song) => songIdSet.contains(song.id))
                  .toList();
          await repository.removeRecentPlayed(songIds);
          recentSongs.remove(songIds);
          if (!mounted) {
            return;
          }
          showUndoableNotification(
            context: context,
            i18n: context.smPlayerI18n,
            message: context.smPlayerI18n.t('notification.operationDone'),
            onUndo:
                () => runMusicShareAction(context, () async {
                  await repository.restoreRecentPlayed(songIds);
                  recentSongs.restore(removedSongs);
                }),
          );
        },
      );
}
