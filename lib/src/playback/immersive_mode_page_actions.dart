part of 'immersive_mode_page.dart';

extension _ImmersiveModePageActions on _ImmersiveModePageState {
  LibraryDataQuery _watchQueuePage(
    List<int> ids,
    Map<int, LibrarySong> songsById,
  ) {
    final query = LibraryDataQuery(
      LibraryQueryKind.queue,
      limit: 200,
      useSongIds: true,
      songIds: ids,
    );
    if ((widget.onCloseQueueSheet != null || _isPlaylistOpen) &&
        ids.isNotEmpty) {
      listenLibraryPageFailure(ref, query);
      final page = ref.watch(libraryPagedQueryProvider(query)).valueOrNull;
      if (page != null) {
        final rows = applyFavoriteOverridesToSongs(
          page.songRows.values.toList(),
          ref.watch(libraryFavoriteOverridesProvider),
          ref.watch(librarySongOverridesProvider),
        );
        for (final song in rows) {
          songsById[song.id] = song;
        }
      }
    }
    return query;
  }

  void _loadQueueRow(LibraryDataQuery query, int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || (!_isPlaylistOpen && widget.onCloseQueueSheet == null))
        return;
      final provider = libraryPagedQueryProvider(query);
      if (!ref.exists(provider) || !ref.read(provider).hasValue) return;
      final pages = ref.read(provider.notifier);
      if (!pages.hasWindow(index)) {
        unawaited(runMusicShareAction(context, () => pages.loadWindow(index)));
      }
    });
  }

  VoidCallback? _songDetailAction(
    LibrarySong? song,
    SmPlayerShellActions? shellActions, {
    required bool artist,
  }) {
    final exit = shellActions?.onExitImmersiveMode;
    final navigate = shellActions?.onNavigate;
    if (song == null || exit == null || navigate == null) return null;
    return () => runMusicShareAction(context, () async {
      if (_isExiting) return;
      final i18n = context.smPlayerI18n;
      final location =
          artist
              ? Uri(
                path: '/artists',
                queryParameters: {
                  'artist': primaryImmersiveModeArtist(song, i18n),
                },
              ).toString()
              : albumDetailLocation(
                displayImmersiveModeAlbum(song, i18n),
                unknownArtistGroup:
                    song.album.trim().isEmpty
                        ? _unknownAlbumArtistGroup(song)
                        : null,
              );
      final share = ref.read(musicShareProvider);
      final device = song.source.deviceId;
      if (device != share.selectedSource) {
        await share.selectSource(device);
      }
      if (!mounted || _isExiting) return;
      _exitImmersiveMode(shellActions, onExitStarted: () => navigate(location));
    });
  }

  Future<void> _showMoreMenu(
    BuildContext buttonContext,
    LibrarySong? currentSong,
    LibraryContentData snapshot,
    List<int> queueSongIds, {
    required List<LibrarySong> recentSongs,
    required SmPlayerShellActions? shellActions,
    required bool isCompact,
  }) async {
    final mediaController = ref.read(mediaControlControllerProvider);
    final settings = smPlayerGlobalSettingsSnapshot;
    final songsById = {for (final song in snapshot.songs) song.id: song};
    final queueSongs = [
      for (final songId in queueSongIds)
        if (songsById[songId] case final song?) song,
    ];
    await showMediaControlMoreMenu(
      context: buttonContext,
      i18n: context.smPlayerI18n,
      isMuted: mediaController.state.isMuted,
      volumeValue: mediaController.state.volume,
      desktopLyricsEnabled: settings.desktopLyricsEnabled,
      onToggleDesktopLyrics: shellActions?.onToggleDesktopLyrics,
      alwaysShowQuickPlay: true,
      randomPlayDisabled: queueSongIds.isEmpty && snapshot.songs.isEmpty,
      loadRandomPlaySubmenu:
          (context) => loadSourceShuffleMenu(
            context,
            context.smPlayerI18n,
            _playQueueSongIds,
            nowPlayingQuickPlayLimit,
          ),
      randomPlaySubmenu: buildQueueShuffleMenuFlyoutItems(
        i18n: context.smPlayerI18n,
        songs: queueSongs,
        onPlaySongs: _playSongIds,
      ),
      onVolumeChange: mediaController.onVolumeChange,
      onToggleMute: mediaController.onToggleMute,
      isCompact: isCompact,
      onQuickPlay: () => _quickPlay(),
      onToggleFavorite:
          currentSong == null
              ? mediaController.onToggleFavorite
              : () {
                unawaited(
                  _toggleSongsFavorite([currentSong.id], !currentSong.favorite),
                );
              },
      onToggleWindowFullScreen: shellActions?.onToggleWindowFullScreen,
      isWindowFullScreen: shellActions?.isWindowFullScreen ?? false,
      onEnterMiniMode: shellActions?.onEnterMiniMode,
      showFavoriteWhenUnavailable: true,
      currentSong: currentSong,
      nowPlayingSongIds: queueSongIds,
      playlists: _effectivePlaylists(snapshot.playlists),
      onResolvePreferenceLevel:
          currentSong == null
              ? null
              : () => _getSongPreferenceLevel(currentSong.id),
      onAddToNowPlaying:
          currentSong == null ? null : () => _addSongToNowPlaying(currentSong),
      onCreatePlaylist:
          currentSong == null
              ? null
              : (name) {
                unawaited(_createPlaylist(name, [currentSong.id]));
              },
      onAddToPlaylist:
          currentSong == null
              ? null
              : (playlistId) {
                unawaited(_addSongsToPlaylist(playlistId, [currentSong.id]));
              },
      onUndoPreference:
          currentSong == null
              ? null
              : () => _undoSongPreference(currentSong.id),
      onSetPreference:
          currentSong == null
              ? null
              : (level) =>
                  _setSongPreference(currentSong.id, currentSong.title, level),
      onPlayArtist:
          currentSong == null
              ? null
              : () => _playArtist(currentSong, snapshot.songs),
      onPlayAlbum:
          currentSong == null
              ? null
              : () => _playAlbum(currentSong, snapshot.songs),
      onSeeArtist: _songDetailAction(currentSong, shellActions, artist: true),
      onSeeAlbum: _songDetailAction(currentSong, shellActions, artist: false),
      onSeeMusicInfo:
          currentSong == null
              ? null
              : () => _openMusicDialog(SongDialogMode.properties),
      onSeeLyrics:
          currentSong == null
              ? null
              : () => _openMusicDialog(SongDialogMode.lyrics),
      onSeeAlbumArt:
          currentSong == null
              ? null
              : () => _openMusicDialog(SongDialogMode.albumArt),
      onLocateLocal:
          currentSong == null ||
                  shellActions?.onExitImmersiveMode == null ||
                  shellActions?.onNavigate == null
              ? null
              : () => locateSongInLocal(
                context,
                currentSong.id,
                onNavigate: (location) {
                  shellActions!.onExitImmersiveMode!();
                  shellActions.onNavigate!(location);
                },
              ),
      onSeeLocal:
          currentSong == null ? null : () => _revealPath(currentSong.path),
    );
  }

  void _toggleShufflePlayback() {
    final mediaController = ref.read(mediaControlControllerProvider);
    final enablingShuffle = mediaController.state.mode != PlaybackMode.shuffle;
    int? selectedQueueIndex;
    if (enablingShuffle) {
      final snapshot = ref.read(libraryContentDataProvider).valueOrNull;
      final songIds = snapshot?.nowPlaying.songIds ?? const <int>[];
      if (songIds.isNotEmpty) {
        final nextSongIds = shufflePlaybackQueueForCurrentTrack(
          songIds,
          mediaController.state.track.id,
        );
        _replaceQueue(nextSongIds);
        final nextQueueIndex = currentPlaybackQueueIndex(
          nextSongIds,
          mediaController.state.track.id,
        );
        selectedQueueIndex = nextQueueIndex > -1 ? nextQueueIndex : null;
      }
    }
    mediaController.onToggleShuffle(selectedQueueIndex: selectedQueueIndex);
  }

  void _playQueueTrack(
    LibrarySong song,
    List<int> visibleSongIds,
    int visibleIndex,
  ) {
    playNowPlayingOccurrence(
      ref: ref,
      snapshot: ref.read(libraryContentDataProvider).requireValue,
      i18n: context.smPlayerI18n,
      songId: song.id,
      displayedSongIds: visibleSongIds,
      displayedIndex: visibleIndex,
    );
  }

  void _playSongIds(List<int> songIds) {
    _playQueueSongIds(songIds.toList()..shuffle());
  }

  void _playQueueSongIds(List<int> songIds) {
    if (songIds.isEmpty) {
      return;
    }

    replaceNowPlayingQueueAndPlayIndex(
      ref: ref,
      snapshot: ref.read(libraryContentDataProvider).value!,
      i18n: context.smPlayerI18n,
      songIds: songIds,
      queueIndex: 0,
    );
  }

  Future<void> _quickPlay() async {
    final songIds = await sourceQuickPlaySongIds(
      ref: ref,
      unknownAlbumName: context.smPlayerI18n.t('common.albumUnknown'),
      randomLimit: nowPlayingQuickPlayLimit,
    );
    if (!mounted) return;
    _playQueueSongIds(songIds);
  }

  void _playAlbum(LibrarySong currentSong, List<LibrarySong> songs) {
    unawaited(
      playSourceGroup(
        context: context,
        ref: ref,
        song: currentSong,
        artist: false,
        onPlaySongs: _playQueueSongIds,
      ),
    );
  }

  void _playArtist(LibrarySong currentSong, List<LibrarySong> songs) {
    unawaited(
      playSourceGroup(
        context: context,
        ref: ref,
        song: currentSong,
        artist: true,
        onPlaySongs: _playQueueSongIds,
      ),
    );
  }

  bool _playNextFromQueue(List<int> songIds) {
    return _playQueueDirection(songIds, forward: true);
  }

  bool _togglePlayPauseFromQueue(List<int> songIds) {
    final controller = ref.read(mediaControlControllerProvider);
    if (controller.state.track.id != null) {
      controller.onTogglePlayPause();
      return true;
    }
    if (songIds.isEmpty) {
      return false;
    }
    _playExistingQueueIndex(songIds, 0);
    return true;
  }

  bool _playPreviousFromQueue(List<int> songIds, {bool forcePrevious = false}) {
    if (songIds.isEmpty) {
      return false;
    }
    final controller = ref.read(mediaControlControllerProvider);
    if (!forcePrevious &&
        shouldRestartCurrentTrackForPrevious(
          progressSeconds: controller.state.progressSeconds,
          queueLength: songIds.length,
          restartAfterThresholdEnabled:
              smPlayerGlobalSettingsSnapshot.previousButtonRestartsTrack,
        )) {
      controller.onSeek(0);
      return true;
    }
    return _playQueueDirection(songIds, forward: false);
  }

  bool _playQueueDirection(List<int> songIds, {required bool forward}) {
    final nextIndex = _directionIndex(songIds, forward);
    if (nextIndex == null) {
      return false;
    }

    _playExistingQueueIndex(songIds, nextIndex, forward: forward);
    return true;
  }

  int? _directionIndex(List<int> songIds, bool forward) {
    if (songIds.isEmpty) {
      return null;
    }

    final controller = ref.read(mediaControlControllerProvider);
    final snapshot = ref.read(libraryContentDataProvider).requireValue;
    return nextPlayableQueueIndex(
      songIds: songIds,
      songs: snapshot.songs,
      currentIndex: currentPlaybackQueueIndex(
        songIds,
        controller.state.track.id,
        controller.state.selectedQueueIndex ?? -1,
      ),
      mode: controller.state.mode,
      forward: forward,
      automatic: false,
    );
  }

  ResolveVinylSwipe _prepareVinylSwipe(
    List<int> ids,
    List<LibrarySong> songs,
    Map<int, LibrarySong> songsById,
    MediaControlState state,
  ) {
    final key = (
      ids,
      songs,
      state.track.id,
      state.selectedQueueIndex,
      state.mode,
    );
    if (_vinylQueueKey != key) {
      final previous = _resolveVinylSwipe(ids, songsById, false);
      final next = _resolveVinylSwipe(ids, songsById, true);
      _preparedVinylSwipe = (forward) => forward ? next : previous;
      _vinylQueueKey = key;
    }
    return _preparedVinylSwipe;
  }

  VinylSwipeTarget? _resolveVinylSwipe(
    List<int> ids,
    Map<int, LibrarySong> songs,
    bool forward,
  ) {
    final index = _directionIndex(ids, forward);
    if (index == null) return null;
    final id = ids[index];
    return (
      songId: id,
      artworkPath: songs[id]?.thumbnailPath ?? '',
      play:
          () async =>
              await _playExistingQueueIndex(ids, index, forward: forward) ==
              QueuePlayResult.played,
    );
  }

  Future<QueuePlayResult> _playExistingQueueIndex(
    List<int> songIds,
    int queueIndex, {
    bool forward = true,
  }) {
    return playQueueIndex(
      ref: ref,
      snapshot: ref.read(libraryContentDataProvider).requireValue,
      i18n: context.smPlayerI18n,
      songIds: songIds,
      queueIndex: queueIndex,
      forward: forward,
    );
  }

  void _replaceQueue(List<int> songIds) {
    final snapshot = ref.read(libraryContentDataProvider).value;
    final queueOverride = ref.read(nowPlayingQueueOverrideProvider);
    final currentSongIds = queueOverride ?? snapshot?.nowPlaying.songIds;
    if (currentSongIds != null) {
      syncMediaControlForQueueChange(
        mediaController: ref.read(mediaControlControllerProvider),
        currentSongIds: currentSongIds,
        nextSongIds: songIds,
      );
    }
    if (currentSongIds != null &&
        _sameImmersiveModeSongIds(currentSongIds, songIds)) {
      return;
    }
    setNowPlayingQueue(ref, songIds);
  }

  List<int> _currentQueueSongIds(List<int> fallback) {
    return ref.read(nowPlayingQueueOverrideProvider) ??
        ref.read(libraryContentDataProvider).valueOrNull?.nowPlaying.songIds ??
        fallback;
  }

  void _moveQueueSong(List<int> queueSongIds, int oldIndex, int newIndex) {
    _replaceQueue(
      reorderImmersiveModeQueueSongIds(queueSongIds, oldIndex, newIndex),
    );
  }

  void _removeQueueIndex(List<int> queueSongIds, int queueIndex) {
    final nextQueueSongIds = [
      for (var index = 0; index < queueSongIds.length; index += 1)
        if (index != queueIndex) queueSongIds[index],
    ];
    final nextPlayingQueueIndex = _nextQueueIndexAfterRemovingCurrentPlaying(
      queueSongIds,
      {queueIndex},
      nextQueueSongIds,
    );
    _replaceQueue(nextQueueSongIds);
    if (nextPlayingQueueIndex != null) {
      _playQueueSongAt(nextQueueSongIds, nextPlayingQueueIndex);
    }
  }

  void _removeSelectedQueueIndexes(
    List<int> queueSongIds,
    List<int> selectedIndexes,
    List<int> nextQueueSongIds,
  ) {
    final nextPlayingQueueIndex = _nextQueueIndexAfterRemovingCurrentPlaying(
      queueSongIds,
      selectedIndexes.toSet(),
      nextQueueSongIds,
    );
    _replaceQueue(nextQueueSongIds);
    if (nextPlayingQueueIndex != null) {
      _playQueueSongAt(nextQueueSongIds, nextPlayingQueueIndex);
    }
  }

  int? _nextQueueIndexAfterRemovingCurrentPlaying(
    List<int> queueSongIds,
    Set<int> removedIndexes,
    List<int> nextQueueSongIds,
  ) {
    final currentQueueIndex = _currentPlayingQueueIndex(queueSongIds);
    if (currentQueueIndex == null ||
        !removedIndexes.contains(currentQueueIndex) ||
        nextQueueSongIds.isEmpty) {
      return null;
    }
    var nextQueueIndex = 0;
    for (var index = 0; index < currentQueueIndex; index += 1) {
      if (!removedIndexes.contains(index)) {
        nextQueueIndex += 1;
      }
    }
    return nextQueueIndex < nextQueueSongIds.length ? nextQueueIndex : 0;
  }

  int? _currentPlayingQueueIndex(List<int> queueSongIds) {
    final mediaState = ref.read(mediaControlControllerProvider).state;
    if (!mediaState.isPlaying) {
      return null;
    }
    final trackId = mediaState.track.id;
    if (trackId == null) {
      return null;
    }
    final queueIndex = mediaState.selectedQueueIndex;
    if (queueIndex != null &&
        queueIndex >= 0 &&
        queueIndex < queueSongIds.length &&
        queueSongIds[queueIndex] == trackId) {
      return queueIndex;
    }
    final trackIndex = queueSongIds.indexOf(trackId);
    return trackIndex == -1 ? null : trackIndex;
  }

  void _playQueueSongAt(List<int> queueSongIds, int queueIndex) {
    playQueueIndex(
      ref: ref,
      snapshot: ref.read(libraryContentDataProvider).value!,
      i18n: context.smPlayerI18n,
      songIds: queueSongIds,
      queueIndex: queueIndex,
    );
  }

  void _playNext(List<int> queueSongIds, int queueIndex) {
    final mediaControlState = ref.read(mediaControlControllerProvider).state;
    _replaceQueue(
      playNextImmersiveModeQueueSongIds(
        queueSongIds,
        queueSongIds[queueIndex],
        mediaControlState.track.id,
        queueIndex,
        mediaControlState.selectedQueueIndex,
      ),
    );
  }

  Future<void> _createPlaylist(String name, List<int> songIds) async {
    await createPlaylistAndSync(
      context: context,
      ref: ref,
      i18n: context.smPlayerI18n,
      name: name,
      songIds: songIds,
    );
  }

  Future<void> _addSongsToPlaylist(int playlistId, List<int> songIds) async {
    await addSongsToPlaylistWithUndo(
      context: context,
      ref: ref,
      i18n: context.smPlayerI18n,
      playlistId: playlistId,
      songIds: songIds,
      useSingleSongCall: songIds.length == 1,
    );
  }

  Future<void> _toggleSongsFavorite(List<int> songIds, bool favorite) async {
    await setSongsFavoriteFromControl(ref, songIds, favorite);
  }

  void _addSongToNowPlaying(LibrarySong song) {
    unawaited(
      addSongsToNowPlayingWithUndo(
        context: context,
        ref: ref,
        i18n: context.smPlayerI18n,
        songIds: [song.id],
      ),
    );
  }

  Future<void> _setSongPreference(
    int songId,
    String title,
    String level,
  ) async {
    await ref
        .read(libraryRepositoryProvider)
        .addPreferenceItem('song', '$songId', title, level);
  }

  Future<String?> _getSongPreferenceLevel(int songId) {
    return ref
        .read(libraryRepositoryProvider)
        .getPreferenceLevel('song', '$songId');
  }

  Future<void> _undoSongPreference(int songId) async {
    await ref
        .read(libraryRepositoryProvider)
        .removePreferenceItem('song', '$songId');
  }

  Future<void> _deleteSongFromDisk(LibrarySong song) async {
    await requestDeleteSongFromDisk(
      context: context,
      ref: ref,
      i18n: context.smPlayerI18n,
      song: song,
    );
  }

  Future<void> _moveSongToFolder(LibrarySong song, String folderPath) async {
    await moveSongToFolderWithUndo(
      context: context,
      ref: ref,
      i18n: context.smPlayerI18n,
      song: song,
      folderPath: folderPath,
    );
  }

  void _exitImmersiveMode(
    SmPlayerShellActions? shellActions, {
    VoidCallback? onExitStarted,
  }) {
    if (_isExiting) return;
    _playerBarHideTimer?.cancel();
    _updateImmersiveState(() {
      _isExiting = true;
    });
    unawaited(_animateExit(shellActions));
    onExitStarted?.call();
  }

  Future<void> _animateExit(SmPlayerShellActions? shellActions) async {
    await _entranceController.reverse();
    shellActions?.onExitImmersiveMode?.call();
  }

  void _openMusicDialog(SongDialogMode mode) {
    _updateImmersiveState(() {
      _isPlaylistOpen = false;
      _dialogMode = mode;
    });
  }

  List<LibraryPlaylist> _effectivePlaylists(List<LibraryPlaylist> playlists) {
    return applyLibraryPlaylistOverridesToPlaylists(
      playlists,
      ref.read(libraryPlaylistOverridesProvider),
      ref.read(libraryDeletedPlaylistIdsProvider),
      ref.read(libraryPlaylistOrderProvider),
    );
  }

  Future<void> _revealPath(String targetPath) async {
    await revealItemInFolder(targetPath);
  }
}

@visibleForTesting
List<int> reorderImmersiveModeQueueSongIds(
  List<int> queueSongIds,
  int oldIndex,
  int newIndex,
) {
  return moveImmersiveModeQueueSongIds(queueSongIds, oldIndex, newIndex, false);
}

@visibleForTesting
List<int> moveImmersiveModeQueueSongIds(
  List<int> queueSongIds,
  int draggedIndex,
  int targetIndex,
  bool insertAfter,
) {
  if (draggedIndex == targetIndex) {
    return queueSongIds;
  }
  final nextSongIds = queueSongIds.toList();
  final songId = nextSongIds.removeAt(draggedIndex);
  final targetInsertIndex = targetIndex + (insertAfter ? 1 : 0);
  final adjustedTargetIndex =
      draggedIndex < targetInsertIndex
          ? targetInsertIndex - 1
          : targetInsertIndex;
  nextSongIds.insert(adjustedTargetIndex, songId);
  return nextSongIds;
}

@visibleForTesting
List<int> playNextImmersiveModeQueueSongIds(
  List<int> queueSongIds,
  int targetTrackId,
  int? currentTrackId,
  int targetIndex,
  int? currentTrackIndex,
) {
  final activeIndex = _currentPlaybackQueueIndex(
    queueSongIds,
    currentTrackId,
    currentTrackIndex ?? -1,
  );
  if (targetIndex > -1 &&
      targetIndex < queueSongIds.length &&
      queueSongIds[targetIndex] == targetTrackId) {
    return _movePlaybackQueueSong(
      queueSongIds,
      targetIndex,
      activeIndex + (targetIndex < activeIndex ? 0 : 1),
      currentTrackId,
      currentTrackIndex ?? -1,
    );
  }
  return _addPlaybackQueueSong(queueSongIds, targetTrackId, activeIndex + 1);
}

int _currentPlaybackQueueIndex(
  List<int> queueSongIds,
  int? currentTrackId,
  int currentTrackIndex,
) {
  if (currentTrackId == null) {
    return -1;
  }
  if (currentTrackIndex > -1 &&
      currentTrackIndex < queueSongIds.length &&
      queueSongIds[currentTrackIndex] == currentTrackId) {
    return currentTrackIndex;
  }
  return queueSongIds.indexOf(currentTrackId);
}

List<int> _addPlaybackQueueSong(
  List<int> queueSongIds,
  int songId,
  int insertIndex,
) {
  final nextSongIds = queueSongIds.toList();
  nextSongIds.insert(insertIndex, songId);
  return nextSongIds;
}

List<int> _movePlaybackQueueSong(
  List<int> queueSongIds,
  int from,
  int to,
  int? currentTrackId,
  int currentTrackIndex,
) {
  if (from == to) {
    return queueSongIds;
  }

  final nextSongIds = queueSongIds.toList();
  final current = nextSongIds[from];

  if (from ==
      _currentPlaybackQueueIndex(
        nextSongIds,
        currentTrackId,
        currentTrackIndex,
      )) {
    final stepCount = (from - to).abs();
    if (stepCount == 0 || to >= nextSongIds.length) {
      return queueSongIds;
    }
    for (var index = 0; index < stepCount; index += 1) {
      final item = nextSongIds[to];
      nextSongIds.removeAt(to);
      nextSongIds.insert(from, item);
    }
    return nextSongIds;
  }

  nextSongIds.removeAt(from);
  nextSongIds.insert(
    to > nextSongIds.length ? nextSongIds.length : to,
    current,
  );
  return nextSongIds;
}

String _unknownAlbumArtistGroup(LibrarySong song) {
  // Match the album query's distinct, sorted MusicArtist names and legacy tag.
  final artists =
      song.artists.where((name) => name.isNotEmpty).toSet().toList()..sort();
  return jsonEncode(
    artists.isNotEmpty ? artists : [if (song.artist.isNotEmpty) song.artist],
  );
}
