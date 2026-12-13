import 'package:window_manager/window_manager.dart';
import '../remote/music_share_background_platform.dart';
import 'package:smplayer_flutter/src/playback/source_quick_play.dart';
import '../remote/music_share_file_actions.dart';
import '../recent/recent_page_model.dart' as recent;
import '../remote/music_share_access.dart';
import '../remote/music_share_controller.dart';
import '../remote/music_share_models.dart';
import '../remote/music_share_relay_clients.dart';
import '../remote/music_source_providers.dart';
import '../remote/music_source_selector.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:smplayer_flutter/src/platform/system_log.dart';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sqlite3/sqlite3.dart' show SqlError, SqliteException;
import 'package:smplayer_flutter/src/app/app_appearance_model.dart';
import 'package:smplayer_flutter/src/app/app_route_model.dart';
import 'package:smplayer_flutter/src/app/input_dialog.dart';
import 'package:smplayer_flutter/src/app/main_navigation_view.dart';
import 'package:smplayer_flutter/src/app/shell_desktop_lyrics_host.dart';
import 'package:smplayer_flutter/src/app/shell_actions.dart';
import 'package:smplayer_flutter/src/app/shell_colors.dart';
import 'package:smplayer_flutter/src/app/duo_shell_layout.dart';
import 'package:smplayer_flutter/src/app/shell_frame.dart';
import 'package:smplayer_flutter/src/app/shell_layout_state.dart';
import 'package:smplayer_flutter/src/app/shell_models.dart';
import 'package:smplayer_flutter/src/app/shell_navigation_host.dart';
import 'package:smplayer_flutter/src/app/shell_immersive_mode_overlay_host.dart';
import 'package:smplayer_flutter/src/app/shell_overlay_host.dart';
import 'package:smplayer_flutter/src/app/shell_player_host.dart';
import 'package:smplayer_flutter/src/app/shell_titlebar_host.dart';
import 'package:smplayer_flutter/src/app/shell_workspace_host.dart';
import 'package:smplayer_flutter/src/app/shell_voice_helpers.dart';
import 'package:smplayer_flutter/src/app/undoable_notification.dart';
import 'package:smplayer_flutter/src/app/voice_assistant_dialog.dart';
import 'package:smplayer_flutter/src/app/voice_assistant_model.dart';
import 'package:smplayer_flutter/src/app/window_drag_provider.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'feedback_actions.dart';
import 'package:smplayer_flutter/src/library/data/library_models.dart';
import 'package:smplayer_flutter/src/library/data/library_providers.dart';
import 'package:smplayer_flutter/src/library/data/library_repository.dart';
import 'package:smplayer_flutter/src/library/data/library_scan_task_coordinator.dart';
import 'package:smplayer_flutter/src/library/ui/headered_playlist_app_bar_portal.dart';
import 'package:smplayer_flutter/src/library/ui/headered_playlist_model.dart';
import 'package:smplayer_flutter/src/library/ui/headered_playlist_shell_metrics.dart';
import 'package:smplayer_flutter/src/library/ui/library_page_actions.dart';
import 'package:smplayer_flutter/src/library/ui/menu_flyout.dart';
import 'package:smplayer_flutter/src/library/ui/menu_flyout_helpers.dart';
import 'package:smplayer_flutter/src/library/ui/music_dialog.dart';
import 'package:smplayer_flutter/src/library/ui/popup_dialog.dart';
import 'package:smplayer_flutter/src/platform/desktop_feature_service.dart';
import 'package:smplayer_flutter/src/platform/external_open_model.dart';
import 'package:smplayer_flutter/src/playback/media_control.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_lyrics.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_page.dart';
import 'package:smplayer_flutter/src/playback/media_control_model.dart';
import 'package:smplayer_flutter/src/playback/media_control_provider.dart';
import 'package:smplayer_flutter/src/playback/media_control_track_factory.dart';
import 'package:smplayer_flutter/src/playback/mini_mode_surface.dart';
import 'package:smplayer_flutter/src/playback/playback_queue_actions.dart';
import 'package:smplayer_flutter/src/playback/quick_play_model.dart';
import 'package:smplayer_flutter/src/playback/source_group_play.dart';
import 'package:smplayer_flutter/src/playback/source_random_play.dart';
import 'package:smplayer_flutter/src/remote/ai_agent_remote_controller.dart';
import 'package:smplayer_flutter/src/remote/ai_agent_settings_codec.dart';
import 'package:smplayer_flutter/src/settings/settings_controller.dart';
import 'package:smplayer_flutter/src/settings/settings_model.dart';
import 'package:smplayer_flutter/src/settings/settings_page.dart'
    show showSmPlayerAccountDialog;

part 'shell_page_playback_methods.dart';
part 'shell_page_audio_source.dart';
part 'shell_page_player_actions.dart';
part 'shell_page_mini_mode_actions.dart';
part 'shell_page_navigation_methods.dart';
part 'shell_page_desktop_methods.dart';
part 'shell_page_voice_methods.dart';
part 'shell_page_queue_methods.dart';
part 'shell_page_agent_methods.dart';
part 'shell_mac_menus.dart';
part 'shell_car_audio.dart';

bool _globalNavigationCollapsed = false;

@visibleForTesting
void resetSmPlayerShellGlobalStateForTest() {
  _globalNavigationCollapsed = false;
}

@visibleForTesting
void setSmPlayerShellNavigationCollapsedForTest(bool collapsed) {
  _globalNavigationCollapsed = collapsed;
}

class SmPlayerShellPage extends ConsumerStatefulWidget {
  const SmPlayerShellPage({
    super.key,
    this.child,
    this.currentPath,
    this.currentLocation,
    this.canGoBack = false,
    this.onNavigate,
    this.onGoBack,
    this.onSearchCommit,
    this.desktopFeatureService,
    this.settingsController,
    this.settingsRepository,
    this.appVersion,
    this.initialExternalFilePaths = const [],
    this.initialExternalCommands = const [],
    this.initialDisplayMode = SmPlayerDisplayMode.normal,
  });

  final Widget? child;
  final String? currentPath;
  final String? currentLocation;
  final bool canGoBack;
  final ValueChanged<String>? onNavigate;
  final VoidCallback? onGoBack;
  final MainNavigationSearchCommit? onSearchCommit;
  final DesktopFeatureService? desktopFeatureService;
  final SettingsController? settingsController;
  final LibraryRepository? settingsRepository;
  final String? appVersion;
  final List<String> initialExternalFilePaths;
  final List<ExternalAppCommand> initialExternalCommands;
  final SmPlayerDisplayMode initialDisplayMode;

  @override
  ConsumerState<SmPlayerShellPage> createState() => _SmPlayerShellPageState();
}

class _SmPlayerShellPageState extends ConsumerState<SmPlayerShellPage>
    with WidgetsBindingObserver {
  static const _playbackStallCheckInterval = Duration(milliseconds: 500);
  static const _playbackStallTimeout = Duration(seconds: 8);
  static const _playbackProgressEpsilonSeconds = 0.05;
  static const _pendingSeekToleranceSeconds = 0.25;

  late final SettingsController _settingsController;
  late final MediaControlController _mediaControlController;
  late final DesktopFeatureService _desktopFeatureService;
  late final AudioPlayer _audioPlayer;
  late final List<StreamSubscription<Object?>> _audioSubscriptions;
  var _isNavigationPaneOpen = true;
  var _isMinimalNavigationOpen = false;
  var _isNavigationSearchHistoryOpen = false;
  var _navigationSearchDismissEpoch = 0;
  var _navigationSearchFocusEpoch = 0;
  var _isImmersiveModeOverlayVisible = false;
  final _immersiveTransitionProgress = ValueNotifier(0.0);
  late var _isMiniMode = widget.initialDisplayMode == SmPlayerDisplayMode.mini;
  MiniModePanel? _miniModePanel;
  Size? _miniModePanelLayout;
  bool _resizingMiniModePanel = false;
  late Size _miniModeCompactSize;
  Size? _miniModeSizeDuringResize;
  var _isWindowVisible = true;
  late var _isWindowFullScreen =
      widget.initialDisplayMode == SmPlayerDisplayMode.fullScreen;
  var _isWindowMaximized = false;
  var _syncingAudioPlayer = false;
  var _lastAudioState = const MediaControlState.empty();
  var _audioLoadSerial = 0;
  Future<void> _pendingAudioSourceOperation = Future.value();
  int? _loadingAudioTrackId;
  String? _loadingAudioPath;
  var _pendingAudioAutoplay = false;
  double? _pendingAudioSeekSeconds;
  var _playbackRuntimeSettingsRestored = false;
  var _playbackTrackRestoreScheduled = false;
  var _playbackTrackRestored = false;
  var _restoringPlaybackTrack = false;
  SmPlayerNavigationMode? _navigationMode;
  var _currentPath = '/songs';
  final _routeMemory = <String, String>{};
  final _navigationHistory = <String>[];
  final _pageStorageBucket = PageStorageBucket();
  var _searchText = '';
  int? _loadedAudioTrackId;
  String? _loadedAudioPath;
  int? _finishingAudioTrackId;
  final _persistedAudioDurations = <int, int>{};
  StreamSubscription<ConnectivityResult>? _playbackNetworkSubscription;
  Future<void>? _playbackNetworkRecovery;
  Timer? _playbackStallTimer;
  Timer? _desktopLyricsRetryTimer;
  double _stalledProgressSeconds = 0;
  DateTime? _stalledProgressStartedAt;
  late final ValueNotifier<({LibrarySong song, SongDialogMode mode})?>
  _playerDialogNotifier;
  late final ValueNotifier<int> _playerDialogRefreshNotifier;
  String? _lastDesktopTraySignature;
  String? _lastDesktopLyricsSignature;
  String? _pendingDesktopLyricsSignature;
  String? _desktopLyricsRetrySignature;
  String? _lastMediaSessionSignature;
  bool? _lastWindowControlsLight;
  int? _desktopLyricsSongId;
  int? _desktopLyricsLoadingSongId;
  LyricsRequestMode? _desktopLyricsMode;
  LyricsSnapshot? _desktopLyrics;
  var _desktopLyricsLoadRevision = 0;
  var _voiceAssistantOpen = false;
  final _shellFrameKey = GlobalKey();
  var _playerLyricsRefreshRevision = 0;
  late final bool _ownsSettingsController;
  late SettingsSnapshot _observedSettingsSnapshot;
  final _playerArtworkResolveAttemptedSongIds = <int>{};
  final _playerArtworkResolvingSongIds = <int>{};
  final _playerArtworkErrorAttemptedKeys = <String>{};
  final _playerArtworkErrorResolvingKeys = <String>{};
  String? _releaseNotesDialogVersion;
  var _releaseNotesChecked = false;
  int _queueLoadRevision = 0;
  ArtistSplitAnalysisResult? _startupArtistSplitResult;
  var _startupArtistSplitChecked = false;
  var _startupArtistSplitApplying = false;
  int? _lastNotifiedSongId;
  final _pendingPlayerFavoriteSongIds = <int>{};
  String? _lastPersistedPage;
  Future<void>? _pendingQuit;

  late final _carAudio = _CarAudioBridge(this);
  late final _macMenus = _MacMusicMenuBridge(this);

  @override
  void initState() {
    super.initState();
    if (Platform.isMacOS) _macMenus.attach();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_handlePlaybackShortcutKey);
    _ownsSettingsController = widget.settingsController == null;
    _settingsController =
        widget.settingsController ??
        SettingsController(null, widget.settingsRepository);
    _observedSettingsSnapshot = _settingsController.snapshot;
    _mediaControlController = MediaControlController(
      null,
      _settingsController.savePlaybackSettingsImmediate,
    );
    _playerDialogNotifier = ValueNotifier(null);
    _playerDialogRefreshNotifier = ValueNotifier(0);
    _audioPlayer = AudioPlayer();
    _watchPlaybackNetwork();
    unawaited(
      ref.read(musicShareProvider).startup.catchError((
        Object error,
        StackTrace stack,
      ) {
        debugPrint(
          'Simple Melody Player sharing startup failed: $error\n$stack',
        );
      }),
    );
    _mediaControlController.addListener(_syncAudioPlayerFromController);
    if (Platform.isIOS) _carAudio.attach();
    _settingsController.addListener(_handleSettingsChanged);
    _audioSubscriptions = [
      _audioPlayer.positionStream.listen(_handleAudioPositionChanged),
      _audioPlayer.durationStream.listen(_handleAudioDurationChanged),
      _audioPlayer.playerStateStream.listen(_handleAudioPlayerStateChanged),
      _audioPlayer.errorStream.listen(_handleAudioPlaybackError),
    ];
    _desktopFeatureService =
        widget.desktopFeatureService ??
        createDesktopFeatureService(
          settingsRepository: widget.settingsRepository,
        );
    if (Platform.isWindows) _listenForWindowsMediaSession();
    unawaited(
      _desktopFeatureService.initialize(_handleDesktopFeatureAction).then((_) {
        if (!mounted) {
          return;
        }
        _lastDesktopLyricsSignature = null;
        setState(() {});
      }),
    );
    if (_isMiniMode) {
      unawaited(_desktopFeatureService.enterMiniMode());
    } else if (widget.initialDisplayMode == SmPlayerDisplayMode.fullScreen) {
      unawaited(_desktopFeatureService.setWindowFullScreen(true));
    } else {
      unawaited(_restoreDesktopWindowFullScreenState());
    }
    unawaited(_restoreDesktopWindowMaximizedState());
    unawaited(ref.read(libraryRepositoryProvider).commitPendingDeletes());
    unawaited(_initializeAiAgentRemote());
    _restorePlaybackRuntimeSettings();
    _restoreNavigationPaneState();
    _recordNavigationLocation(
      widget.currentLocation ?? widget.currentPath ?? _currentPath,
    );
    _rememberRoute(
      widget.currentLocation ?? widget.currentPath ?? _currentPath,
    );
    _persistCurrentPage(
      widget.currentLocation ?? widget.currentPath ?? _currentPath,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleInitialExternalInputs();
    });
  }

  @override
  void didUpdateWidget(covariant SmPlayerShellPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncNavigationMode(MediaQuery.sizeOf(context).width);
    final currentPath = widget.currentPath ?? _currentPath;
    final currentLocation = widget.currentLocation ?? currentPath;
    final previousLocation =
        oldWidget.currentLocation ?? oldWidget.currentPath ?? _currentPath;
    if (currentLocation != previousLocation) {
      if (_routeSection(_pathFromLocation(currentLocation)) == '/local' &&
          _routeSection(_pathFromLocation(previousLocation)) == '/local') {
        _replaceCurrentNavigationLocation(currentLocation);
      } else {
        _recordNavigationLocation(currentLocation);
      }
      _rememberRoute(currentLocation);
      _persistCurrentPage(currentLocation);
    }
  }

  @override
  void dispose() {
    if (Platform.isMacOS) _macMenus.dispose();
    if (Platform.isIOS) _carAudio.dispose();
    HardwareKeyboard.instance.removeHandler(_handlePlaybackShortcutKey);
    WidgetsBinding.instance.removeObserver(this);
    _mediaControlController.removeListener(_syncAudioPlayerFromController);
    if (Platform.isWindows) _mediaControlController.removeListener(_syncSmtc);
    _settingsController.removeListener(_handleSettingsChanged);
    unawaited(aiAgentRemoteController.detach());
    _desktopLyricsRetryTimer?.cancel();
    unawaited(_playbackNetworkSubscription?.cancel());
    for (final subscription in _audioSubscriptions) {
      unawaited(subscription.cancel());
    }
    _audioLoadSerial += 1;
    unawaited(_runAudioSourceOperation('dispose', _audioPlayer.dispose));
    _stopPlaybackStallTimer();
    _desktopFeatureService.dispose();
    if (_ownsSettingsController) {
      _settingsController.dispose();
    }
    _immersiveTransitionProgress.dispose();
    _playerDialogNotifier.dispose();
    _playerDialogRefreshNotifier.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncNavigationMode(MediaQuery.sizeOf(context).width);
  }

  @override
  void didChangeMetrics() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _syncNavigationMode(MediaQuery.sizeOf(context).width);
    });
  }

  void _handleSettingsChanged() {
    final previous = _observedSettingsSnapshot;
    final next = _settingsController.snapshot;
    _observedSettingsSnapshot = next;

    var shouldRebuild = false;
    if (_settingsAffectDesktopLyrics(previous, next)) {
      _lastDesktopLyricsSignature = null;
      _pendingDesktopLyricsSignature = null;
      _desktopLyricsRetrySignature = null;
      shouldRebuild = true;
    }
    if (_settingsAffectDesktopTray(previous, next)) {
      _lastDesktopTraySignature = null;
      shouldRebuild = true;
    }
    if (_settingsAffectWindowControls(previous, next)) {
      _lastWindowControlsLight = null;
      shouldRebuild = true;
    }
    if (previous.previousButtonRestartsTrack !=
        next.previousButtonRestartsTrack) {
      shouldRebuild = true;
    }
    if (!shouldRebuild) {
      return;
    }
    if (mounted) {
      setState(() {});
    }
  }

  bool _settingsAffectDesktopLyrics(
    SettingsSnapshot previous,
    SettingsSnapshot next,
  ) {
    return previous.desktopLyricsEnabled != next.desktopLyricsEnabled ||
        previous.desktopLyricsLocked != next.desktopLyricsLocked ||
        previous.desktopLyricsColor != next.desktopLyricsColor ||
        previous.desktopLyricsStrokeColor != next.desktopLyricsStrokeColor ||
        previous.desktopLyricsDoubleLine != next.desktopLyricsDoubleLine ||
        previous.desktopLyricsFontSize != next.desktopLyricsFontSize ||
        previous.desktopLyricsFontFamily != next.desktopLyricsFontFamily ||
        previous.desktopLyricsOpacity != next.desktopLyricsOpacity ||
        previous.desktopLyricsBounds != next.desktopLyricsBounds ||
        previous.playerLyricsSource != next.playerLyricsSource ||
        _settingsAffectWindowControls(previous, next);
  }

  bool _settingsAffectDesktopTray(
    SettingsSnapshot previous,
    SettingsSnapshot next,
  ) {
    return previous.quitOnClose != next.quitOnClose;
  }

  bool _settingsAffectWindowControls(
    SettingsSnapshot previous,
    SettingsSnapshot next,
  ) {
    return previous.nightMode != next.nightMode ||
        previous.nightModeStartTime != next.nightModeStartTime ||
        previous.nightModeEndTime != next.nightModeEndTime;
  }

  @override
  Widget build(BuildContext context) {
    final duoBar =
        ref
            .watch(
              duoTrailingBarProvider((
                MediaQuery.sizeOf(context),
                MediaQuery.viewPaddingOf(context),
              )),
            )
            .valueOrNull;
    final currentPath = widget.currentPath ?? _currentPath;
    final windowWidth = MediaQuery.sizeOf(context).width;
    _syncNavigationMode(windowWidth);
    final canGoBack = widget.canGoBack || _navigationHistory.length > 1;
    final shellColors = ShellThemeColors.of(context);
    final rawHeaderedPlaylistAppBar = ref.watch(
      headeredPlaylistAppBarPortalProvider,
    );
    ref.listen(lyricsSavedEventProvider, (previous, next) {
      if (next case final event?) {
        _refreshPlayerLyricsAfterSave(event.songId);
      }
    });
    ref.listen(libraryContentDataProvider, (previous, next) {
      // Playback notifications must run after dependent providers finish rebuilding.
      scheduleMicrotask(() {
        if (!mounted) return;
        final snapshot = ref.read(libraryContentDataProvider).valueOrNull;
        final track = _mediaControlController.state.track;
        final song = resolveShellPlayerSong(snapshot, track.id);
        if (song != null && !identical(song, track.song)) {
          _mediaControlController.updateTrackMetadata(
            mediaControlTrackForSong(song, context.smPlayerI18n),
          );
        }
      });
    });
    final currentLocation = widget.currentLocation ?? currentPath;
    final layout = ShellLayoutState.resolve(
      currentPath: currentPath,
      currentLocation: currentLocation,
      windowWidth: windowWidth,
      navigationPaneOpen: _isNavigationPaneOpen,
      minimalNavigationOpen: _isMinimalNavigationOpen,
      canGoBack: canGoBack,
      rawHeaderedPlaylistAppBar: rawHeaderedPlaylistAppBar,
      duoBar: duoBar,
    );
    final navigation = ShellNavigationHost(
      layout: layout,
      colors: shellColors,
      searchText: _searchText,
      onPaneToggle: _toggleNavigationPane,
      onGoBack: _goBack,
      onSearchTextChanged: (value) {
        setState(() {
          _searchText = value;
        });
      },
      onSearchCommitted: (value, [type = SearchHistoryType.sidebar]) {
        _commitSearchWithRepository(
          value,
          type,
          repository: ref.read(libraryRepositoryProvider),
        );
      },
      onRecentSearchSelected: _openSearchWithoutRecording,
      onSearchCleared: _clearSearch,
      searchHistoryDismissEpoch: _navigationSearchDismissEpoch,
      searchFocusEpoch: _navigationSearchFocusEpoch,
      onSearchHistoryOpenChanged: (open) {
        if (_isNavigationSearchHistoryOpen == open) {
          return;
        }
        setState(() {
          _isNavigationSearchHistoryOpen = open;
        });
      },
      onItemInvoked: _navigateTo,
      onRecentSearchRemove: _removeShellRecentSearch,
      onRecentSearchesClear: _clearShellRecentSearches,
      onCreatePlaylist: () => _createPlaylistFromNavigationAction(ref),
      onDuplicatePlaylist: (playlist) {
        unawaited(
          _duplicatePlaylistFromNavigation(
            ref: ref,
            snapshot: ref.read(libraryContentDataProvider).valueOrNull,
            playlist: playlist,
          ),
        );
      },
      onRenamePlaylist:
          (playlist) => _renamePlaylistFromNavigationAction(ref, playlist),
      onDeletePlaylist: (playlist) {
        final snapshot = ref.read(libraryContentDataProvider).valueOrNull;
        final i18n =
            ref.read(smPlayerI18nProvider).value ?? context.smPlayerI18n;
        unawaited(
          _deletePlaylistFromNavigation(
            ref: ref,
            i18n: i18n,
            snapshot: snapshot,
            playlist: playlist,
          ),
        );
      },
      onReorderPlaylists: (playlistIds) {
        unawaited(
          _reorderPlaylistsFromNavigation(ref: ref, playlistIds: playlistIds),
        );
      },
      onPlaylistRandomPlay: (playlistId) {
        unawaited(_randomPlayPlaylist(ref, playlistId));
      },
      onWindowDragStart: _startWindowDrag,
      onWindowDragEnd: _stopWindowDrag,
      onTitlebarTap: _dismissNavigationSurface,
    );
    return ProviderScope(
      overrides: [
        mediaControlControllerProvider.overrideWith((ref) {
          return _mediaControlController;
        }),
        smPlayerWindowDragProvider.overrideWithValue(
          SmPlayerWindowDragCallbacks(
            onStart: _startWindowDrag,
            onEnd: _stopWindowDrag,
          ),
        ),
        smPlayerWindowControlsProvider.overrideWithValue(
          SmPlayerWindowControls(
            isMaximized: _isWindowMaximized,
            light:
                _lastWindowControlsLight ??
                (Theme.of(context).brightness == Brightness.dark),
            onMinimize: _minimizeDesktopWindow,
            onToggleMaximize: _toggleDesktopWindowMaximized,
            onClose: _closeDesktopWindow,
          ),
        ),
        headeredPlaylistScrollbarBottomProvider.overrideWithValue(
          SmPlayerShellMetrics.playerTopRadius + 10,
        ),
        smPlayerShellActionsProvider.overrideWithValue(
          SmPlayerShellActions(
            onOpenVoiceAssistant:
                supportsVoiceAssistant()
                    ? () {
                      final snapshot =
                          ref.read(libraryContentDataProvider).valueOrNull;
                      final i18n =
                          ref.read(smPlayerI18nProvider).value ??
                          context.smPlayerI18n;
                      _showVoiceAssistantDialog(snapshot, i18n);
                    }
                    : null,
            onCloseWindow: _closeDesktopWindow,
            onExitWindowFullScreen: _exitDesktopWindowFullScreen,
            onToggleWindowFullScreen: _toggleDesktopWindowFullScreen,
            isWindowFullScreen: _isWindowFullScreen,
            onEnterMiniMode: _enterMiniMode,
            onToggleDesktopLyrics: _toggleDesktopLyricsFromPlatform,
            onExitImmersiveMode: _exitImmersiveMode,
            onNavigate: _navigateTo,
          ),
        ),
      ],
      child: SmPlayerShellFrame(
        key: _shellFrameKey,
        colors: shellColors,
        isMiniMode: _isMiniMode,
        miniModeHost: _buildMiniModeHost(),
        watchSettings: _settingsController,
        watchBottom:
            _isImmersiveModeOverlayVisible ? null : layout.playerHeight,
        extendTrailingBackground: layout.duoBar != null,
        children: [
          ShellWorkspaceHost(
            layout: layout,
            pageStorageBucket: _pageStorageBucket,
            navigationMenuLabel: shellNavigationMenuLabel(
              context: context,
              navigationVisible: layout.isNavigationPaneVisible,
            ),
            onNavigationMenuPressed: _toggleNavigationPane,
            immersiveOverlayVisible: _isImmersiveModeOverlayVisible,
            child: widget.child ?? const SizedBox.shrink(),
          ),
          ShellNavigationDismissLayer(
            visible:
                layout.isNavigationOverlaySurface ||
                _isNavigationSearchHistoryOpen,
            leftInset: layout.sidebarSurfaceWidth,
            onDismiss: _dismissNavigationSurface,
          ),
          if (!layout.hasDuoRail) navigation,
          ShellNavigationPlayerBackdrop(layout: layout, colors: shellColors),
          ShellPlayerHost(
            immersiveOverlayVisible: _isImmersiveModeOverlayVisible,
            immersiveTransitionProgress: _immersiveTransitionProgress,
            layout: layout,
            duoNavigation: layout.hasDuoRail ? navigation : null,
            mediaControlController: _mediaControlController,
            settingsController: _settingsController,
            isWindowFullScreen: _isWindowFullScreen,
            playerDialogNotifier: _playerDialogNotifier,
            resolvePlayerSong: _resolvePlayerSong,
            playbackSongIds: _playbackSongIds,
            isPlaybackQueueEmpty: _isPlaybackQueueEmpty,
            scheduleRestorePlaybackTrack: _scheduleRestorePlaybackTrack,
            ensurePlayerArtworkResolved: _ensurePlayerArtworkResolved,
            syncDesktopFeatures: _syncDesktopFeatures,
            desktopLyricsForSong: _desktopLyricsForSong,
            onTogglePlayPause: _togglePlayerTransport,
            onPlayWithoutTrack: _playWithoutTrack,
            onPrevious: () => _playFromTransport(forward: false),
            onForcePrevious:
                () => _playFromTransport(forward: false, forcePrevious: true),
            onNext: () => _playFromTransport(forward: true),
            onToggleShuffle: _toggleShufflePlayback,
            onToggleDesktopLyrics: _toggleDesktopLyricsFromPlatform,
            onToggleFavorite: _togglePlayerFavorite,
            onQuickPlay: _quickPlayLibraryAsync,
            onOpenNowPlaying: _enterImmersiveMode,
            onArtworkError: _refreshPlayerArtworkAfterError,
            onToggleWindowFullScreen: _toggleDesktopWindowFullScreen,
            onEnterMiniMode: _enterMiniMode,
            onOpenVoiceAssistant:
                supportsVoiceAssistant() ? _showVoiceAssistantDialog : null,
            onAddToNowPlaying: _addPlayerSongToNowPlaying,
            onCreatePlaylist: (ref, song, name) {
              createPlaylistWithSongs(
                context: context,
                ref: ref,
                i18n: context.smPlayerI18n,
                playlists:
                    ref
                        .read(libraryContentDataProvider)
                        .valueOrNull
                        ?.playlists ??
                    const [],
                defaultName: name,
                songIds: [song.id],
              );
            },
            onAddToPlaylist: (ref, song, playlistId) {
              _addPlayerSongToPlaylist(ref, song, playlistId);
            },
            onRevealPath: _revealPath,
            onNavigate: _navigateTo,
          ),
          ShellDesktopLyricsHost(
            layout: layout,
            mediaControlController: _mediaControlController,
            settingsController: _settingsController,
            resolvePlayerSong: _resolvePlayerSong,
            onPrevious: () => _playFromTransport(forward: false),
            onNext: () => _playFromTransport(forward: true),
            onTogglePlayPause: _togglePlayPauseFromCurrentQueue,
            onSeekOffset:
                (song, deltaMs) => _updateDesktopLyricsOffset(
                  song,
                  song.lyricsOffsetMs + deltaMs,
                ),
            onResetOffset: (song) => _updateDesktopLyricsOffset(song, 0),
            onToggleLock: _toggleDesktopLyricsLock,
            onClose: _disableDesktopLyrics,
            onOpenSettings: () {
              _navigateTo('/settings#desktop-lyrics');
            },
          ),
          ShellImmersiveModeOverlayHost(
            transitionProgress: _immersiveTransitionProgress,
            visible: _isImmersiveModeOverlayVisible,
            duoBar: duoBar,
          ),
          ShellTitlebarHost(
            layout: layout,
            immersiveOverlayVisible: _isImmersiveModeOverlayVisible,
            windowControlsLight: _lastWindowControlsLight,
            isWindowMaximized: _isWindowMaximized,
            isWindowFullScreen: _isWindowFullScreen,
            onExitFullScreen: _exitDesktopWindowFullScreen,
            onPaneToggle: _toggleNavigationPane,
            onGoBack: _goBack,
            onWindowDragStart: _startWindowDrag,
            onWindowDragEnd: _stopWindowDrag,
            onTitlebarTap: _dismissNavigationSurface,
            onMinimize: _minimizeDesktopWindow,
            onToggleMaximize: _toggleDesktopWindowMaximized,
            onClose: _closeDesktopWindow,
          ),
          ShellOverlayHost(
            playerDialogNotifier: _playerDialogNotifier,
            playerDialogRefreshNotifier: _playerDialogRefreshNotifier,
            mediaControlController: _mediaControlController,
            releaseNotesDialogVersion: _releaseNotesDialogVersion,
            startupArtistSplitResult: _startupArtistSplitResult,
            startupArtistSplitApplying: _startupArtistSplitApplying,
            onTogglePlayPause: _togglePlayPauseFromCurrentQueue,
            onRevealPath: _revealPath,
            onCloseReleaseNotes: _closeReleaseNotes,
            onDismissStartupArtistSplitReview: _dismissStartupArtistSplitReview,
            onApplyStartupArtistSplits: _applyStartupArtistSplits,
          ),
        ],
      ),
    );
  }

  bool _handlePlaybackShortcutKey(KeyEvent event) {
    if (event is! KeyDownEvent) {
      return false;
    }
    if (Platform.isMacOS &&
        const [
          LogicalKeyboardKey.f7,
          LogicalKeyboardKey.f8,
          LogicalKeyboardKey.f9,
          LogicalKeyboardKey.mediaPlay,
          LogicalKeyboardKey.mediaPause,
          LogicalKeyboardKey.mediaPlayPause,
          LogicalKeyboardKey.mediaTrackNext,
          LogicalKeyboardKey.mediaTrackPrevious,
        ].contains(event.logicalKey)) {
      return true;
    }
    if (_isWindowFullScreen && event.logicalKey == LogicalKeyboardKey.escape) {
      _exitDesktopWindowFullScreen();
      return true;
    }
    if (_shouldIgnorePlaybackShortcutFocus(
      FocusManager.instance.primaryFocus,
    )) {
      return false;
    }

    final keyboard = HardwareKeyboard.instance;
    final shortcut = playbackShortcutForKey(
      key: event.logicalKey,
      control: keyboard.isControlPressed,
      alt: keyboard.isAltPressed,
      meta: keyboard.isMetaPressed,
      shift: keyboard.isShiftPressed,
    );
    if (shortcut == null) {
      return false;
    }

    _applyPlaybackShortcut(shortcut);
    return true;
  }
}
