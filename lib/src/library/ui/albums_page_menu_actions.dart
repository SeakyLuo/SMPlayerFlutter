part of 'albums_page.dart';

extension _AlbumsPageMenuActions on _AlbumsPageState {
  Future<void> _showAlbumContextMenu(
    Offset position,
    AlbumView album,
    List<MultiSelectCommandBarPlaylist> playlists,
  ) async {
    final i18n = context.smPlayerI18n;
    final snapshot = ref.read(libraryContentDataProvider).value!;
    await showMenuFlyout(
      context,
      position: position,
      items: [
        MenuFlyoutItem(
          key: 'shuffle',
          text: i18n.t('nowPlaying.randomPlay'),
          useShuffleIcon: true,
          onPressed: () => _playAlbumSummary(album, shuffle: true),
        ),
        if (album.songCount > 0)
          buildDeferredAddToMenu(
            i18n,
            () => _loadAlbumAddToMenu(album, playlists, snapshot, i18n),
          ),
        MenuFlyoutItem(
          key: 'select',
          text: i18n.t('context.select'),
          icon: FluentIcons.multiselect_ltr_20_regular,
          onPressed: () {
            _updateState(() {
              _selection.enterMultiSelect();
              _selection.selectSingle(album.selectionKey);
            });
          },
        ),
        if (album.unknownArtistGroup == null)
          _buildAlbumPreferenceMenuItem(i18n, album),
        MenuFlyoutItem(
          key: 'see-album-art',
          text: i18n.t('context.seeAlbumArt'),
          icon: FluentIcons.image_20_regular,
          onPressed: () {
            final source = ref.read(selectedLibraryDataSourceProvider);
            return runMusicShareAction(
              context,
              showLoading: source.source.deviceId != 'local',
              () async {
                final page = await source.query(
                  album.collectionQuery.withPage(limit: 1),
                );
                if (!mounted ||
                    ref.read(selectedLibraryDataSourceProvider).source !=
                        source.source)
                  return;
                if (page.songs.isEmpty) {
                  showAppNotification(
                    context: context,
                    message: i18n.t('random.noPlayableSongs'),
                  );
                  return;
                }
                _updateState(() {
                  _albumArtPreview = album.withSongs(
                    page.songs,
                    ids: album.songIds,
                  );
                });
              },
            );
          },
        ),
      ],
    );
  }

  MenuFlyoutItem _buildAlbumPreferenceMenuItem(
    SmPlayerI18n i18n,
    AlbumView album,
  ) {
    final source = ref.read(selectedLibraryDataSourceProvider).source.deviceId;
    return buildPreferenceMenuFlyoutItem(
      i18n: i18n,
      key: 'preference',
      preferenceLevel: null,
      loadPreferenceLevel:
          () => ref
              .read(libraryRepositoryProvider)
              .getPreferenceLevel('album', album.preferenceId, source: source),
      onUndoPreference:
          () => ref
              .read(libraryRepositoryProvider)
              .removePreferenceItem(
                'album',
                album.preferenceId,
                source: source,
              ),
      onSetPreference:
          (level) => ref
              .read(libraryRepositoryProvider)
              .addPreferenceItem(
                'album',
                album.preferenceId,
                album.name,
                level,
                source: source,
              ),
    );
  }

  Future<void> _showAlbumAddToMenu(
    Offset position,
    AlbumView album,
    List<MultiSelectCommandBarPlaylist> playlists,
    LibraryContentData snapshot,
    SmPlayerI18n i18n,
  ) => showMenuFlyout(
    context,
    position: position,
    items: const [],
    loadItems: () async {
      final item = await _loadAlbumAddToMenu(album, playlists, snapshot, i18n);
      return loadAddToMenuItems(context, item);
    },
  );

  Future<MenuFlyoutItem?> _loadAlbumAddToMenu(
    AlbumView album,
    List<MultiSelectCommandBarPlaylist> playlists,
    LibraryContentData snapshot,
    SmPlayerI18n i18n,
  ) async {
    final songIds = await ref
        .read(selectedLibraryDataSourceProvider)
        .resolveSongIds(album.collectionQuery);
    if (!mounted) return null;
    if (songIds.isEmpty) {
      showAppNotification(
        context: context,
        message: i18n.t('random.noPlayableSongs'),
      );
      return null;
    }
    return buildAddToPlaylistMenuFlyoutItem(
      i18n: i18n,
      songIds: songIds,
      playlists: playlists,
      includeNowPlaying: shouldShowNowPlayingAddToTarget(
        songIds: songIds,
        nowPlayingSongIds: snapshot.nowPlaying.songIds,
        isNowPlayingContext: false,
      ),
      includeFavorites: songIds.isNotEmpty,
      onAddToNowPlaying: () {
        _addSongsToNowPlayingWithUndo(songIds);
      },
      onToggleFavorite:
          songIds.isNotEmpty
              ? () {
                _setSongsFavoriteWithUndo(songIds, true);
              }
              : null,
      onCreatePlaylist: () {
        createPlaylistWithSongs(
          context: context,
          ref: ref,
          i18n: i18n,
          playlists: snapshot.playlists,
          defaultName: getNextPlaylistName(album.name, snapshot.playlists),
          songIds: songIds,
        );
      },
      onAddToPlaylist: (playlistId) async {
        await _addSongsToPlaylistWithUndo(playlistId, songIds);
      },
    );
  }
}
