part of 'playlists_page.dart';

extension _PlaylistsPageCrudActions on _PlaylistsPageState {
  Future<void> _createPlaylist() async {
    final i18n = context.smPlayerI18n;
    final dataSource = ref.read(selectedLibraryDataSourceProvider);
    try {
      if (!dataSource.canWrite) {
        throw const MusicShareException('share.readOnlyPermission');
      }
      final page = ref.read(
        browsingLibraryPageProvider(
          const LibraryDataQuery(LibraryQueryKind.playlists),
        ),
      );
      final playlists =
          applyLibraryPlaylistOverridesToPlaylists(
            page.valueOrNull?.playlists ??
                ref.read(currentLibraryPlaylistsProvider),
            ref.read(libraryPlaylistOverridesProvider),
            ref.read(libraryDeletedPlaylistIdsProvider),
          ).where((playlist) => playlist.source == dataSource.source).toList();
      final name = await _requestPlaylistName(
        context: context,
        i18n: i18n,
        title: i18n.t('playlists.createNew'),
        defaultName: getNextPlaylistName(i18n.t('common.playlist'), playlists),
        confirmText: i18n.t('playlists.create'),
        playlists: playlists,
        currentName: '',
      );
      if (name == null) {
        return;
      }

      if (!mounted) return;
      final playlist = await dataSource.createPlaylist(name, const []);
      if (!mounted) return;
      _addLocalPlaylist(playlist);
      showPlaylistCreatedNotification(
        context: context,
        i18n: i18n,
        playlist: playlist,
      );
    } on PlaylistNameConflict {
      if (mounted) {
        showAppNotification(
          context: context,
          message: i18n.t('playlists.nameUsed'),
        );
      }
    } catch (error) {
      if (mounted) {
        showAppNotification(
          context: context,
          message: context.smPlayerI18n.t(
            error is MusicShareException
                ? error.messageKey
                : 'song.updateFailed',
          ),
        );
      }
    }
  }

  void _persistLastPlaylist(int playlistId) {
    if (_lastPersistedPlaylistId == playlistId) {
      return;
    }
    _lastPersistedPlaylistId = playlistId;
    unawaited(_saveLastPlaylist(playlistId));
  }

  Future<void> _saveLastPlaylist(int playlistId) async {
    if (playlistId < 0) return;
    await ref
        .read(libraryRepositoryProvider)
        .saveViewState(lastPlaylistId: playlistId);
  }

  Future<void> _renamePlaylist(
    BuildContext context,
    SmPlayerI18n i18n,
    LibraryContentData snapshot,
    LibraryPlaylist playlist,
  ) async {
    final name = await _requestPlaylistName(
      context: context,
      i18n: i18n,
      title: i18n.t('playlists.rename'),
      defaultName: playlist.name,
      confirmText: i18n.t('playlists.rename'),
      playlists: snapshot.playlists,
      currentName: playlist.name,
    );
    if (name != null && name != playlist.name) {
      await _renamePlaylistWithoutReload(playlist, name);
    }
  }

  Future<void> _renamePlaylistWithoutReload(
    LibraryPlaylist playlist,
    String name,
  ) async {
    try {
      await _persistPlaylistRename(playlist.id, name);
      if (mounted) _patchLocalPlaylist(_copyPlaylistWithName(playlist, name));
    } catch (error) {
      if (context.mounted) {
        showAppNotification(
          context: context,
          message: context.smPlayerI18n.t(
            error is MusicShareException
                ? error.messageKey
                : 'song.updateFailed',
          ),
        );
      }
    }
  }

  Future<void> _persistPlaylistRename(int playlistId, String name) async {
    await ref.read(libraryRepositoryProvider).renamePlaylist(playlistId, name);
  }

  Future<void> _addSongsToPlaylistWithoutReload(
    LibraryContentData snapshot,
    int playlistId,
    List<int> songIds,
  ) async {
    try {
      if (playlistId == snapshot.favoritePlaylistId) {
        await setSongsFavorite(ref, songIds, true);
        return;
      }
      await ref
          .read(libraryRepositoryProvider)
          .addSongsToPlaylist(playlistId, songIds);
      final playlist = snapshot.playlists.firstWhere(
        (playlist) => playlist.id == playlistId,
      );
      _patchLocalPlaylist(
        _copyPlaylistWithSongIds(
          playlist,
          _addUniqueSongIds(playlist.songIds, songIds),
        ),
      );
    } catch (error) {
      if (context.mounted) {
        showAppNotification(
          context: context,
          message: context.smPlayerI18n.t(
            error is MusicShareException
                ? error.messageKey
                : 'song.updateFailed',
          ),
        );
      }
    }
  }

  Future<void> _deletePlaylist(
    BuildContext context,
    SmPlayerI18n i18n,
    LibraryPlaylist playlist,
  ) async {
    final confirmed = await showSmPlayerConfirmDialog(
      context: context,
      i18n: i18n,
      title: i18n.t('playlists.deleteTitle'),
      message: i18n.t('headeredPlaylist.deleteConfirm', {
        'name': playlist.name,
      }),
      confirmText: i18n.t('playlists.delete'),
    );
    if (confirmed && context.mounted) {
      await _deletePlaylistWithUndo(context, i18n, playlist);
    }
  }

  Future<bool> _deletePlaylistWithUndo(
    BuildContext context,
    SmPlayerI18n i18n,
    LibraryPlaylist playlist,
  ) async {
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final repository = container.read(libraryRepositoryProvider);
      final originalOrder = container.read(libraryPlaylistOrderProvider);
      await repository.deletePlaylist(playlist.id);
      _removeLocalPlaylist(playlist.id);
      unawaited(
        showUndoableAppNotification(
          i18n: i18n,
          message: i18n.t('notification.playlistRemoved', {
            'name': playlist.name,
          }),
          onUndo: () async {
            try {
              await repository.restorePlaylist(playlist);
              if (playlist.remotePath.isNotEmpty) return;
              final deleted = container.read(
                libraryDeletedPlaylistIdsProvider.notifier,
              );
              final overrides = container.read(
                libraryPlaylistOverridesProvider.notifier,
              );
              deleted.state = {...deleted.state}..remove(playlist.id);
              overrides.state = {...overrides.state, playlist.id: playlist};
              if (originalOrder != null) {
                final order = container.read(
                  libraryPlaylistOrderProvider.notifier,
                );
                final restoredOrder = [...order.state!];
                final index = originalOrder.indexOf(playlist.id);
                restoredOrder.insert(
                  index < restoredOrder.length ? index : restoredOrder.length,
                  playlist.id,
                );
                order.state = restoredOrder;
              }
            } catch (error) {
              if (context.mounted) {
                showAppNotification(
                  context: context,
                  message: context.smPlayerI18n.t(
                    error is MusicShareException
                        ? error.messageKey
                        : 'song.updateFailed',
                  ),
                );
              }
            }
          },
        ),
      );
      return true;
    } catch (error) {
      if (context.mounted) {
        showAppNotification(
          context: context,
          message: context.smPlayerI18n.t(
            error is MusicShareException
                ? error.messageKey
                : 'song.updateFailed',
          ),
        );
      }
    }
    return false;
  }

  Future<void> _showPlaylistMenu(
    BuildContext context,
    SmPlayerI18n i18n,
    LibraryContentData snapshot,
    LibraryPlaylist playlist,
    Offset position,
  ) async {
    final showPlay = mobileControls(context) && playlist.songIds.isNotEmpty;
    List<MenuFlyoutItem> menuItems(bool writable) => [
      if (showPlay)
        MenuFlyoutItem(
          key: 'play-playlist',
          text: i18n.t('context.play'),
          icon: FluentIcons.play_20_regular,
          onPressed: () {
            unawaited(recordRecentPlaylistPlayback(ref, playlist.id));
            _playTrack(
              snapshot,
              i18n,
              playlist.songIds.first,
              playlist.songIds,
            );
          },
        ),
      MenuFlyoutItem(
        key: 'rename-playlist',
        disabled: !writable,
        text: i18n.t('playlists.rename'),
        icon: FluentIcons.edit_20_regular,
        onPressed: () {
          unawaited(_renamePlaylist(context, i18n, snapshot, playlist));
        },
      ),
      MenuFlyoutItem(
        key: 'duplicate-playlist',
        pendingText: i18n.t('nowPlaying.loading'),
        disabled: !writable,
        text: i18n.t('playlists.duplicate'),
        icon: FluentIcons.copy_20_regular,
        onPressed: () => _duplicatePlaylist(snapshot, playlist),
      ),
      MenuFlyoutItem(
        key: 'delete-playlist',
        disabled: !writable,
        text: i18n.t('playlists.delete'),
        icon: FluentIcons.delete_20_regular,
        onPressed: () {
          unawaited(_deletePlaylist(context, i18n, playlist));
        },
      ),
    ];
    final items = ValueNotifier(menuItems(canEditPlaylist(playlist)));
    final subscription = ref.listenManual(
      musicShareProvider.select((_) => canEditPlaylist(playlist)),
      (_, writable) => items.value = menuItems(writable),
    );
    try {
      await showMenuFlyout(
        context,
        position: position,
        items: items.value,
        itemsListenable: items,
      );
    } finally {
      subscription.close();
      items.dispose();
    }
  }

  Future<void> _duplicatePlaylist(
    LibraryContentData snapshot,
    LibraryPlaylist playlist,
  ) async {
    final i18n = context.smPlayerI18n;
    try {
      final repository = ref.read(libraryRepositoryProvider);
      final duplicatedPlaylist = await repository.createPlaylist(
        getNextPlaylistName(playlist.name, snapshot.playlists),
        playlist.songIds,
        playlist.source,
      );
      _addLocalPlaylist(duplicatedPlaylist);
      if (mounted) {
        showPlaylistCreatedNotification(
          context: context,
          i18n: i18n,
          playlist: duplicatedPlaylist,
        );
      }
    } catch (error) {
      if (context.mounted) {
        showAppNotification(
          context: context,
          message: context.smPlayerI18n.t(
            error is MusicShareException
                ? error.messageKey
                : 'song.updateFailed',
          ),
        );
      }
    }
  }
}
