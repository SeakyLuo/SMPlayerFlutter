part of 'shell_page.dart';

extension _SmPlayerShellQueueMethods on _SmPlayerShellPageState {
  void _playSongQueue(List<LibrarySong> songs) {
    final songIds = songs.map((song) => song.id).toList();
    replaceNowPlayingQueueAndPlayIndex(
      ref: ref,
      snapshot: ref.read(libraryContentDataProvider).value!,
      i18n: context.smPlayerI18n,
      songIds: songIds,
      queueIndex: 0,
      mediaController: _mediaControlController,
    );
  }

  bool _playNextFromCurrentQueue({bool automatic = false}) {
    return _playQueueDirection(forward: true, automatic: automatic);
  }

  Future<void> _playFromTransport({
    required bool forward,
    bool forcePrevious = false,
  }) async {
    Future<void>? pending;
    void onResolving(Future<void> task) => pending = task;
    if (forward) {
      _playQueueDirection(
        forward: true,
        automatic: false,
        onResolving: onResolving,
      );
    } else {
      _playPreviousFromCurrentQueue(
        forcePrevious: forcePrevious,
        onResolving: onResolving,
      );
    }
    await pending;
  }

  bool _playPreviousFromCurrentQueue({
    bool forcePrevious = false,
    ValueChanged<Future<void>>? onResolving,
  }) {
    final snapshot = ref.read(libraryContentDataProvider).valueOrNull;
    if (snapshot == null) {
      return false;
    }
    final playbackSongIds = _playbackSongIds(snapshot);
    if (playbackSongIds.isEmpty) {
      return false;
    }
    final progressSeconds = _audioPlayer.position.inMilliseconds / 1000;
    final current =
        snapshot.songs
            .where((song) => song.id == _mediaControlController.state.track.id)
            .firstOrNull;
    if (!forcePrevious &&
        current != null &&
        _loadedAudioTrackId == current.id &&
        _loadedAudioPath == current.path &&
        shouldRestartCurrentTrackForPrevious(
          progressSeconds: progressSeconds,
          queueLength: playbackSongIds.length,
          restartAfterThresholdEnabled:
              _settingsController.snapshot.previousButtonRestartsTrack,
        )) {
      unawaited(_audioPlayer.seek(Duration.zero));
      _syncingAudioPlayer = true;
      _mediaControlController.syncPlaybackProgress(0);
      if (!_mediaControlController.state.isPlaying) {
        _mediaControlController.setTrackLoading(false);
      }
      _syncingAudioPlayer = false;
      _settingsController.savePlaybackSettingsImmediate(
        const PlaybackSettingsUpdate(musicProgress: 0),
      );
      return true;
    }
    return _playQueueDirection(
      forward: false,
      automatic: false,
      onResolving: onResolving,
    );
  }

  bool _playQueueDirection({
    required bool forward,
    required bool automatic,
    ValueChanged<Future<void>>? onResolving,
  }) {
    final snapshot = ref.read(libraryContentDataProvider).valueOrNull;
    if (snapshot == null) {
      return false;
    }
    final playbackSongIds = _playbackSongIds(snapshot);
    if (playbackSongIds.isEmpty) {
      return false;
    }

    var currentIndex = _currentQueueIndex(snapshot, playbackSongIds);
    if (automatic && forward && currentIndex == -1) {
      currentIndex = uniquePlaybackQueueIndex(
        playbackSongIds,
        _mediaControlController.state.track.id,
      );
    }
    if (automatic &&
        forward &&
        _mediaControlController.state.mode == PlaybackMode.shuffle &&
        _settingsController.snapshot.shuffleAfterOneRound &&
        currentIndex >= playbackSongIds.length - 1) {
      return _shuffleAndPlayNextRound(snapshot, playbackSongIds, onResolving);
    }

    final nextIndex = nextPlayableQueueIndex(
      songIds: playbackSongIds,
      songs: snapshot.songs,
      currentIndex: currentIndex,
      mode: _mediaControlController.state.mode,
      forward: forward,
      automatic: automatic,
    );
    if (nextIndex == null) {
      return false;
    }
    if (automatic && nextIndex == currentIndex) {
      final trackId = _mediaControlController.state.track.id;
      final loadSerial = _audioLoadSerial;
      unawaited(
        _audioPlayer.seek(Duration.zero).then((_) async {
          if (!_isCurrentAudioLoad(loadSerial)) return;
          final current = _mediaControlController.state;
          if (current.track.id == trackId && current.isPlaying) {
            await _resumeAudioPlayer(loadSerial);
          }
        }),
      );
      _syncingAudioPlayer = true;
      _mediaControlController.syncPlaybackProgress(0);
      _mediaControlController.setPlaybackActive(true);
      _syncingAudioPlayer = false;
      return true;
    }

    return _playQueueIndex(
      snapshot,
      playbackSongIds,
      nextIndex,
      forward: forward,
      onResolving: onResolving,
    );
  }

  bool _shuffleAndPlayNextRound(
    LibraryContentData snapshot,
    List<int> playbackSongIds,
    ValueChanged<Future<void>>? onResolving,
  ) {
    final nextSongIds = shuffleNextRoundSongIds(
      playbackSongIds,
      _mediaControlController.state.track.id,
    );
    final first = nextPlayableQueueIndex(
      songIds: nextSongIds,
      songs: snapshot.songs,
      currentIndex: -1,
      mode: PlaybackMode.once,
      forward: true,
      automatic: false,
    );
    if (first == null) return false;
    setNowPlayingQueue(ref, nextSongIds);
    return _playQueueSong(
      snapshot,
      nextSongIds,
      first,
      onResolving: onResolving,
    );
  }

  List<int> _playbackSongIds(LibraryContentData snapshot) =>
      (ref.read(nowPlayingQueueOverrideProvider) ?? snapshot.nowPlaying.songIds)
          .toList();

  int _currentQueueIndex(
    LibraryContentData snapshot, [
    List<int>? playbackSongIds,
  ]) {
    return currentPlaybackQueueIndex(
      playbackSongIds ?? _playbackSongIds(snapshot),
      _mediaControlController.state.track.id,
      _mediaControlController.state.selectedQueueIndex ?? -1,
    );
  }

  bool _playQueueIndex(
    LibraryContentData snapshot,
    List<int> playbackSongIds,
    int queueIndex, {
    bool forward = true,
    ValueChanged<Future<void>>? onResolving,
  }) {
    final played = _playQueueSong(
      snapshot,
      playbackSongIds,
      queueIndex,
      forward: forward,
      onResolving: onResolving,
    );
    if (!played) {
      return false;
    }
    return true;
  }

  bool _playQueueSong(
    LibraryContentData snapshot,
    List<int> songIds,
    int queueIndex, {
    bool forward = true,
    ValueChanged<Future<void>>? onResolving,
  }) {
    _playbackTrackRestored = true;
    final revision = ++_queueLoadRevision;
    final task = _resolveQueueTrack(
      snapshot,
      songIds,
      queueIndex,
      revision,
      forward,
    );
    onResolving?.call(task);
    unawaited(task);
    return true;
  }

  Future<void> _resolveQueueTrack(
    LibraryContentData snapshot,
    List<int> songIds,
    int queueIndex,
    int revision,
    bool forward,
  ) async {
    final i18n = context.smPlayerI18n;
    try {
      var index = queueIndex;
      // Playback already loads the following song. Avoid a second, queue-wide
      // network request before refreshing the next pair of tracks.
      final target =
          snapshot.songs.where((song) => song.id == songIds[index]).firstOrNull;
      if (target == null || !canPlayLibrarySong(target)) {
        final paths = await ref.read(queueReferencesProvider)(songIds);
        if (!mounted || revision != _queueLoadRevision) return;
        bool available(int id) {
          final path = paths[id];
          return path != null &&
              (!isRemoteMusicPath(path) ||
                  activeMusicShareAccess!.isOnline(path) ||
                  activeMusicShareAccess!.hasCachedAudio(path));
        }

        for (
          var checked = 0;
          checked < songIds.length && !available(songIds[index]);
          checked++
        ) {
          final next = nextQueueIndexForPlayback(
            queueLength: songIds.length,
            currentIndex: index,
            mode:
                _mediaControlController.state.mode == PlaybackMode.repeatOne
                    ? PlaybackMode.once
                    : _mediaControlController.state.mode,
            forward: forward,
            automatic: false,
          );
          if (next == null) break;
          index = next;
        }
        if (!available(songIds[index])) {
          SystemLog.playback(
            'no playable songs queue=${songIds.length} references=${paths.length}',
          );
          showAppNotification(
            context: context,
            message: i18n.t('random.noPlayableSongs'),
          );
          return;
        }
      }
      final startSeconds = resolveQueuePlaybackStartSeconds(
        currentTrackId: _mediaControlController.state.track.id,
        nextTrackId: songIds[index],
        currentQueueIndex: _mediaControlController.state.selectedQueueIndex,
        nextQueueIndex: index,
        currentProgressSeconds: _mediaControlController.state.progressSeconds,
      );
      final result = await playQueueIndex(
        ref: ref,
        snapshot: snapshot,
        i18n: i18n,
        songIds: songIds,
        queueIndex: index,
        mediaController: _mediaControlController,
        progressSeconds: startSeconds,
        forward: forward,
      );
      SystemLog.playback(
        'queue revision=$revision index=$index result=${result.name}',
      );
      if (!mounted ||
          revision != _queueLoadRevision ||
          result != QueuePlayResult.played) {
        return;
      }
      _settingsController.savePlaybackSettingsImmediate(
        PlaybackSettingsUpdate(
          lastMusicIndex: index,
          musicProgress: startSeconds,
        ),
      );
    } catch (error, stack) {
      SystemLog.playback(
        'queue resolution failed revision=$revision',
        error: error,
      );
      SystemLog.error('Playback queue resolution failed', error, stack);
      if (mounted && revision == _queueLoadRevision) {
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

  Future<void> _randomPlayPlaylist(WidgetRef ref, int playlistId) async {
    final i18n = context.smPlayerI18n;
    final playlist = ref
        .read(currentLibraryPlaylistsProvider)
        .firstWhere((playlist) => playlist.id == playlistId);
    final adapter = ref
        .read(libraryRepositoryProvider)
        .dataSource(playlist.source);
    await runMusicShareAction(context, () async {
      final songs = await adapter.selectSongIds(
        LibrarySelectionRequest(
          LibrarySelectionKind.savedPlaylist,
          playlistId: playlistId,
        ),
      );
      if (!mounted) return;
      if (songs.isEmpty) {
        showAppNotification(
          context: context,
          message: i18n.t('random.noPlayableSongs'),
        );
        return;
      }
      await recordRecentPlaylistPlayback(ref, playlistId);
      if (!mounted) return;
      await replaceNowPlayingQueueAndPlayIndex(
        ref: ref,
        snapshot: ref.read(libraryContentDataProvider).requireValue,
        i18n: i18n,
        songIds: songs,
        queueIndex: 0,
        mediaController: _mediaControlController,
      );
    });
  }
}
