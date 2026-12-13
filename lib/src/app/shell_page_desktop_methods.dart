// ignore_for_file: invalid_use_of_protected_member

part of 'shell_page.dart';

extension _SmPlayerShellDesktopMethods on _SmPlayerShellPageState {
  void _syncDesktopFeatures({
    required SmPlayerI18n i18n,
    required LibraryContentData? snapshot,
    required List<LibrarySong> recentSongs,
    required MediaControlState mediaControlState,
    required LibrarySong? currentSong,
  }) {
    final settings = _settingsController.snapshot;
    final windowControlsLight = _isMiniMode || isAppNightMode(settings);
    if (_lastWindowControlsLight != windowControlsLight) {
      _lastWindowControlsLight = windowControlsLight;
      unawaited(
        _desktopFeatureService.setWindowControlsLight(windowControlsLight),
      );
    }

    if (Platform.isMacOS) _macMenus.sync(i18n, mediaControlState);
    final trayState = DesktopTrayState(
      appTitle: i18n.t('app.shell'),
      isPlaying: mediaControlState.isPlaying,
      isWindowVisible: _isWindowVisible,
      quitOnClose: settings.quitOnClose,
      labels: DesktopTrayLabels.fromI18n(i18n),
      recentSongs:
          recentSongs
              .take(desktopRecentSongLimit)
              .map(DesktopRecentSong.fromLibrarySong)
              .toList(),
    );
    if (_lastDesktopTraySignature != trayState.signature) {
      _lastDesktopTraySignature = trayState.signature;
      unawaited(_desktopFeatureService.updateTray(trayState));
    }

    _ensureDesktopLyricsLoaded(currentSong, mode: settings.playerLyricsSource);
    final lyricsState = DesktopLyricsDisplayState.fromShell(
      settings: settings,
      currentSong: currentSong,
      lyrics: _desktopLyricsForSong(currentSong),
      lyricsLoading:
          currentSong != null && _desktopLyricsLoadingSongId == currentSong.id,
      isPlaying: mediaControlState.isPlaying,
      progressSeconds: mediaControlState.progressSeconds,
      durationSeconds: mediaControlState.durationSeconds,
      i18n: i18n,
    );
    if (_lastDesktopLyricsSignature != lyricsState.signature &&
        _pendingDesktopLyricsSignature != lyricsState.signature) {
      final signature = lyricsState.signature;
      _pendingDesktopLyricsSignature = signature;
      unawaited(
        _desktopFeatureService
            .updateDesktopLyricsState(lyricsState)
            .then(
              (updated) {
                if (!mounted || _pendingDesktopLyricsSignature != signature) {
                  return;
                }
                _pendingDesktopLyricsSignature = null;
                if (updated) {
                  _lastDesktopLyricsSignature = signature;
                  if (_desktopLyricsRetrySignature == signature) {
                    _desktopLyricsRetrySignature = null;
                  }
                  _desktopLyricsRetryTimer?.cancel();
                  _desktopLyricsRetryTimer = null;
                } else {
                  _scheduleDesktopLyricsRetry(signature, lyricsState.visible);
                }
              },
              onError: (_) {
                if (mounted && _pendingDesktopLyricsSignature == signature) {
                  _pendingDesktopLyricsSignature = null;
                  _scheduleDesktopLyricsRetry(signature, lyricsState.visible);
                }
              },
            ),
      );
    }

    if (!Platform.isWindows) {
      _publishMediaSession(mediaControlState, currentSong, i18n);
    }
    _notifyTrackChanged(currentSong, settings, i18n);
  }

  // Windows can stop scheduling Flutter frames while the session is locked.
  void _listenForWindowsMediaSession() {
    _mediaControlController.addListener(_syncSmtc);
    ref.listenManual(
      smPlayerI18nProvider,
      (_, _) => _syncSmtc(),
      fireImmediately: true,
    );
    ref.listenManual(librarySongOverridesProvider, (previous, next) {
      final id = _mediaControlController.state.track.id;
      if (previous?[id] != next[id]) _syncSmtc();
    });
  }

  void _syncSmtc() {
    final i18n = ref.read(smPlayerI18nProvider).valueOrNull;
    if (i18n == null) return;
    final state = _mediaControlController.state;
    final song =
        ref.read(librarySongOverridesProvider)[state.track.id] ??
        state.track.song;
    final mode = _settingsController.snapshot.playerLyricsSource;
    final lyricsSongId = _desktopLyricsLoadingSongId ?? _desktopLyricsSongId;
    if (lyricsSongId != song?.id ||
        (song != null && _desktopLyricsMode != mode)) {
      _ensureDesktopLyricsLoaded(song, mode: mode);
    }
    _publishMediaSession(state, song, i18n);
    if (song != null && song.thumbnailPath.isEmpty) {
      _ensurePlayerArtworkResolved(song, ref);
    }
  }

  void _publishMediaSession(
    MediaControlState mediaControlState,
    LibrarySong? currentSong,
    SmPlayerI18n i18n,
  ) {
    final mediaSessionState = MediaSessionDisplayState.fromShell(
      currentSong: currentSong,
      lyrics: Platform.isWindows ? _desktopLyricsForSong(currentSong) : null,
      i18n: i18n,
      isPlaying: mediaControlState.isPlaying,
      durationSeconds: mediaControlState.durationSeconds,
      progressSeconds: mediaControlState.progressSeconds,
    );
    if (_lastMediaSessionSignature != mediaSessionState.signature) {
      _lastMediaSessionSignature = mediaSessionState.signature;
      unawaited(_desktopFeatureService.updateMediaSession(mediaSessionState));
    }
  }

  void _scheduleDesktopLyricsRetry(String signature, bool visible) {
    if (!visible || _desktopLyricsRetrySignature == signature) {
      return;
    }
    _desktopLyricsRetrySignature = signature;
    _desktopLyricsRetryTimer?.cancel();
    _desktopLyricsRetryTimer = Timer(const Duration(milliseconds: 250), () {
      if (!mounted || _lastDesktopLyricsSignature == signature) {
        return;
      }
      _pendingDesktopLyricsSignature = null;
      setState(() {});
    });
  }

  LyricsSnapshot? _desktopLyricsForSong(LibrarySong? currentSong) {
    return currentSong != null && _desktopLyricsSongId == currentSong.id
        ? _desktopLyrics
        : null;
  }

  void _refreshPlayerLyricsAfterSave(int savedSongId) {
    final currentSong = _resolvePlayerSong(
      _mediaControlController.state,
      ref.read(libraryContentDataProvider).valueOrNull,
    );
    if (currentSong?.id != savedSongId) {
      return;
    }
    _desktopLyricsLoadRevision += 1;
    _desktopLyricsSongId = null;
    _desktopLyricsLoadingSongId = null;
    _desktopLyricsMode = null;
    _desktopLyrics = null;
    _lastDesktopLyricsSignature = null;
    if (Platform.isWindows) _syncSmtc();
    setState(() {
      _playerLyricsRefreshRevision += 1;
    });
  }

  void _ensurePlayerArtworkResolved(LibrarySong? currentSong, WidgetRef ref) {
    if (currentSong == null) {
      return;
    }
    final artworkPath = currentSong.thumbnailPath;
    if (artworkPath.isNotEmpty && File(artworkPath).existsSync()) {
      return;
    }
    if (_playerArtworkResolveAttemptedSongIds.contains(currentSong.id) ||
        _playerArtworkResolvingSongIds.contains(currentSong.id)) {
      return;
    }

    _playerArtworkResolvingSongIds.add(currentSong.id);
    unawaited(
      ref
          .read(libraryRepositoryProvider)
          .getSongArtworkSnapshot(currentSong.id)
          .then((snapshot) async {
            if (mounted && snapshot.artworkUrl.isNotEmpty) {
              await reloadRequestedLibrarySongs(ref, [currentSong.id]);
            }
          })
          .whenComplete(() {
            _playerArtworkResolvingSongIds.remove(currentSong.id);
            _playerArtworkResolveAttemptedSongIds.add(currentSong.id);
          }),
    );
  }

  void _refreshPlayerArtworkAfterError(LibrarySong song, WidgetRef ref) {
    final key = '${song.id}:${song.thumbnailPath}';
    if (_playerArtworkErrorAttemptedKeys.contains(key) ||
        _playerArtworkErrorResolvingKeys.contains(key)) {
      return;
    }

    _playerArtworkErrorResolvingKeys.add(key);
    unawaited(
      ref
          .read(libraryRepositoryProvider)
          .getSongArtworkSnapshot(song.id)
          .then((snapshot) async {
            if (mounted && snapshot.artworkUrl.isNotEmpty) {
              await reloadRequestedLibrarySongs(ref, [song.id]);
            }
          })
          .whenComplete(() {
            _playerArtworkErrorResolvingKeys.remove(key);
            _playerArtworkErrorAttemptedKeys.add(key);
          }),
    );
  }

  void _ensureDesktopLyricsLoaded(
    LibrarySong? currentSong, {
    required LyricsRequestMode mode,
  }) {
    if (currentSong == null) {
      _desktopLyricsLoadRevision += 1;
      _desktopLyricsSongId = null;
      _desktopLyricsLoadingSongId = null;
      _desktopLyricsMode = null;
      _desktopLyrics = null;
      return;
    }

    final repository = ref.read(libraryRepositoryProvider);
    // Lyrics can be replaced or invalidated while the same song stays selected.
    final cachedLyrics = repository.getCachedSongLyrics(
      currentSong.id,
      mode: mode,
    );
    final unchanged =
        identical(_desktopLyrics, cachedLyrics) ||
        (_desktopLyrics?.cacheable == false && cachedLyrics == null);
    if (_desktopLyricsMode == mode &&
        ((_desktopLyricsSongId == currentSong.id && unchanged) ||
            _desktopLyricsLoadingSongId == currentSong.id)) {
      return;
    }

    final songId = currentSong.id;
    final loadRevision = ++_desktopLyricsLoadRevision;
    _desktopLyricsSongId = null;
    _desktopLyrics = null;
    _desktopLyricsLoadingSongId = songId;
    _desktopLyricsMode = mode;
    unawaited(
      repository
          .getSongLyrics(songId, mode: mode)
          .then(
            (lyrics) {
              if (!mounted || _desktopLyricsLoadRevision != loadRevision) {
                return;
              }
              _desktopLyricsSongId = songId;
              _desktopLyricsLoadingSongId = null;
              _desktopLyrics = lyrics;
              _lastDesktopLyricsSignature = null;
              if (Platform.isWindows) _syncSmtc();
              setState(() {});
            },
            onError: (Object error, StackTrace stack) {
              SystemLog.error('Desktop lyrics load failed', error, stack);
              if (!mounted || _desktopLyricsLoadRevision != loadRevision) {
                return;
              }
              setState(() {
                _desktopLyricsSongId = songId;
                _desktopLyricsLoadingSongId = null;
                _desktopLyrics = null;
                _lastDesktopLyricsSignature = null;
              });
              if (Platform.isWindows) _syncSmtc();
              showAppNotification(
                context: context,
                message: context.smPlayerI18n.t(
                  'settings.lyricsBatchDetailLoadFailed',
                ),
              );
            },
          ),
    );
  }

  void _notifyTrackChanged(
    LibrarySong? currentSong,
    SettingsSnapshot settings,
    SmPlayerI18n i18n,
  ) {
    if (currentSong == null) {
      return;
    }

    if (_lastNotifiedSongId == null) {
      _lastNotifiedSongId = currentSong.id;
      return;
    }

    if (_lastNotifiedSongId == currentSong.id) {
      return;
    }

    _lastNotifiedSongId = currentSong.id;
    if (!settings.showNotifications ||
        settings.notificationSend != NotificationSendMode.musicChanged) {
      return;
    }

    unawaited(
      _showTrackChangedNotification(currentSong: currentSong, i18n: i18n),
    );
  }

  Future<void> _showTrackChangedNotification({
    required LibrarySong currentSong,
    required SmPlayerI18n i18n,
  }) async {
    try {
      await _desktopFeatureService.showTrackNotification(
        TrackNotificationPayload(
          songId: currentSong.id,
          title: currentSong.title,
          artist: desktopNotificationArtist(currentSong, i18n),
          album: desktopNotificationAlbum(currentSong, i18n),
          artworkPath: currentSong.thumbnailPath,
        ),
      );
    } on Exception catch (error, stack) {
      SystemLog.error('System notification failed', error, stack);
      if (!mounted) return;
      showAppNotification(
        context: context,
        message: i18n.t(
          error is PlatformException && error.code == 'notifications_denied'
              ? 'notification.systemPermissionDenied'
              : 'notification.systemDeliveryFailed',
        ),
      );
    }
  }

  void _handleDesktopFeatureAction(DesktopFeatureAction action) {
    if (!mounted) {
      return;
    }

    switch (action.command) {
      case DesktopFeatureCommand.toggleWindowVisibility:
        unawaited(_toggleDesktopWindowVisibility());
      case DesktopFeatureCommand.showWindow:
        unawaited(_desktopFeatureService.showWindow());
      case DesktopFeatureCommand.windowVisibilityChanged:
        _setDesktopWindowVisible(action.isWindowVisible ?? true);
      case DesktopFeatureCommand.windowFullScreenChanged:
        _setDesktopWindowFullScreen(action.isWindowFullScreen ?? false);
      case DesktopFeatureCommand.windowMaximizedChanged:
        _setDesktopWindowMaximized(action.isWindowMaximized ?? false);
      case DesktopFeatureCommand.play:
        _playFromCurrentQueue();
      case DesktopFeatureCommand.pause:
        _pauseCurrentPlayback();
      case DesktopFeatureCommand.playPause:
        _togglePlayPauseFromCurrentQueue();
      case DesktopFeatureCommand.previous:
        _playPreviousFromCurrentQueue();
      case DesktopFeatureCommand.next:
        _playNextFromCurrentQueue();
      case DesktopFeatureCommand.stop:
        _mediaControlController.onStop();
      case DesktopFeatureCommand.quickPlay:
        _quickPlayLibrary(ref);
      case DesktopFeatureCommand.toggleDesktopLyrics:
        _toggleDesktopLyricsFromPlatform();
      case DesktopFeatureCommand.disableDesktopLyrics:
        _disableDesktopLyrics();
      case DesktopFeatureCommand.toggleDesktopLyricsLock:
        _toggleDesktopLyricsLock();
      case DesktopFeatureCommand.desktopLyricsOffsetBackward:
        _updateCurrentDesktopLyricsOffset(-100);
      case DesktopFeatureCommand.desktopLyricsOffsetForward:
        _updateCurrentDesktopLyricsOffset(100);
      case DesktopFeatureCommand.resetDesktopLyricsOffset:
        _resetCurrentDesktopLyricsOffset();
      case DesktopFeatureCommand.openSettings:
      case DesktopFeatureCommand.openNowPlaying:
        if (_isMiniMode) _exitMiniMode();
        if (_isImmersiveModeOverlayVisible) _exitImmersiveMode();
        _navigateTo(
          action.command == DesktopFeatureCommand.openSettings
              ? '/settings'
              : '/now-playing',
        );
        unawaited(_desktopFeatureService.showWindow());
      case DesktopFeatureCommand.quit:
        _requestDesktopQuit();
      case DesktopFeatureCommand.playRecentSong:
        _playRecentSongFromPlatform(action.songId!);
      case DesktopFeatureCommand.openExternalAudioFiles:
        unawaited(_openExternalAudioFiles(action.filePaths));
      case DesktopFeatureCommand.desktopLyricsBoundsChanged:
        unawaited(
          _settingsController.updateSettings(
            AppSettingsUpdate(desktopLyricsBounds: action.desktopLyricsBounds),
          ),
        );
      case DesktopFeatureCommand.mediaSessionSeekTo:
        _mediaControlController.onSeek(action.seekSeconds!);
      case DesktopFeatureCommand.voiceCommand:
        _executeExternalVoiceCommand(action.voiceCommandText!);
    }
  }

  void _requestDesktopQuit() {
    _pendingQuit ??= _quitDesktopAppAfterPendingWork();
  }

  Future<void> _quitDesktopAppAfterPendingWork() async {
    try {
      await libraryScanTaskCoordinator.cancelAndWaitForActiveTasks();
      await Future.wait([
        _settingsController.waitForPendingPlaybackSettings(),
        _settingsController.waitForPendingDisplayModeState(),
        _settingsController.waitForPendingViewState(),
      ]);
      SystemLog.info('Application quitting');
      await SystemLog.flush();
      await _desktopFeatureService.quit();
    } finally {
      _pendingQuit = null;
    }
  }

  Future<void> _toggleDesktopWindowVisibility() async {
    await _desktopFeatureService.toggleWindowVisibility();
    final visible = await _desktopFeatureService.getWindowVisible();
    if (!mounted) {
      return;
    }
    _setDesktopWindowVisible(visible);
  }

  void _setDesktopWindowVisible(bool visible) {
    if (_isWindowVisible == visible) {
      return;
    }
    setState(() {
      _isWindowVisible = visible;
      _lastDesktopTraySignature = null;
    });
  }

  void _setDesktopWindowFullScreen(bool fullScreen) {
    if (_isWindowFullScreen == fullScreen) {
      return;
    }
    setState(() {
      _isWindowFullScreen = fullScreen;
    });
    unawaited(
      _settingsController.saveDisplayModeState(
        lastDisplayMode:
            fullScreen
                ? SmPlayerDisplayMode.fullScreen
                : SmPlayerDisplayMode.normal,
      ),
    );
  }

  void _setDesktopWindowMaximized(bool maximized) {
    if (_isWindowMaximized == maximized) {
      return;
    }
    setState(() {
      _isWindowMaximized = maximized;
    });
  }

  void _handleInitialExternalInputs() {
    for (final command in widget.initialExternalCommands) {
      _handleExternalAppCommand(command);
    }
    if (widget.initialExternalFilePaths.isNotEmpty) {
      unawaited(_openExternalAudioFiles(widget.initialExternalFilePaths));
    }
  }

  void _handleExternalAppCommand(ExternalAppCommand command) {
    switch (command.kind) {
      case ExternalAppCommandKind.playPause:
        _togglePlayPauseFromCurrentQueue();
      case ExternalAppCommandKind.next:
        _playNextFromCurrentQueue();
      case ExternalAppCommandKind.previous:
        _playPreviousFromCurrentQueue();
      case ExternalAppCommandKind.stop:
        _mediaControlController.onStop();
      case ExternalAppCommandKind.quickPlay:
        _quickPlayLibrary(ref);
      case ExternalAppCommandKind.showWindow:
        unawaited(_desktopFeatureService.showWindow());
      case ExternalAppCommandKind.toggleDesktopLyrics:
        _toggleDesktopLyricsFromPlatform();
      case ExternalAppCommandKind.voiceCommand:
        _executeExternalVoiceCommand(command.text);
    }
  }

  void _executeExternalVoiceCommand(String command) {
    final snapshot = ref.read(libraryContentDataProvider).valueOrNull;
    final i18n =
        ref.read(smPlayerI18nProvider).valueOrNull ??
        const SmPlayerI18n(locale: smPlayerFallbackLocale, messages: {});
    _executeVoiceAssistantCommand(command, snapshot, i18n);
  }

  Future<void> _openExternalAudioFiles(List<String> filePaths) async {
    SystemLog.info('Opening external audio files: $filePaths');
    final repository = ref.read(libraryRepositoryProvider);
    final openedSongIds = await repository.importExternalAudioFiles(filePaths);
    SystemLog.info(
      'External audio import completed: '
      'requested=${filePaths.length}; imported=${openedSongIds.length}',
    );
    if (!mounted || openedSongIds.isEmpty) {
      return;
    }

    final snapshot = await ref.read(libraryContentDataProvider.future);
    if (!mounted) {
      return;
    }
    final openedSongIdSet = openedSongIds.toSet();
    final queueWithoutOpened =
        snapshot.nowPlaying.songIds
            .where((songId) => !openedSongIdSet.contains(songId))
            .toList();
    final currentQueueIndex = _mediaControlController.state.selectedQueueIndex;
    final insertIndex =
        min(max(currentQueueIndex ?? -1, -1), queueWithoutOpened.length - 1) +
        1;
    final nextQueue = [
      ...queueWithoutOpened.take(insertIndex),
      ...openedSongIds,
      ...queueWithoutOpened.skip(insertIndex),
    ];
    _settingsController.savePlaybackSettingsImmediate(
      PlaybackSettingsUpdate(lastMusicIndex: insertIndex, musicProgress: 0),
    );
    replaceNowPlayingQueueAndPlayIndex(
      ref: ref,
      snapshot: snapshot,
      i18n: context.smPlayerI18n,
      songIds: nextQueue,
      queueIndex: insertIndex,
      mediaController: _mediaControlController,
      showQueueUpdatedNotification: false,
    );
    _navigateTo('/now-playing');
    await _desktopFeatureService.showWindow();
  }

  void _toggleDesktopLyricsFromPlatform() {
    final nextEnabled = !_settingsController.snapshot.desktopLyricsEnabled;
    unawaited(
      _settingsController
          .updateSettings(AppSettingsUpdate(desktopLyricsEnabled: nextEnabled))
          .then((_) {
            if (mounted) {
              setState(() {});
            }
          }),
    );
  }

  void _playRecentSongFromPlatform(int songId) {
    final snapshot = ref.read(libraryContentDataProvider).valueOrNull;
    if (snapshot == null) return;
    insertOrPlayNowPlayingSong(
      ref: ref,
      snapshot: snapshot,
      i18n: context.smPlayerI18n,
      songId: songId,
    );
  }

  void _toggleDesktopLyricsLock() {
    final nextLocked = !_settingsController.snapshot.desktopLyricsLocked;
    unawaited(
      _settingsController
          .updateSettings(AppSettingsUpdate(desktopLyricsLocked: nextLocked))
          .then((_) {
            if (mounted) {
              setState(() {});
            }
          }),
    );
  }

  void _disableDesktopLyrics() {
    unawaited(
      _settingsController
          .updateSettings(const AppSettingsUpdate(desktopLyricsEnabled: false))
          .then((_) {
            if (mounted) {
              setState(() {});
            }
          }),
    );
  }

  void _updateCurrentDesktopLyricsOffset(int deltaMs) {
    final song = _currentDesktopLyricsSong();
    if (song == null) {
      return;
    }
    unawaited(_updateDesktopLyricsOffset(song, song.lyricsOffsetMs + deltaMs));
  }

  void _resetCurrentDesktopLyricsOffset() {
    final song = _currentDesktopLyricsSong();
    if (song == null) {
      return;
    }
    unawaited(_updateDesktopLyricsOffset(song, 0));
  }

  LibrarySong? _currentDesktopLyricsSong() {
    final snapshot = ref.read(libraryContentDataProvider).valueOrNull;
    return _resolvePlayerSong(_mediaControlController.state, snapshot);
  }

  Future<void> _updateDesktopLyricsOffset(
    LibrarySong song,
    int offsetMs,
  ) async {
    try {
      await ref
          .read(libraryRepositoryProvider)
          .updateLyricsOffset(song.id, clampedDesktopLyricsOffset(offsetMs));
      if (mounted) await reloadRequestedLibrarySongs(ref, [song.id]);
      _lastDesktopLyricsSignature = null;
      if (mounted) setState(() {});
    } catch (error) {
      if (!mounted) return;
      showAppNotification(
        context: context,
        message: context.smPlayerI18n.t(
          error is MusicShareException ? error.messageKey : 'song.updateFailed',
        ),
      );
    }
  }

  void _saveNavigationCollapsed(bool collapsed) {
    _globalNavigationCollapsed = collapsed;
  }

  void _openSearchWithoutRecording(
    String value, [
    SearchHistoryType type = SearchHistoryType.sidebar,
  ]) {
    final nextSearchText = value.trim();
    setState(() {
      _searchText = nextSearchText;
      if (nextSearchText.isNotEmpty) {
        _currentPath = '/search';
      }
    });
    if (nextSearchText.isNotEmpty) {
      _closeNavigationOverlay(preserveSearchText: true);
      widget.onSearchCommit?.call(nextSearchText, type);
    }
  }

  void _commitSearchWithRepository(
    String value,
    SearchHistoryType type, {
    LibraryRepository? repository,
  }) {
    final nextSearchText = value.trim();
    setState(() {
      _searchText = nextSearchText;
      if (nextSearchText.isNotEmpty) {
        _currentPath = '/search';
      }
    });
    if (nextSearchText.isNotEmpty) {
      final LibraryRepository searchRepository =
          repository ??
          widget.settingsRepository ??
          ref.read(libraryRepositoryProvider);
      final recentSearches = ref.read(recentSearchesProvider.notifier);
      unawaited(
        searchRepository.addRecentSearch(nextSearchText, type).then((entry) {
          if (entry != null) {
            return recentSearches.record(entry);
          }
        }),
      );
      _closeNavigationOverlay(preserveSearchText: true);
      widget.onSearchCommit?.call(nextSearchText, type);
    }
  }

  void _clearSearch() {
    setState(() {
      _searchText = '';
    });
  }

  Future<void> _showVoiceAssistantDialog(
    LibraryContentData? snapshot,
    SmPlayerI18n i18n,
  ) async {
    if (_voiceAssistantOpen) return;
    final shellContainer = ProviderScope.containerOf(
      _shellFrameKey.currentContext!,
      listen: false,
    );
    _voiceAssistantOpen = true;
    try {
      await showGeneralDialog<void>(
        context: context,
        barrierColor: Colors.transparent,
        transitionDuration: Duration.zero,
        pageBuilder: (context, animation, secondaryAnimation) {
          // Dialog routes do not inherit the shell's scoped window controls.
          return UncontrolledProviderScope(
            container: shellContainer,
            child: VoiceAssistantDialog(
              i18n: i18n,
              miniMode: _isMiniMode,
              getHint: () => _getVoiceAssistantHint(snapshot, i18n),
              onExecute: (command) {
                return _executeVoiceAssistantCommand(command, snapshot, i18n);
              },
            ),
          );
        },
      );
    } finally {
      _voiceAssistantOpen = false;
    }
  }
}
