// ignore_for_file: invalid_use_of_protected_member

part of 'shell_page.dart';

extension _SmPlayerShellNavigationMethods on _SmPlayerShellPageState {
  void _removeShellRecentSearch(int entryId) {
    final recentSearches = ref.read(recentSearchesProvider.notifier);
    unawaited(
      ref
          .read(libraryRepositoryProvider)
          .removeRecentSearches([entryId])
          .then((_) => recentSearches.remove([entryId])),
    );
  }

  void _clearShellRecentSearches() {
    final recentSearches = ref.read(recentSearchesProvider.notifier);
    unawaited(
      ref
          .read(libraryRepositoryProvider)
          .clearRecentSearches()
          .then((_) => recentSearches.clear()),
    );
  }

  void _navigateTo(String target) {
    final currentNavigationRootTarget = _currentNavigationRootTarget(target);
    final restoredTarget =
        currentNavigationRootTarget ??
        (target == '/playlists' ||
                target == '/albums' ||
                target == '/now-playing'
            ? target
            : _routeMemory[target] ?? target);
    setState(() {
      _currentPath = restoredTarget;
    });
    if (currentNavigationRootTarget == null) {
      _recordNavigationLocation(restoredTarget);
    } else {
      _replaceCurrentNavigationLocation(restoredTarget);
    }
    _rememberRoute(restoredTarget);
    _persistCurrentPage(restoredTarget);
    _closeNavigationOverlay();
    widget.onNavigate?.call(restoredTarget);
  }

  String? _currentNavigationRootTarget(String target) {
    final currentPath = widget.currentPath ?? _pathFromLocation(_currentPath);
    if (target == '/artists' && currentPath == '/artists') {
      return '/artists';
    }

    final currentLocation =
        widget.currentLocation ?? widget.currentPath ?? _currentPath;
    final currentUri = Uri.parse(currentLocation);
    if (!_isCompactWorkspaceForCurrentWindow()) {
      return null;
    }
    if (target == '/albums' &&
        currentUri.path == '/albums' &&
        currentUri.queryParameters.containsKey('album')) {
      return '/albums';
    }
    return null;
  }

  bool _isCompactWorkspaceForCurrentWindow() {
    final windowWidth = MediaQuery.sizeOf(context).width;
    final navigationMode = SmPlayerShellMetrics.navigationModeForWidth(
      windowWidth,
    );
    final workspaceWidth =
        navigationMode == SmPlayerNavigationMode.minimal
            ? windowWidth
            : windowWidth - SmPlayerShellMetrics.collapsedSidebarWidth;
    return workspaceWidth <= 720;
  }

  void _enterImmersiveMode() {
    if (_isImmersiveModeOverlayVisible) return;
    _immersiveTransitionProgress.value = 0;
    setState(() {
      _isImmersiveModeOverlayVisible = true;
    });
    _closeNavigationOverlay();
  }

  void _exitImmersiveMode() {
    _closeNavigationOverlay();
    setState(() {
      _isImmersiveModeOverlayVisible = false;
    });
  }

  void _rememberRoute(String path) {
    final uri = Uri.parse(path);
    final normalizedPath = uri.path;
    final section = _routeSection(normalizedPath);
    if (section == null) {
      return;
    }
    if (section == '/albums' && uri.queryParameters.containsKey('album')) {
      return;
    }
    _routeMemory[section] = path;
  }

  void _recordNavigationLocation(String location) {
    if (_navigationHistory.isNotEmpty && _navigationHistory.last == location) {
      return;
    }

    if (_navigationHistory.length > 1 &&
        _navigationHistory[_navigationHistory.length - 2] == location) {
      _navigationHistory.removeLast();
      return;
    }

    final uri = Uri.parse(location);
    if (uri.path == '/artists' &&
        uri.queryParameters.containsKey('artist') &&
        _navigationHistory.isNotEmpty &&
        _pathFromLocation(_navigationHistory.last) == '/artists') {
      _replaceCurrentNavigationLocation(location);
      return;
    }
    _navigationHistory.add(location);
  }

  void _replaceCurrentNavigationLocation(String location) {
    if (_navigationHistory.isEmpty) {
      _navigationHistory.add(location);
      return;
    }

    _navigationHistory[_navigationHistory.length - 1] = location;
    if (_navigationHistory.length > 1 &&
        _navigationHistory[_navigationHistory.length - 2] == location) {
      _navigationHistory.removeLast();
    }
  }

  String _pathFromLocation(String location) {
    return Uri.parse(location).path;
  }

  String? _routeSection(String path) {
    if (path.startsWith('/artists')) {
      return '/artists';
    }
    if (path.startsWith('/local')) {
      return '/local';
    }
    if (path.startsWith('/playlists')) {
      return '/playlists';
    }
    if (path.startsWith('/albums')) {
      return '/albums';
    }
    return restorableRoutes.contains(path) ? path : null;
  }

  void _toggleDesktopWindowFullScreen() {
    final nextFullScreen = !_isWindowFullScreen;
    _setDesktopWindowFullScreen(nextFullScreen);
    unawaited(_desktopFeatureService.setWindowFullScreen(nextFullScreen));
  }

  Future<void> _exitDesktopWindowFullScreen() {
    _setDesktopWindowFullScreen(false);
    return _desktopFeatureService.setWindowFullScreen(false);
  }

  void _enterMiniMode() {
    closeOpenMenuFlyouts();
    setState(() {
      _isMiniMode = true;
      _isImmersiveModeOverlayVisible = false;
    });
    unawaited(
      _settingsController.saveDisplayModeState(
        lastDisplayMode: SmPlayerDisplayMode.mini,
      ),
    );
    unawaited(_desktopFeatureService.enterMiniMode());
  }

  void _exitMiniMode() {
    closeOpenMenuFlyouts();
    setState(() {
      _isMiniMode = false;
      _miniModePanel = null;
      _miniModePanelLayout = null;
      _miniModeSizeDuringResize = null;
    });
    unawaited(
      _settingsController.saveDisplayModeState(
        lastDisplayMode: SmPlayerDisplayMode.normal,
      ),
    );
    if (!_resizingMiniModePanel) {
      unawaited(_desktopFeatureService.exitMiniMode());
    }
  }

  void _startWindowDrag() {
    unawaited(_desktopFeatureService.startWindowDrag());
  }

  void _stopWindowDrag() {
    unawaited(_desktopFeatureService.stopWindowDrag());
  }

  void _minimizeDesktopWindow() {
    unawaited(_desktopFeatureService.minimizeWindow());
  }

  void _toggleDesktopWindowMaximized() {
    unawaited(_desktopFeatureService.toggleWindowMaximized());
  }

  void _closeDesktopWindow() {
    unawaited(_closeDesktopWindowAfterPersistingDisplayMode());
  }

  Future<void> _closeDesktopWindowAfterPersistingDisplayMode() async {
    await Future.wait([
      _settingsController.waitForPendingPlaybackSettings(),
      _settingsController.waitForPendingDisplayModeState(),
      _settingsController.waitForPendingViewState(),
    ]);
    await _desktopFeatureService.closeWindow();
  }

  Widget _withAndroidBack(ShellLayoutState layout, Widget shell) {
    if (!Platform.isAndroid) return shell;
    final navigationOpen =
        layout.isNavigationOverlaySurface || _isNavigationSearchHistoryOpen;
    return PopScope(
      canPop:
          !navigationOpen &&
          !_isImmersiveModeOverlayVisible &&
          !layout.canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (navigationOpen) {
          _dismissNavigationSurface();
        } else if (_isImmersiveModeOverlayVisible) {
          if (!closeTopPopupDialog()) _exitImmersiveMode();
        } else if (layout.canGoBack) {
          _goBack();
        }
      },
      child: shell,
    );
  }

  void _goBack() {
    if (closeTopPopupDialog()) {
      return;
    }
    final current = Uri.parse(widget.currentLocation ?? _currentPath);
    if (current.path == '/artists' &&
        current.queryParameters.containsKey('artist') &&
        _isCompactWorkspaceForCurrentWindow()) {
      _navigateTo('/artists');
      return;
    }
    _closeNavigationOverlay();
    if (_navigationHistory.length > 1) {
      final targetLocation = _navigationHistory[_navigationHistory.length - 2];
      setState(() {
        _currentPath = _pathFromLocation(targetLocation);
      });
      widget.onNavigate?.call(targetLocation);
      return;
    }

    widget.onGoBack?.call();
  }

  void _syncNavigationMode(double width) {
    final nextNavigationMode = SmPlayerShellMetrics.navigationModeForWidth(
      width,
    );
    final currentNavigationMode = _navigationMode;
    if (currentNavigationMode == null) {
      _navigationMode = nextNavigationMode;
      if (nextNavigationMode != SmPlayerNavigationMode.wide) {
        _isMinimalNavigationOpen = false;
        _isNavigationPaneOpen = false;
        _saveNavigationCollapsed(true);
      }
      return;
    }

    if (currentNavigationMode == nextNavigationMode) {
      if (nextNavigationMode != SmPlayerNavigationMode.minimal &&
          _isMinimalNavigationOpen) {
        _isMinimalNavigationOpen = false;
      }
      return;
    }

    _navigationMode = nextNavigationMode;
    _isMinimalNavigationOpen = false;
    _isNavigationPaneOpen = nextNavigationMode == SmPlayerNavigationMode.wide;
    _saveNavigationCollapsed(nextNavigationMode != SmPlayerNavigationMode.wide);
  }

  List<Widget> _navigationLayers(ShellNavigationHost navigation) {
    final layout = navigation.layout;
    final workspace = ShellWorkspaceHost(
      layout: layout,
      pageStorageBucket: _pageStorageBucket,
      navigationMenuLabel: shellNavigationMenuLabel(
        context: context,
        navigationVisible: layout.isNavigationPaneVisible,
      ),
      onNavigationMenuPressed: _toggleNavigationPane,
      onGoBack: _goBack,
      immersiveOverlayVisible: _isImmersiveModeOverlayVisible,
      child: widget.child ?? const SizedBox.shrink(),
    );
    final dismissLayer = ShellNavigationDismissLayer(
      visible:
          layout.isNavigationOverlaySurface || _isNavigationSearchHistoryOpen,
      leftInset: layout.sidebarSurfaceWidth,
      onDismiss: _dismissNavigationSurface,
    );
    if (Platform.isAndroid || Platform.isIOS) {
      return [
        MobileShellNavigation(
          workspace: workspace,
          navigation: navigation,
          dismissLayer: dismissLayer,
          searchHistoryOpen: _isNavigationSearchHistoryOpen,
          immersive: _isImmersiveModeOverlayVisible,
        ),
      ];
    }
    return [workspace, dismissLayer, if (!layout.hasDuoRail) navigation];
  }

  void _toggleNavigationPane() {
    final navigationMode =
        _navigationMode ??
        SmPlayerShellMetrics.navigationModeForWidth(
          MediaQuery.sizeOf(context).width,
        );

    if (navigationMode == SmPlayerNavigationMode.minimal) {
      setState(() {
        _isMinimalNavigationOpen = !_isMinimalNavigationOpen;
        if (!_isMinimalNavigationOpen) {
          _searchText = '';
        }
      });
      return;
    }

    final nextIsPaneOpen = !_isNavigationPaneOpen;
    setState(() {
      _isNavigationPaneOpen = nextIsPaneOpen;
      if (!nextIsPaneOpen) {
        _searchText = '';
      }
    });
    _saveNavigationCollapsed(!nextIsPaneOpen);
  }

  void _closeNavigationOverlay({bool preserveSearchText = false}) {
    final navigationMode = _navigationMode;
    if (navigationMode == SmPlayerNavigationMode.minimal &&
        _isMinimalNavigationOpen) {
      setState(() {
        _isMinimalNavigationOpen = false;
        if (!preserveSearchText) {
          _searchText = '';
        }
      });
      return;
    }

    if (navigationMode == SmPlayerNavigationMode.overlay &&
        _isNavigationPaneOpen) {
      setState(() {
        _isNavigationPaneOpen = false;
        if (!preserveSearchText) {
          _searchText = '';
        }
      });
      _saveNavigationCollapsed(true);
    }
  }

  void _dismissNavigationSurface() {
    if (_isNavigationSearchHistoryOpen) {
      _dismissNavigationSearchHistory();
      return;
    }
    _closeNavigationOverlay();
  }

  void _dismissNavigationSearchHistory() {
    if (!_isNavigationSearchHistoryOpen) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _isNavigationSearchHistoryOpen = false;
      _navigationSearchDismissEpoch += 1;
    });
  }

  Future<void> _restoreNavigationPaneState() async {
    if (!mounted) {
      return;
    }

    setState(() {
      _isNavigationPaneOpen = !_globalNavigationCollapsed;
    });
  }

  void _persistCurrentPage(String location) {
    final uri = Uri.parse(location);
    final path = uri.path;
    final restorablePath = _routeSection(path) ?? path;
    if (!restorableRoutes.contains(restorablePath) ||
        _lastPersistedPage == restorablePath) {
      return;
    }
    _lastPersistedPage = restorablePath;
    unawaited(_saveLastPage(restorablePath));
  }

  Future<void> _saveLastPage(String path) async {
    await _settingsController.saveViewState(lastPage: path);
  }

  Future<void> _restorePlaybackRuntimeSettings() async {
    await _settingsController.refresh();
    if (!mounted) {
      return;
    }

    _mediaControlController.applyPlaybackRuntimeSettings(
      _settingsController.getPlaybackSettingsImmediate(),
    );
    _playbackRuntimeSettingsRestored = true;
    _scheduleRestorePlaybackTrack(
      ref.read(libraryContentDataProvider).valueOrNull,
    );
    unawaited(_checkReleaseNotesVersion());
  }

  void _scheduleRestorePlaybackTrack(LibraryContentData? snapshot) {
    if (_playbackTrackRestored ||
        _playbackTrackRestoreScheduled ||
        !_playbackRuntimeSettingsRestored ||
        snapshot == null) {
      return;
    }
    _playbackTrackRestoreScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _playbackTrackRestoreScheduled = false;
      if (!mounted || _playbackTrackRestored) {
        return;
      }
      final latestSnapshot = ref.read(libraryContentDataProvider).valueOrNull;
      if (latestSnapshot == null) {
        return;
      }
      unawaited(_restorePlaybackTrackFromSnapshot(latestSnapshot));
    });
  }

  Future<void> _restorePlaybackTrackFromSnapshot(
    LibraryContentData snapshot,
  ) async {
    if (_playbackTrackRestored) {
      return;
    }
    if (_mediaControlController.state.track.id != null) {
      _playbackTrackRestored = true;
      return;
    }
    final songIds = _playbackSongIds(snapshot);
    if (songIds.isEmpty) {
      return;
    }

    final settings = _settingsController.snapshot;
    final savedSongIndex = songIds.indexOf(settings.lastMusicId);
    final restoredIndex =
        savedSongIndex >= 0
            ? savedSongIndex
            : settings.lastMusicIndex.clamp(0, songIds.length - 1);
    _playbackTrackRestored = true;
    final progressSeconds =
        settings.saveMusicProgress ? settings.musicProgress : 0.0;
    _restoringPlaybackTrack = true;
    try {
      await playQueueIndex(
        ref: ref,
        snapshot: snapshot,
        i18n: context.smPlayerI18n,
        songIds: songIds,
        queueIndex: restoredIndex,
        mediaController: _mediaControlController,
        progressSeconds: progressSeconds,
        restoringSession: true,
        autoplay:
            settings.autoPlay && !_settingsController.suppressAutoPlayOnRestore,
      );
    } finally {
      _restoringPlaybackTrack = false;
    }
  }

  Future<void> _restoreDesktopWindowFullScreenState() async {
    final fullScreen = await _desktopFeatureService.getWindowFullScreen();
    if (!mounted) {
      return;
    }
    _setDesktopWindowFullScreen(fullScreen);
  }

  Future<void> _restoreDesktopWindowMaximizedState() async {
    final maximized = await _desktopFeatureService.getWindowMaximized();
    if (!mounted) {
      return;
    }
    _setDesktopWindowMaximized(maximized);
  }

  Future<void> _openReleaseNotes() async {
    final version = await _currentAppVersion();
    if (mounted) setState(() => _releaseNotesDialogVersion = version);
  }

  Future<void> _checkReleaseNotesVersion() async {
    if (_releaseNotesChecked) {
      return;
    }
    _releaseNotesChecked = true;
    final lastVersion = _settingsController.snapshot.lastReleaseNotesVersion;
    if (lastVersion.isEmpty) {
      unawaited(_checkStartupArtistSplits());
      return;
    }

    final currentVersion = await _currentAppVersion();
    if (!mounted) {
      return;
    }
    if (compareAppVersions(currentVersion, lastVersion) > 0) {
      setState(() {
        _releaseNotesDialogVersion = currentVersion;
      });
      return;
    }
    unawaited(_checkStartupArtistSplits());
  }

  Future<String> _currentAppVersion() async {
    final providedVersion = widget.appVersion;
    if (providedVersion != null) {
      return providedVersion;
    }

    try {
      final packageInfo = await PackageInfo.fromPlatform();
      return packageInfo.version;
    } catch (_) {
      return '';
    }
  }

  Future<void> _closeReleaseNotes(String version) async {
    await _settingsController.updateSettings(
      AppSettingsUpdate(lastReleaseNotesVersion: version),
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _releaseNotesDialogVersion = null;
    });
    unawaited(_checkStartupArtistSplits());
  }

  Future<void> _checkStartupArtistSplits() async {
    if (_startupArtistSplitChecked ||
        _releaseNotesDialogVersion != null ||
        !_settingsController.snapshot.smartMultiArtistRecognition) {
      return;
    }
    _startupArtistSplitChecked = true;
    final repository = ref.read(libraryRepositoryProvider);
    final shouldCheck = await repository.shouldCheckStartupArtistSplits();
    if (!shouldCheck) {
      return;
    }
    final result = await repository.analyzeArtistSplits();
    if (!mounted || !result.hasSuggestions) {
      return;
    }
    setState(() {
      _startupArtistSplitResult = result;
    });
  }

  Future<void> _applyStartupArtistSplits(
    List<ArtistSplitResultItem> splits,
  ) async {
    setState(() {
      _startupArtistSplitApplying = true;
    });
    try {
      final sources = await ref
          .read(libraryRepositoryProvider)
          .applyArtistSplits(splits);
      if (!mounted) return;
      await refreshArtistSplitData(ref, sources, splits);
      if (!mounted) {
        return;
      }
      setState(() {
        _startupArtistSplitResult = null;
      });
    } finally {
      if (mounted) {
        setState(() {
          _startupArtistSplitApplying = false;
        });
      }
    }
  }

  void _dismissStartupArtistSplitReview() {
    setState(() {
      _startupArtistSplitResult = null;
    });
  }
}
