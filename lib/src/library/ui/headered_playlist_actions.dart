part of 'headered_playlist_control.dart';

extension _HeaderedPlaylistControlActions on _HeaderedPlaylistControlState {
  Future<void> _playSong(LibrarySong song, List<int> queueSongIds) async {
    if (widget.onMoveToMusicOrPlay != null) {
      widget.onMoveToMusicOrPlay!(song.id);
      return;
    }

    await _playFromList(song, queueSongIds);
  }

  Future<void> _playFromList(LibrarySong song, List<int> queueSongIds) async {
    await runMusicShareAction(context, () async {
      final ids = await _scopeIds(queueSongIds);
      if (mounted) widget.onPlayTrack(song.id, ids);
    });
  }

  Future<void> _shuffle(List<int> queueSongIds) async {
    if (_shuffleRunning) return;
    _updateState(() => _shuffleRunning = true);
    try {
      await runMusicShareAction(context, () async {
        final ids = await _scopeIds(queueSongIds);
        if (!mounted) return;
        if (ids.isEmpty) {
          showAppNotification(
            context: context,
            message: context.smPlayerI18n.t('random.noPlayableSongs'),
          );
          return;
        }
        final shuffledSongIds = await sourceShuffleSongIds(ref, ids);
        if (!mounted || shuffledSongIds.isEmpty) return;
        widget.onRecordPlay?.call();
        widget.onPlayTrack(shuffledSongIds.first, shuffledSongIds);
      });
    } finally {
      if (mounted) _updateState(() => _shuffleRunning = false);
    }
  }

  Future<void> _addSongsToNowPlaying(List<int> songIds) async {
    await addSongsToNowPlayingWithUndo(
      context: context,
      ref: ref,
      i18n: context.smPlayerI18n,
      songIds: songIds,
    );
  }

  void _playNextSong(LibrarySong song) {
    if (widget.onPlayNext != null) {
      widget.onPlayNext!(song);
      return;
    }
    final songId = song.id;
    final snapshot = ref.read(libraryContentDataProvider).value!;
    final nextQueue = snapshot.nowPlaying.songIds.toList();
    final currentIndex =
        widget.selectedTrackId == null
            ? -1
            : nextQueue.indexOf(widget.selectedTrackId!);
    nextQueue.insert(currentIndex < 0 ? 0 : currentIndex + 1, songId);
    widget.onPlayTrack(widget.selectedTrackId ?? songId, nextQueue);
  }

  void _toggleSongFavoriteWithUndo(LibrarySong song) {
    if (widget.type == HeaderedPlaylistType.favorites && song.favorite) {
      unawaited(_removeSongsFromCurrentPlaylist([song.id]));
      return;
    }
    unawaited(
      setSongsFavoriteWithUndo(
        context: context,
        ref: ref,
        i18n: context.smPlayerI18n,
        songIds: [song.id],
        favorite: !song.favorite,
      ),
    );
  }

  void _commitSort(
    PlaylistSortCriterion criterion,
    PlaylistSortCriterion activeSortCriterion,
  ) {
    if (_effectiveQuery != null) {
      _changeQuerySort(
        criterion,
        criterion == activeSortCriterion && !_originalQueueOrder,
      );
      return;
    }
    final sortedSongs =
        criterion == activeSortCriterion
            ? _currentVisibleSongs().reversed.toList()
            : sortSongs(widget.songs, criterion);
    final sortedSongIds = sortedSongs.map((song) => song.id).toList();
    _updateState(() {
      _orderedSongIds = sortedSongIds;
      _selectedSortCriterion = criterion;
    });
    widget.onSortSongs?.call(sortedSongIds, criterion);
  }

  void _reverseSort() {
    if (_effectiveQuery != null) {
      _changeQuerySort(
        _selectedSortCriterion ??
            widget.sortCriterion ??
            PlaylistSortCriterion.title,
        true,
      );
      return;
    }
    final activeSortCriterion =
        _selectedSortCriterion ??
        widget.sortCriterion ??
        inferSortCriterion(widget.songs);
    final reversedSongs = _currentVisibleSongs().reversed.toList();
    final reversedSongIds = reversedSongs.map((song) => song.id).toList();
    _updateState(() {
      _orderedSongIds = reversedSongIds;
      _selectedSortCriterion = activeSortCriterion;
    });
    widget.onSortSongs?.call(reversedSongIds, activeSortCriterion);
  }

  bool get _originalQueueOrder =>
      _effectiveQuery?.kind == LibraryQueryKind.queue &&
      _selectedSortCriterion == null;

  Future<void> _changeQuerySort(
    PlaylistSortCriterion criterion,
    bool reverse,
  ) async {
    if (_savingSort) return;
    final query = _effectiveQuery!;
    final order = MusicLibrarySortCriterion.values.byName(criterion.name);
    final save = widget.onSortSongs;
    final source = ref.read(selectedLibraryDataSourceProvider);
    final device = source.source.deviceId;
    final queue = query.kind == LibraryQueryKind.queue;
    final reverseOriginal = reverse && _originalQueueOrder;
    bool stillActive() =>
        mounted &&
        query == _effectiveQuery &&
        (queue || _selectionSource == device);
    _updateState(() => _savingSort = true);
    try {
      await runMusicShareAction(context, () async {
        if (save != null) {
          final sorted = query.withPage(
            source: device,
            order: reverse ? null : order,
            descending: reverse,
          );
          final ids = await source.resolveSongIds(sorted);
          if (!stillActive()) return;
          await save(ids, criterion);
        } else {
          final LibraryDataQuery sorted;
          if (queue) {
            // Sort all occurrences before slicing the history into pages.
            final ids =
                reverse
                    ? query.songIds.reversed.toList()
                    : await ref
                        .read(libraryRepositoryProvider)
                        .resolveLocalSongIds(
                          query.withPage(order: order),
                          sortQueue: true,
                        );
            sorted = LibraryDataQuery(
              LibraryQueryKind.queue,
              songIds: ids,
              useSongIds: true,
              limit: query.limit,
            );
          } else {
            sorted = query.withPage(
              source: device,
              order: order,
              descending: reverse && !query.descending,
            );
          }
          if (!stillActive()) return;
          final page = libraryPagedQueryProvider(sorted);
          // Keep the new page alive until the list can switch to it.
          final subscription = ref.listenManual(page.future, (_, _) {});
          try {
            await subscription.read();
            if (stillActive() && !ref.read(page.notifier).hasWindow(0)) {
              await ref.read(page.notifier).loadWindow(0);
            }
          } finally {
            subscription.close();
          }
          if (!stillActive()) return;
          _sortQuery = sorted;
          _selectedSortCriterion = reverseOriginal ? null : criterion;
        }
        if (!mounted) return;
        _attemptedWindows.clear();
        if (_scrollController.hasClients) _scrollController.jumpTo(0);
      });
    } finally {
      if (mounted) _updateState(() => _savingSort = false);
    }
  }

  List<LibrarySong> _currentVisibleSongs() {
    return _visibleSongs({for (final song in widget.songs) song.id: song});
  }

  List<int> _effectiveSelectedSongIds(List<int> queueSongIds) {
    if (_effectiveQuery != null) return _selection.selectedItems.toList();
    final queueSongIdSet = queueSongIds.toSet();
    return _selection.selectedItems
        .where((songId) => queueSongIdSet.contains(songId))
        .toList();
  }

  Future<void> _removeSongsFromCurrentPlaylist(List<int> songIds) async {
    if (widget.type == HeaderedPlaylistType.favorites) {
      _updateState(() {
        _pendingFavoriteSongIds.addAll(songIds);
      });
    }
    try {
      if (widget.onRemoveSongs case final remove?) {
        await Future<void>.sync(() => remove(songIds));
      }
      if (mounted) _showUndoRemoveSongs(songIds);
    } catch (error) {
      if (mounted)
        showAppNotification(
          context: context,
          message: context.smPlayerI18n.t(
            error is MusicShareException
                ? error.messageKey
                : 'song.updateFailed',
          ),
        );
    } finally {
      if (widget.type == HeaderedPlaylistType.favorites) {
        _updateState(() {
          _pendingFavoriteSongIds.removeAll(songIds);
        });
      }
    }
  }

  void _showUndoRemoveSongs(
    List<int> songIds, {
    Map<int, LibrarySong>? originalSongsById,
  }) {
    if (songIds.isEmpty) {
      return;
    }
    final i18n = context.smPlayerI18n;
    final songsById =
        originalSongsById ?? {for (final song in widget.songs) song.id: song};
    if (widget.type == HeaderedPlaylistType.favorites) {
      _showUndoNotification(
        () async {
          await setSongsFavorite(ref, songIds, true);
        },
        songsRemovedUndoMessage(
          i18n: i18n,
          songIds: songIds,
          songsById: songsById,
          target: i18n.t('common.myFavorites'),
        ),
      );
      return;
    }
    if (widget.type == HeaderedPlaylistType.playlist) {
      final playlist = widget.playlists.firstWhere(
        (playlist) => playlist.name == widget.title,
      );
      _showUndoNotification(
        () async {
          final onAddSongsToPlaylist = widget.onAddSongsToPlaylist;
          if (onAddSongsToPlaylist != null) {
            await onAddSongsToPlaylist(playlist.id, songIds);
            return;
          }
          await ref
              .read(libraryRepositoryProvider)
              .addSongsToPlaylist(playlist.id, songIds);
        },
        songsRemovedUndoMessage(
          i18n: i18n,
          songIds: songIds,
          songsById: songsById,
          target: playlist.name,
        ),
      );
    }
  }

  void _showUndoNotification(FutureOr<void> Function() onUndo, String message) {
    final i18n = context.smPlayerI18n;
    showUndoableNotification(
      context: context,
      i18n: i18n,
      message: message,
      onUndo:
          () => runMusicShareAction(context, () async {
            await onUndo();
          }),
    );
  }

  void _hideSelectionAfterOperation([
    bool? hideMultiSelectCommandBarAfterOperation,
  ]) {
    final snapshot = ref.read(libraryContentDataProvider).valueOrNull;
    _updateState(() {
      _selection.hideAfterOperation(
        hideMultiSelectCommandBarAfterOperation ??
            snapshot?.hideMultiSelectCommandBarAfterOperation ??
            true,
      );
    });
  }

  Future<void> _createPlaylistFromSongs(
    SmPlayerI18n i18n,
    List<int> songIds, {
    String? defaultSourceName,
  }) async {
    final defaultName = getNextPlaylistName(
      isBadNewPlaylistName(defaultSourceName ?? widget.title, i18n)
          ? ''
          : defaultSourceName ?? widget.title,
      widget.playlists,
    );
    final name = await _requestPlaylistName(
      i18n: i18n,
      title: i18n.t('playlists.createNew'),
      defaultName: defaultName,
      confirmText: i18n.t('playlists.create'),
      currentName: '',
    );
    if (name == null) {
      return;
    }
    if (!mounted) {
      return;
    }

    await createPlaylistAndSync(
      context: context,
      ref: ref,
      i18n: i18n,
      name: name,
      songIds: songIds,
    );
  }

  void _openMusicDialog(LibrarySong song, SongDialogMode mode) {
    _updateState(() {
      _musicDialog = (song: song, mode: mode);
    });
  }

  Future<void> _revealPath(String targetPath) async {
    await revealItemInFolder(targetPath);
  }

  String _displayArtist(LibrarySong song, SmPlayerI18n i18n) {
    final artists = song_display.songArtists(song);
    return artists.isEmpty ? i18n.t('common.artistUnknown') : artists.first;
  }

  Future<void> _requestRename(SmPlayerI18n i18n) async {
    final name = await _requestPlaylistName(
      i18n: i18n,
      title: i18n.t('playlists.rename'),
      defaultName: widget.title,
      confirmText: i18n.t('playlists.rename'),
      currentName: widget.title,
    );
    if (name != null && name != widget.title) {
      widget.onRename?.call(name);
    }
  }

  Future<String?> _requestPlaylistName({
    required SmPlayerI18n i18n,
    required String title,
    required String defaultName,
    required String confirmText,
    required String currentName,
  }) {
    return showPopupTextDialog(
      context: context,
      title: title,
      initialValue: defaultName,
      confirmLabel: confirmText,
      placeholder: i18n.t('playlists.namePlaceholder'),
      validate:
          (name) =>
              validatePlaylistName(name, widget.playlists, currentName, i18n),
    );
  }

  Future<void> _requestDelete(SmPlayerI18n i18n) async {
    final confirmed = await _requestConfirm(
      title: i18n.t('playlists.deleteTitle'),
      message: i18n.t('headeredPlaylist.deleteConfirm', {'name': widget.title}),
      confirmText: captionForHeaderedPlaylist(i18n, 'delete'),
    );
    if (confirmed) {
      widget.onDelete?.call();
    }
  }

  Future<void> _requestClear(SmPlayerI18n i18n) async {
    final confirmed = await _requestConfirm(
      title: captionForHeaderedPlaylist(i18n, 'clear'),
      message: i18n.t('headeredPlaylist.clearConfirm', {'name': widget.title}),
      confirmText: captionForHeaderedPlaylist(i18n, 'clear'),
    );
    if (confirmed) {
      if (!mounted) return;
      await runMusicShareAction(context, () async {
        final songsById = {for (final song in widget.songs) song.id: song};
        final songIds = await _scopeIds(
          widget.songs.map((song) => song.id).toList(),
        );
        if (!mounted) return;
        await widget.onClear?.call();
        if (mounted)
          _showUndoRemoveSongs(songIds, originalSongsById: songsById);
      });
    }
  }

  Future<bool> _requestConfirm({
    required String title,
    required String message,
    required String confirmText,
  }) async {
    return showPopupConfirmDialog(
      context: context,
      title: title,
      message: message,
      confirmLabel: confirmText,
    );
  }
}
