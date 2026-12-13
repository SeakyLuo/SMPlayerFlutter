part of 'immersive_mode_queue.dart';

extension _ImmersiveQueueMenus on ImmersiveModePlaylistState {
  Future<void> _showAddToPlaylistMenu(
    BuildContext buttonContext,
    LibrarySong song,
  ) async {
    final item = buildAddToPlaylistMenuFlyoutItem(
      i18n: i18n,
      songIds: [song.id],
      playlists: playlists,
      currentPlaylistName: i18n.t('common.nowPlaying'),
      includeFavorites: !song.favorite,
      defaultPlaylistName: _nextPlaylistName(song.title),
      onToggleFavorite: () {
        onToggleFavorite([song.id], true);
        showUndoableNotification(
          context: buttonContext,
          i18n: i18n,
          message: i18n.t('notification.songAddedTo', {
            'title': song.title,
            'target': i18n.t('common.myFavorites'),
          }),
          onUndo: () => onToggleFavorite([song.id], false),
        );
      },
      onCreatePlaylistWithName: (name) {
        onCreatePlaylist(name, [song.id]);
      },
      onAddToPlaylist: (playlistId) {
        onAddToPlaylist(playlistId, [song.id]);
      },
    );
    if (item == null) {
      return;
    }
    await showMenuFlyout(
      buttonContext,
      avoidPlayerBar: false,
      items: const [],
      loadItems: () => loadAddToMenuItems(buttonContext, item),
    );
  }

  String _nextPlaylistName(String name) {
    final playlistNames = playlists.map((playlist) => playlist.name).toSet();
    final siblingCount =
        playlists.where((playlist) => playlist.name.startsWith(name)).length;
    for (var index = 1; index <= siblingCount; index += 1) {
      final nextName = '$name ($index)';
      if (!playlistNames.contains(nextName)) {
        return nextName;
      }
    }
    return name;
  }

  Future<void> _showQueueContextMenu(
    BuildContext context,
    Offset position,
    LibrarySong song,
    int queueIndex,
  ) async {
    final currentTrackId = this.currentTrackId;
    final menuFolders =
        folders
            .map(
              (folder) => MenuFlyoutFolder(
                id: folder.id,
                name: displayImmersiveModeFolderName(folder.path),
                path: folder.path,
                parentId: folder.parentId,
              ),
            )
            .toList();
    final items = buildMusicMenuFlyoutItems(
      i18n: i18n,
      songId: song.id,
      songTitle: song.title,
      isFavorite: song.favorite,
      isCurrentTrack: song.id == currentTrackId,
      isPlaying: isPlaying,
      currentTrackId: currentTrackId,
      nowPlayingSongIds: songIds,
      currentPlaylistName: i18n.t('common.nowPlaying'),
      excludePlaylistName: '',
      defaultPlaylistName: song.title,
      songPath: song.path,
      playlists: playlists,
      folders: menuFolders,
      showRemove: true,
      showSeeAlbum: false,
      keepViewActionsOpen: false,
      loadPreferenceLevel: () => onGetPreferenceLevel(song.id),
      onUndoPreference: () => onUndoPreference(song.id),
      onPlay: () {
        onPlayTrack(song, songIds, queueIndex);
      },
      onTogglePlayPause: onTogglePlayPause,
      onPlayNext: null,
      onAddToNowPlaying: () {
        onAddToNowPlaying(song);
      },
      onCreatePlaylist: () {
        onCreatePlaylist(_nextPlaylistName(song.title), [song.id]);
      },
      onCreatePlaylistWithName: (name) {
        onCreatePlaylist(name, [song.id]);
      },
      onAddToPlaylist: (playlistId) {
        onAddToPlaylist(playlistId, [song.id]);
      },
      onRemove: () {
        onRemove(songIds, queueIndex);
        showUndoableNotification(
          context: context,
          i18n: i18n,
          message: i18n.t('notification.removedFrom', {
            'title': song.title,
            'target': i18n.t('common.nowPlaying'),
          }),
          onUndo:
              () => onReplaceQueue(
                insertImmersiveModeQueueSongs(
                  currentQueueSongIds(),
                  queueIndex,
                  [song.id],
                ),
              ),
        );
      },
      onSelect: () {
        selection.replaceSelection({queueIndex});
        onSelectionChanged();
      },
      onToggleFavorite: () {
        final nextFavorite = !song.favorite;
        onToggleFavorite([song.id], nextFavorite);
        showUndoableNotification(
          context: context,
          i18n: i18n,
          message: i18n.t(
            nextFavorite
                ? 'notification.songAddedTo'
                : 'notification.removedFrom',
            {'title': song.title, 'target': i18n.t('common.myFavorites')},
          ),
          onUndo: () => onToggleFavorite([song.id], song.favorite),
        );
      },
      onSetPreference: (level) => onSetPreference(song.id, song.title, level),
      onDelete: () {
        onDeleteSongFromDisk(song);
      },
      onMoveToFolder: (folderPath) {
        onMoveSongToFolder(song, folderPath);
      },
      onSeeArtist: () {
        _openQueueDetails(
          context,
          '/artists?artist=${Uri.encodeComponent(_primaryArtist(song, i18n))}',
        );
      },
      onSeeAlbum: () {
        _openQueueDetails(
          context,
          '/albums?album=${Uri.encodeComponent(_displayAlbum(song, i18n))}',
        );
      },
      onSeeMusicInfo: () {
        onOpenSongDialog(SongDialogMode.properties);
      },
      onSeeLyrics: () {
        onOpenSongDialog(SongDialogMode.lyrics);
      },
      onSeeAlbumArt: () {
        onOpenSongDialog(SongDialogMode.albumArt);
      },
      onLocateLocal:
          widget.onLocateSong == null
              ? null
              : () => widget.onLocateSong!(song.id),
      onSeeLocal: () {
        onRevealSong(song.path);
      },
    );

    await showMenuFlyout(
      context,
      position: position,
      density: mobileControls(context) ? MenuFlyoutDensity.touch : null,
      avoidPlayerBar: false,
      items: items,
    );
  }
}
