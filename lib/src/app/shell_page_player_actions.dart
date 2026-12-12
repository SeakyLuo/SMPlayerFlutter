part of 'shell_page.dart';

extension _SmPlayerShellPlayerActions on _SmPlayerShellPageState {
  Widget _buildMiniModeHost() {
    return Consumer(
      builder: (context, ref, _) {
        ref.watch(
          mediaControlControllerProvider.select(
            (controller) => (
              track: controller.state.track,
              selectedQueueIndex: controller.state.selectedQueueIndex,
              disabled: controller.state.disabled,
              isPlaying: controller.state.isPlaying,
              playbackStatus: controller.state.playbackStatus,
              volume: controller.state.volume,
              isMuted: controller.state.isMuted,
              mode: controller.state.mode,
              durationSeconds: controller.state.durationSeconds,
              isProgressSeeking: controller.state.isProgressSeeking,
              restartThresholdReached:
                  controller.state.progressSeconds >
                  previousTrackRestartThresholdSeconds,
            ),
          ),
        );
        final mediaControlState = _mediaControlController.state;
        final snapshot = ref.watch(libraryContentDataProvider).valueOrNull;
        final recentSongs = ref.watch(recentSongsProvider);
        _scheduleRestorePlaybackTrack(snapshot);
        final currentSong =
            ref.watch(
              librarySongOverridesProvider.select(
                (songs) => songs[mediaControlState.track.id],
              ),
            ) ??
            _resolvePlayerSong(mediaControlState, snapshot);
        _ensurePlayerArtworkResolved(currentSong, ref);
        final settings = _settingsController.snapshot;
        final playbackSongIds =
            snapshot == null ? const <int>[] : _playbackSongIds(snapshot);
        final previousButtonRestartsTrack =
            playbackSongIds.isNotEmpty &&
            shouldRestartCurrentTrackForPrevious(
              progressSeconds: mediaControlState.progressSeconds,
              queueLength: playbackSongIds.length,
              restartAfterThresholdEnabled:
                  settings.previousButtonRestartsTrack,
            );
        final i18n =
            ref.watch(smPlayerI18nProvider).valueOrNull ??
            const SmPlayerI18n(locale: smPlayerFallbackLocale, messages: {});
        return _layoutMiniMode(
          Stack(
            fit: StackFit.expand,
            children: [
              MiniModeSurface(
                state: mediaControlState,
                i18n: i18n,
                currentSong: currentSong,
                repository: ref.read(libraryRepositoryProvider),
                playerLyricsSource: settings.playerLyricsSource,
                lyricsRefreshRevision: _playerLyricsRefreshRevision,
                previousButtonRestartsTrack: previousButtonRestartsTrack,
                activePanel: _miniModePanel,
                onExit: _exitMiniMode,
                onOpenLyrics:
                    () => _toggleMiniModePanel(MiniModePanel.lyrics, ref, i18n),
                onOpenQueue:
                    () => _toggleMiniModePanel(MiniModePanel.queue, ref, i18n),
                onOpenMore: (anchor) async {
                  if (Platform.isMacOS) {
                    final button = anchor.findRenderObject() as RenderBox;
                    await _showMiniModeMoreMenu(
                      anchor,
                      ref,
                      i18n,
                      button.localToGlobal(
                        button.size.topRight(const Offset(0, -4)),
                      ),
                      useNativeMenu: true,
                    );
                  } else {
                    await _toggleMiniModePanel(MiniModePanel.more, ref, i18n);
                  }
                },
                onTogglePlayPause: _togglePlayPauseFromCurrentQueue,
                onPrevious: _playPreviousFromCurrentQueue,
                onForcePrevious: () {
                  _playPreviousFromCurrentQueue(forcePrevious: true);
                },
                onNext: _playNextFromCurrentQueue,
                onSeek: _mediaControlController.onSeek,
                onBeginSeek: _mediaControlController.onBeginSeek,
                onEndSeek: _mediaControlController.onEndSeek,
                onToggleFavorite:
                    currentSong == null
                        ? _mediaControlController.onToggleFavorite
                        : () {
                          _togglePlayerFavorite(ref, currentSong);
                        },
                onPlayWithoutTrack: _playWithoutTrack,
                onCyclePlaybackMode: _mediaControlController.cyclePlaybackMode,
                onToggleShuffle: _toggleShufflePlayback,
                onToggleRepeat: _mediaControlController.onToggleRepeat,
                onToggleRepeatOne: _mediaControlController.onToggleRepeatOne,
                onToggleMute: _mediaControlController.onToggleMute,
                onVolumeChange: _mediaControlController.onVolumeChange,
                onOpenVoiceAssistant:
                    supportsVoiceAssistant()
                        ? () {
                          return _showVoiceAssistantDialog(snapshot, i18n);
                        }
                        : null,
                onWindowDragStart: _startWindowDrag,
                onWindowDragEnd: _stopWindowDrag,
              ),
              Consumer(
                builder: (context, ref, _) {
                  ref.watch(
                    mediaControlControllerProvider.select(
                      (controller) => controller.state.progressSeconds.round(),
                    ),
                  );
                  _syncDesktopFeatures(
                    i18n: i18n,
                    snapshot: snapshot,
                    recentSongs: recentSongs,
                    mediaControlState: _mediaControlController.state,
                    currentSong: currentSong,
                  );
                  return const SizedBox.shrink();
                },
              ),
            ],
          ),
          ref,
          i18n,
        );
      },
    );
  }

  void _quickPlayLibrary(WidgetRef ref) {
    unawaited(_quickPlayLibraryAsync(ref));
  }

  bool _togglePlayerTransport() {
    if (_mediaControlController.state.track.id != null) {
      return _togglePlayPauseFromCurrentQueue();
    }
    _playWithoutTrack();
    return true;
  }

  void _playWithoutTrack() {
    unawaited(
      runMusicShareAction(context, () async {
        final LibraryContentData snapshot = await ref.read(
          libraryContentDataProvider.future,
        );
        if (!mounted) return;
        final state = _mediaControlController.state;
        if (state.track.id != null) {
          if (!state.isPlaying) _mediaControlController.onTogglePlayPause();
          return;
        }
        final songIds = _playbackSongIds(snapshot);
        if (songIds.isNotEmpty) {
          _playQueueIndex(snapshot, songIds, 0);
          return;
        }
        await _quickPlayLibraryAsync(ref, onlyIfQueueEmpty: true);
      }, failureMessageKey: 'song.updateFailed'),
    );
  }

  Future<void> _quickPlayLibraryAsync(
    WidgetRef ref, {
    bool onlyIfQueueEmpty = false,
  }) async {
    final i18n = context.smPlayerI18n;
    final songIds = await sourceQuickPlaySongIds(
      ref: ref,
      unknownAlbumName: i18n.t('common.albumUnknown'),
    );
    if (!mounted) return;
    if (songIds.isEmpty) {
      return;
    }
    final snapshot = ref.read(libraryContentDataProvider).requireValue;
    if (onlyIfQueueEmpty &&
        (_mediaControlController.state.track.id != null ||
            _playbackSongIds(snapshot).isNotEmpty)) {
      return;
    }
    replaceNowPlayingQueueAndPlayIndex(
      ref: ref,
      snapshot: snapshot,
      i18n: i18n,
      songIds: songIds,
      queueIndex: 0,
      mediaController: _mediaControlController,
      showQueueUpdatedNotification: !onlyIfQueueEmpty,
    );
  }

  void _togglePlayerFavorite(WidgetRef ref, LibrarySong song) {
    if (!_pendingPlayerFavoriteSongIds.add(song.id)) return;
    final nextFavorite = !_mediaControlController.state.track.favorite;
    unawaited(() async {
      try {
        await setSongsFavorite(ref, [song.id], nextFavorite);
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
        _pendingPlayerFavoriteSongIds.remove(song.id);
      }
    }());
  }

  void _addPlayerSongToNowPlaying(WidgetRef ref, LibrarySong song) {
    unawaited(
      addSongsToNowPlayingWithUndo(
        context: context,
        ref: ref,
        i18n: context.smPlayerI18n,
        songIds: [song.id],
      ),
    );
  }

  void _addPlayerSongToPlaylist(
    WidgetRef ref,
    LibrarySong song,
    int playlistId,
  ) {
    unawaited(
      addSongsToPlaylistWithUndo(
        context: context,
        ref: ref,
        i18n: context.smPlayerI18n,
        playlistId: playlistId,
        songIds: [song.id],
      ),
    );
  }

  void _showUndo(String message, FutureOr<void> Function() action) {
    showUndoableNotification(
      context: context,
      i18n: context.smPlayerI18n,
      message: message,
      onUndo: action,
    );
  }

  Future<void> _revealPath(String targetPath) async {
    await revealItemInFolder(targetPath);
  }

  Future<void> _createPlaylistFromNavigation({
    required BuildContext context,
    required WidgetRef ref,
    required SmPlayerI18n i18n,
    required LibraryContentData? snapshot,
  }) async {
    try {
      if (!canCreateSourcePlaylist()) {
        throw const MusicShareException('share.readOnlyPermission');
      }
      final currentSnapshot =
          snapshot ?? await ref.read(libraryContentDataProvider.future);
      if (!context.mounted || currentSnapshot == null) {
        return;
      }

      final name = await showSmPlayerInputDialog(
        context: context,
        i18n: i18n,
        title: i18n.t('playlists.createNew'),
        defaultValue: getNextPlaylistName(
          i18n.t('common.playlist'),
          currentSnapshot.playlists
              .where(
                (p) => playlistBelongsToSource(
                  p,
                  activeMusicShareAccess!.selectedSource,
                ),
              )
              .toList(),
        ),
        placeholder: i18n.t('playlists.namePlaceholder'),
        confirmText: i18n.t('playlists.create'),
        validate: (name) {
          return validatePlaylistName(
            name,
            currentSnapshot.playlists
                .where(
                  (p) => playlistBelongsToSource(
                    p,
                    activeMusicShareAccess!.selectedSource,
                  ),
                )
                .toList(),
            '',
            i18n,
          );
        },
      );
      if (name == null) {
        return;
      }

      if (!context.mounted) return;
      await createPlaylistAndSync(
        context: context,
        ref: ref,
        i18n: i18n,
        name: name,
        songIds: const [],
      );
    } catch (error) {
      if (context.mounted)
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

  Future<void> _duplicatePlaylistFromNavigation({
    required WidgetRef ref,
    required LibraryContentData? snapshot,
    required LibraryPlaylist playlist,
  }) async {
    try {
      final currentSnapshot =
          snapshot ?? await ref.read(libraryContentDataProvider.future);
      if (currentSnapshot == null) {
        return;
      }
      if (!mounted) return;
      final duplicate = await withAppLoadingNotification(
        context.smPlayerI18n.t('nowPlaying.loading'),
        () => ref
            .read(libraryRepositoryProvider)
            .createPlaylist(
              getNextPlaylistName(playlist.name, currentSnapshot.playlists),
              playlist.songIds,
              playlist.source,
            ),
      );
      patchLibraryPlaylistOverride(ref, duplicate);
      if (mounted) {
        showPlaylistCreatedNotification(
          context: context,
          i18n: context.smPlayerI18n,
          playlist: duplicate,
        );
      }
    } catch (error) {
      if (context.mounted)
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

  Future<void> _renamePlaylistFromNavigation({
    required BuildContext context,
    required WidgetRef ref,
    required SmPlayerI18n i18n,
    required LibraryContentData? snapshot,
    required LibraryPlaylist playlist,
  }) async {
    try {
      final currentSnapshot =
          snapshot ?? await ref.read(libraryContentDataProvider.future);
      if (currentSnapshot == null || !context.mounted) {
        return;
      }

      final name = await showSmPlayerInputDialog(
        context: context,
        i18n: i18n,
        title: i18n.t('playlists.rename'),
        defaultValue: playlist.name,
        placeholder: i18n.t('playlists.namePlaceholder'),
        confirmText: i18n.t('playlists.rename'),
        validate: (name) {
          return validatePlaylistName(
            name,
            currentSnapshot.playlists
                .where(
                  (p) => playlistBelongsToSource(
                    p,
                    activeMusicShareAccess!.selectedSource,
                  ),
                )
                .toList(),
            playlist.name,
            i18n,
          );
        },
      );
      if (name == null || name == playlist.name) {
        return;
      }

      if (!context.mounted) return;
      await withAppLoadingNotification(
        i18n.t('nowPlaying.loading'),
        () => ref
            .read(libraryRepositoryProvider)
            .renamePlaylist(playlist.id, name),
      );
      patchLibraryPlaylistOverride(ref, playlist.copyWith(name: name));
    } catch (error) {
      if (context.mounted)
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

  Future<void> _deletePlaylistFromNavigation({
    required WidgetRef ref,
    required SmPlayerI18n i18n,
    required LibraryContentData? snapshot,
    required LibraryPlaylist playlist,
  }) async {
    try {
      final currentSnapshot =
          snapshot ?? await ref.read(libraryContentDataProvider.future);
      if (currentSnapshot == null) {
        return;
      }
      if (!mounted) return;
      await withAppLoadingNotification(
        i18n.t('nowPlaying.loading'),
        () => ref.read(libraryRepositoryProvider).deletePlaylist(playlist.id),
      );
      removeLibraryPlaylistOverride(ref, playlist.id);
      _showUndo(
        i18n.t('notification.playlistRemoved', {'name': playlist.name}),
        () async {
          await ref.read(libraryRepositoryProvider).restorePlaylist(playlist);
          patchLibraryPlaylistOverride(ref, playlist);
        },
      );
    } catch (error) {
      if (context.mounted)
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

  Future<void> _reorderPlaylistsFromNavigation({
    required WidgetRef ref,
    required List<int> playlistIds,
  }) async {
    try {
      await withAppLoadingNotification(
        context.smPlayerI18n.t('nowPlaying.loading'),
        () => ref.read(libraryRepositoryProvider).reorderPlaylists(playlistIds),
      );
      setLibraryPlaylistOrder(ref, playlistIds);
    } catch (error) {
      if (context.mounted)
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

  void _createPlaylistFromNavigationAction(WidgetRef ref) {
    final snapshot = ref.read(libraryContentDataProvider).valueOrNull;
    final i18n = ref.read(smPlayerI18nProvider).value ?? context.smPlayerI18n;
    unawaited(
      _createPlaylistFromNavigation(
        context: _shellFrameKey.currentContext!,
        ref: ref,
        i18n: i18n,
        snapshot: snapshot,
      ),
    );
  }

  void _renamePlaylistFromNavigationAction(
    WidgetRef ref,
    LibraryPlaylist playlist,
  ) {
    final snapshot = ref.read(libraryContentDataProvider).valueOrNull;
    final i18n = ref.read(smPlayerI18nProvider).value ?? context.smPlayerI18n;
    unawaited(
      _renamePlaylistFromNavigation(
        context: _shellFrameKey.currentContext!,
        ref: ref,
        i18n: i18n,
        snapshot: snapshot,
        playlist: playlist,
      ),
    );
  }
}
