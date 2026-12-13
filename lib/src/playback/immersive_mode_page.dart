import 'vinyl_swipe_target.dart';
import 'source_group_play.dart';
import 'source_random_play.dart';
import 'package:smplayer_flutter/src/playback/source_quick_play.dart';
import 'dart:async';
import 'dart:io' show Platform;
import '../app/macos_full_screen_controls.dart';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smplayer_flutter/src/app/duo_shell_layout.dart';
import 'package:smplayer_flutter/src/app/shell_actions.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/data/library_models.dart';
import 'package:smplayer_flutter/src/library/data/library_providers.dart';
import 'package:smplayer_flutter/src/library/ui/artists_page_model.dart'
    as artists_model;
import 'package:smplayer_flutter/src/library/ui/album_cover_hero.dart';
import 'package:smplayer_flutter/src/library/ui/menu_flyout_helpers.dart';
import 'package:smplayer_flutter/src/library/ui/library_page_actions.dart';
import 'package:smplayer_flutter/src/library/ui/music_dialog.dart';
import 'package:smplayer_flutter/src/library/ui/page_selection_store.dart';
import 'package:smplayer_flutter/src/library/ui/song_display_helpers.dart'
    as song_display;
import 'package:smplayer_flutter/src/platform/desktop_feature_service.dart';
import 'package:smplayer_flutter/src/playback/media_control.dart';
import 'package:smplayer_flutter/src/playback/media_control_model.dart';
import 'package:smplayer_flutter/src/playback/media_control_provider.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_app_bar.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_constants.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_control_panel.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_model.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_multi_select_bar.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_scaffold.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_stage.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_queue.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_theme.dart';
import 'package:smplayer_flutter/src/playback/playback_queue_actions.dart';
import 'package:smplayer_flutter/src/settings/settings_controller.dart';
import 'package:smplayer_flutter/src/settings/settings_model.dart'
    show NightMode;
import '../remote/music_source_providers.dart';
import '../remote/music_source_selector.dart';

part 'immersive_mode_page_actions.dart';
part 'immersive_mode_queue_sheet.dart';

class ImmersiveModePage extends ConsumerStatefulWidget {
  const ImmersiveModePage({super.key, this.duoBar, this.onTransitionProgress})
    : onCloseQueueSheet = null,
      onLeaveImmersiveMode = null;

  const ImmersiveModePage.queueSheet({
    super.key,
    required VoidCallback onClose,
    this.onLeaveImmersiveMode,
  }) : onTransitionProgress = null,
       onCloseQueueSheet = onClose,
       duoBar = null;

  final DuoTrailingBar? duoBar;
  final ValueChanged<double>? onTransitionProgress;
  final VoidCallback? onCloseQueueSheet;
  final VoidCallback? onLeaveImmersiveMode;

  @override
  ConsumerState<ImmersiveModePage> createState() => _ImmersiveModePageState();
}

class _ImmersiveModePageState extends ConsumerState<ImmersiveModePage>
    with SingleTickerProviderStateMixin {
  late final _selection =
      widget.onCloseQueueSheet == null
          ? PageSelectionController<int>.stored('now-playing-full')
          : PageSelectionController<int>();
  final _queueController = ScrollController();
  final _songInfoKey = GlobalKey();
  Record? _vinylQueueKey;
  late ResolveVinylSwipe _preparedVinylSwipe;
  final _lyricsKey = GlobalKey();
  var _isPlaylistOpen = false;
  var _isExiting = false;
  SongDialogMode? _dialogMode;
  int? _artworkLookupSongId;
  int? _resolvedArtworkSongId;
  String _resolvedArtworkPath = '';
  String _coverColorArtworkPath = '';
  Color _coverColor = const Color(0xff5b87b6);
  var _lyricsRefreshRevision = 0;
  late int _currentClockMinute;
  Timer? _clockMinuteTimer;
  Timer? _playerBarHideTimer;
  final _activePointers = <int>{};
  var _playerBarVisible = true;
  var _playerMenuOpen = false;
  late final AnimationController _entranceController;
  late final _controlsEntrance = _entranceController.drive(
    CurveTween(curve: const Interval(0.5, 1, curve: Curves.easeOut)),
  );
  var _tickerModeEnabled = false;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
      reverseDuration: const Duration(milliseconds: 400),
    )..addListener(
      () => widget.onTransitionProgress?.call(_entranceController.value),
    );
    _currentClockMinute = getCurrentClockMinute();
    _clockMinuteTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _currentClockMinute = getCurrentClockMinute();
      });
    });
  }

  void _updateImmersiveState(VoidCallback update) => setState(update);

  @override
  void dispose() {
    _entranceController.dispose();
    _clockMinuteTimer?.cancel();
    _playerBarHideTimer?.cancel();
    _queueController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tickerModeEnabled = TickerMode.valuesOf(context).enabled;
    final becameActive = tickerModeEnabled && !_tickerModeEnabled;
    _tickerModeEnabled = tickerModeEnabled;
    if (!tickerModeEnabled) {
      _playerBarHideTimer?.cancel();
      _activePointers.clear();
    }
    if (widget.onCloseQueueSheet == null && becameActive) {
      _playerBarVisible = true;
      _schedulePlayerBarHide();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _tickerModeEnabled && !_isExiting) {
          _entranceController.forward(from: 0);
        }
      });
    }
  }

  void _schedulePlayerBarHide() {
    _playerBarHideTimer?.cancel();
    if (!_tickerModeEnabled ||
        _isExiting ||
        _playerMenuOpen ||
        _activePointers.isNotEmpty) {
      return;
    }
    _playerBarHideTimer = Timer(playerControlsHideDelay, () {
      setState(() => _playerBarVisible = false);
    });
  }

  void _showPlayerBar(PointerEvent _) {
    if (_isExiting) return;
    if (!_playerBarVisible) setState(() => _playerBarVisible = true);
    _schedulePlayerBarHide();
  }

  void _beginPlayerInteraction(PointerEvent event) {
    _activePointers.add(event.pointer);
    _showPlayerBar(event);
  }

  void _endPlayerInteraction(PointerEvent event) {
    _activePointers.remove(event.pointer);
    _schedulePlayerBarHide();
  }

  @override
  Widget build(BuildContext context) {
    final snapshotValue = ref.watch(libraryContentDataProvider);
    final closeQueueSheet = widget.onCloseQueueSheet;
    final recentSongs =
        closeQueueSheet == null
            ? ref.watch(recentSongsProvider)
            : const <RecentLibrarySong>[];
    ref.watch(libraryPlaylistOverridesProvider);
    ref.watch(libraryDeletedPlaylistIdsProvider);
    ref.watch(libraryPlaylistOrderProvider);
    final mediaState = ref.watch(
      mediaControlControllerProvider.select(
        (controller) => (
          track: controller.state.track,
          selectedQueueIndex: controller.state.selectedQueueIndex,
          isPlaying: controller.state.isPlaying,
          playbackNoticeKey: controller.state.playbackNoticeKey,
          durationSeconds: controller.state.durationSeconds,
        ),
      ),
    );
    final shellActions = ref.watch(smPlayerShellActionsProvider);
    final i18n = context.smPlayerI18n;

    return snapshotValue.when(
      skipLoadingOnReload: true,
      skipError: true,
      loading:
          () =>
              closeQueueSheet != null
                  ? const Center(child: CircularProgressIndicator())
                  : ImmersiveModeScaffold(
                    coverColor: _coverColor,
                    entranceAnimation: _entranceController,
                    child: Center(
                      child: Text(
                        i18n.t('nowPlaying.loading'),
                        style: const TextStyle(
                          color: ImmersiveModeColors.nightText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
      error:
          (_, _) =>
              closeQueueSheet != null
                  ? const SizedBox.shrink()
                  : ImmersiveModeScaffold(
                    coverColor: _coverColor,
                    entranceAnimation: _entranceController,
                    child: Center(
                      child: Text(
                        i18n.t('nowPlaying.noActiveTrack'),
                        style: const TextStyle(
                          color: ImmersiveModeColors.nightText,
                        ),
                      ),
                    ),
                  ),
      data: (snapshot) {
        final songOverrides = ref.watch(librarySongOverridesProvider);
        final songs = applyFavoriteOverridesToSongs(
          snapshot.songs,
          ref.watch(libraryFavoriteOverridesProvider),
          songOverrides,
        );
        final songsById = {for (final song in songs) song.id: song};
        final queueOverride = ref.watch(nowPlayingQueueOverrideProvider);
        final sourceQueueSongIds = queueOverride ?? snapshot.nowPlaying.songIds;
        final queueSongs =
            sourceQueueSongIds
                .map((songId) => songsById[songId])
                .whereType<LibrarySong>()
                .toList();
        final queueSongIds = queueSongs.map((song) => song.id).toList();
        final currentTrackId = mediaState.track.id;
        final selectedQueueIndex = currentPlaybackQueueIndex(
          sourceQueueSongIds,
          currentTrackId,
          mediaState.selectedQueueIndex ?? -1,
        );
        final visibleQueueIndex =
            currentTrackId == null || selectedQueueIndex < 0
                ? null
                : matchingQueueIndexByOccurrence(
                  currentTrackId,
                  sourceQueueSongIds,
                  selectedQueueIndex,
                  queueSongIds,
                );
        final currentSong = _resolveCurrentSong(
          mediaState.track,
          mediaState.durationSeconds,
          songsById,
          songOverrides,
        );
        if (closeQueueSheet == null) _ensureResolvedArtwork(currentSong);
        final displayArtworkPath = _displayArtworkPath(currentSong);
        _ensureCoverColor(displayArtworkPath);
        final noticeKey = mediaState.playbackNoticeKey;
        final noticeText = noticeKey == null ? null : i18n.t(noticeKey);
        final customPlaylists = _customPlaylists(
          _effectivePlaylists(snapshot.playlists),
        );
        final settings = smPlayerGlobalSettingsSnapshot;
        final immersiveNightActive =
            settings.nightMode == NightMode.onMode ||
            (settings.nightMode == NightMode.auto &&
                isMinuteInNightRange(
                  _currentClockMinute,
                  timeToMinute(settings.nightModeStartTime),
                  timeToMinute(settings.nightModeEndTime),
                ));
        final leaveQueue = closeQueueSheet ?? shellActions?.onExitImmersiveMode;
        final navigate = shellActions?.onNavigate;
        Widget buildQueuePanel(bool fullScreen) {
          return ImmersiveModePlaylist(
            open: closeQueueSheet != null || _isPlaylistOpen,
            i18n: i18n,
            songs: queueSongs,
            songIds: queueSongIds,
            currentTrackId: currentTrackId,
            selectedQueueIndex: visibleQueueIndex,
            isPlaying: mediaState.isPlaying,
            loading: mediaState.track.isLoading,
            selection: _selection,
            scrollController: _queueController,
            playlists: customPlaylists,
            playlistSnapshots: _effectivePlaylists(snapshot.playlists),
            folders: snapshot.folders,
            onClose:
                closeQueueSheet ??
                () {
                  setState(() {
                    _selection.cancel();
                    _isPlaylistOpen = false;
                  });
                },
            onReorder: _moveQueueSong,
            onReplaceQueue: _replaceQueue,
            currentQueueSongIds: () {
              return _currentQueueSongIds(queueSongIds);
            },
            onPlaySongs: _playQueueSongIds,
            onPlayTrack: _playQueueTrack,
            onTogglePlayPause: () {
              _togglePlayPauseFromQueue(sourceQueueSongIds);
            },
            onPlayNext: _playNext,
            onRemove: _removeQueueIndex,
            onSelectionChanged: () {
              setState(() {});
            },
            onAddToPlaylist: _addSongsToPlaylist,
            onToggleFavorite: _toggleSongsFavorite,
            onCreatePlaylist: _createPlaylist,
            onQuickPlay: () => _quickPlay(),
            onRandomPlay: () {
              _playSongIds(snapshot.songs.map((song) => song.id).toList());
            },
            onAddToNowPlaying: _addSongToNowPlaying,
            onGetPreferenceLevel: _getSongPreferenceLevel,
            onUndoPreference: _undoSongPreference,
            onSetPreference: _setSongPreference,
            onDeleteSongFromDisk: _deleteSongFromDisk,
            onMoveSongToFolder: _moveSongToFolder,
            onOpenSongDialog: _openMusicDialog,
            onRevealSong: _revealPath,
            onLocateSong:
                leaveQueue == null || navigate == null
                    ? null
                    : (songId) => locateSongInLocal(
                      context,
                      songId,
                      onNavigate: (location) {
                        leaveQueue();
                        widget.onLeaveImmersiveMode?.call();
                        navigate(location);
                      },
                    ),
            fullScreen: fullScreen,
            coverColor: _coverColor,
            multiSelectCommandBar: ImmersiveModeMultiSelectCommandBar(
              i18n: i18n,
              songs: queueSongs,
              songIds: queueSongIds,
              playlists: customPlaylists,
              defaultNewPlaylistName: getDefaultNewPlaylistName(
                i18n,
                _effectivePlaylists(snapshot.playlists),
              ),
              hideMultiSelectCommandBarAfterOperation:
                  snapshot.hideMultiSelectCommandBarAfterOperation,
              selection: _selection,
              currentQueueSongIds: () {
                return _currentQueueSongIds(queueSongIds);
              },
              onToggleFavorite: _toggleSongsFavorite,
              onAddToPlaylist: _addSongsToPlaylist,
              onPlay: _playQueueSongIds,
              onReplaceQueue: _replaceQueue,
              onRemoveSelectedQueueIndexes: (selectedIndexes, nextSongIds) {
                _removeSelectedQueueIndexes(
                  queueSongIds,
                  selectedIndexes,
                  nextSongIds,
                );
              },
              onSelectionChanged: () {
                setState(() {});
              },
            ),
          );
        }

        final dialog =
            currentSong == null || _dialogMode == null
                ? null
                : _buildImmersiveSongDialog(currentSong);
        if (closeQueueSheet != null) {
          return _immersiveQueueSheetBody(
            context,
            night: immersiveNightActive,
            queue: buildQueuePanel(true),
            dialog: dialog,
          );
        }

        Widget buildQueueLayer(double viewportWidth) {
          return Positioned(
            top: immersiveModeQueueEdgeInset,
            right: immersiveModeQueueEdgeInset,
            bottom: immersiveModeQueueEdgeInset,
            width: min(
              immersiveModeQueueMaxWidth,
              viewportWidth - immersiveModeQueueEdgeInset * 2,
            ),
            child: ImmersiveModeQueuePopoverHost(
              key: const ValueKey('ImmersiveMode.QueuePopoverHost'),
              open: _isPlaylistOpen,
              fullScreen: false,
              child: buildQueuePanel(false),
            ),
          );
        }

        Widget buildPlayerBarLayer(double viewportWidth) {
          final panel = ImmersiveModeControlPanel(
            key: const ValueKey('ImmersiveMode.PlayerBar'),
            song: currentSong,
            disabled: currentSong == null,
            hasQueue: sourceQueueSongIds.isNotEmpty,
            i18n: i18n,
            night: immersiveNightActive,
            onPrevious: () {
              _playPreviousFromQueue(sourceQueueSongIds);
            },
            onNext: () {
              _playNextFromQueue(sourceQueueSongIds);
            },
            onTogglePlayPause: () {
              _togglePlayPauseFromQueue(sourceQueueSongIds);
            },
            onQuickPlay: () => _quickPlay(),
            onToggleShuffle: _toggleShufflePlayback,
            onToggleFavorite:
                currentSong == null
                    ? null
                    : () {
                      unawaited(
                        _toggleSongsFavorite([
                          currentSong.id,
                        ], !currentSong.favorite),
                      );
                    },
            desktopLyricsEnabled: settings.desktopLyricsEnabled,
            onToggleDesktopLyrics: shellActions?.onToggleDesktopLyrics,
            onOpenVoiceAssistant: shellActions?.onOpenVoiceAssistant,
            onToggleWindowFullScreen: shellActions?.onToggleWindowFullScreen,
            isWindowFullScreen: shellActions?.isWindowFullScreen ?? false,
            onEnterMiniMode: shellActions?.onEnterMiniMode,
            onClose: () {
              _exitImmersiveMode(shellActions);
            },
            onMoreClick: (buttonContext) async {
              _playerMenuOpen = true;
              _playerBarHideTimer?.cancel();
              try {
                await _showMoreMenu(
                  buttonContext,
                  currentSong,
                  snapshot,
                  queueSongIds,
                  recentSongs: recentSongs,
                  shellActions: shellActions,
                  isCompact:
                      viewportWidth <= immersiveModeImmersiveCompactBreakpoint,
                );
              } finally {
                _playerMenuOpen = false;
                if (mounted) _schedulePlayerBarHide();
              }
            },
          );
          return Positioned(
            right: 0,
            bottom: 0,
            left: 0,
            height: immersiveModePlayerHeight,
            child: IgnorePointer(
              ignoring: _isExiting || !_playerBarVisible,
              child: ExcludeFocus(
                excluding: _isExiting || !_playerBarVisible,
                child: AnimatedOpacity(
                  opacity: _playerBarVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: FadeTransition(
                    opacity: _controlsEntrance,
                    child: panel,
                  ),
                ),
              ),
            ),
          );
        }

        return ImmersiveModeScaffold(
          artworkPath: displayArtworkPath,
          coverColor: _coverColor,
          night: immersiveNightActive,
          entranceAnimation: _entranceController,
          child: Builder(
            builder: (context) {
              final viewportWidth = MediaQuery.sizeOf(context).width;
              final useQueueSheet =
                  viewportWidth <= immersiveModeImmersiveCompactBreakpoint;
              final playerBarLayer = buildPlayerBarLayer(viewportWidth);
              final stagePadding = immersiveModeContentPadding(viewportWidth);
              final content = Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: stagePadding.copyWith(
                        right: stagePadding.right + (widget.duoBar?.width ?? 0),
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final compact =
                              viewportWidth <=
                              immersiveModeLayoutCompactBreakpoint;
                          return Consumer(
                            builder: (context, ref, child) {
                              final mediaControlState =
                                  ref
                                      .watch(mediaControlControllerProvider)
                                      .state;
                              return ImmersiveModeStage(
                                coverColor: _coverColor,
                                song: currentSong,
                                songInfoKey: _songInfoKey,
                                onRecordSwipe: _prepareVinylSwipe(
                                  sourceQueueSongIds,
                                  snapshot.songs,
                                  songsById,
                                  mediaControlState,
                                ),
                                lyricsKey: _lyricsKey,
                                artworkPath: displayArtworkPath,
                                mediaControlState: mediaControlState,
                                i18n: i18n,
                                refreshRevision: _lyricsRefreshRevision,
                                lyricsRequestMode: settings.playerLyricsSource,
                                onOpenArtist: _songDetailAction(
                                  currentSong,
                                  shellActions,
                                  artist: true,
                                ),
                                onOpenAlbum: _songDetailAction(
                                  currentSong,
                                  shellActions,
                                  artist: false,
                                ),
                                onOpenArtwork:
                                    currentSong == null || _isExiting
                                        ? null
                                        : () => _openMusicDialog(
                                          SongDialogMode.albumArt,
                                        ),
                                onSeekAndPlay:
                                    ref
                                        .read(mediaControlControllerProvider)
                                        .onSeekAndPlay,
                                compact: compact,
                                entranceAnimation: _entranceController,
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                  ImmersiveModeAppBar(
                    i18n: i18n,
                    opacity: _controlsEntrance,
                    enabled: !_isExiting,
                    playlistOpen: !useQueueSheet && _isPlaylistOpen,
                    duoBar: widget.duoBar,
                    onClose: () {
                      _exitImmersiveMode(shellActions);
                    },
                    onTogglePlaylist: () {
                      if (useQueueSheet) {
                        unawaited(
                          showImmersiveModeQueueSheet(
                            context,
                            onLeaveImmersiveMode:
                                shellActions?.onExitImmersiveMode,
                          ),
                        );
                        return;
                      }
                      setState(() {
                        _dialogMode = null;
                        if (_isPlaylistOpen) {
                          _selection.cancel();
                        }
                        _isPlaylistOpen = !_isPlaylistOpen;
                      });
                    },
                  ),
                  playerBarLayer,
                  if (Platform.isMacOS &&
                      shellActions?.isWindowFullScreen == true)
                    MacOSFullScreenControls(
                      visible: _playerBarVisible && !_isExiting,
                      onClose: shellActions!.onCloseWindow,
                      onExitFullScreen: shellActions.onExitWindowFullScreen,
                    ),
                  if (!useQueueSheet) buildQueueLayer(viewportWidth),
                  if (noticeText != null)
                    Positioned(
                      right: 76,
                      bottom: immersiveModePlayerHeight + 14,
                      left: 76,
                      child: ImmersiveModeErrorBanner(message: noticeText),
                    ),
                  if (dialog != null) dialog,
                ],
              );
              return Listener(
                behavior: HitTestBehavior.translucent,
                onPointerHover: _showPlayerBar,
                onPointerSignal: _showPlayerBar,
                onPointerDown: _beginPlayerInteraction,
                onPointerUp: _endPlayerInteraction,
                onPointerCancel: _endPlayerInteraction,
                onPointerPanZoomStart: _beginPlayerInteraction,
                onPointerPanZoomEnd: _endPlayerInteraction,
                child: content,
              );
            },
          ),
        );
      },
    );
  }

  LibrarySong? _resolveCurrentSong(
    MediaControlTrack track,
    double durationSeconds,
    Map<int, LibrarySong> songsById,
    Map<int, LibrarySong> songOverrides,
  ) {
    final trackId = track.id;
    if (trackId == null) {
      return null;
    }
    final librarySong = songsById[trackId] ?? songOverrides[trackId];
    if (librarySong != null) {
      return librarySong;
    }
    return LibrarySong(
      id: trackId,
      path: '',
      title: track.title,
      artist: track.artist,
      artists: const [],
      album: '',
      duration: durationSeconds.round(),
      playCount: 0,
      lyricsOffsetMs: 0,
      dateAdded: '',
      favorite: track.favorite,
      thumbnailPath: track.artworkUrl,
    );
  }

  void _ensureResolvedArtwork(LibrarySong? song) {
    if (song == null || song.thumbnailPath.isNotEmpty) {
      return;
    }
    if (_artworkLookupSongId == song.id || _resolvedArtworkSongId == song.id) {
      return;
    }

    _artworkLookupSongId = song.id;
    unawaited(
      ref.read(libraryRepositoryProvider).getSongArtworkSnapshot(song.id).then((
        snapshot,
      ) {
        if (!mounted || _artworkLookupSongId != song.id) {
          return;
        }
        setState(() {
          _resolvedArtworkSongId = song.id;
          _resolvedArtworkPath = snapshot.artworkUrl;
        });
      }),
    );
  }

  String _displayArtworkPath(LibrarySong? song) {
    if (song == null) {
      return '';
    }
    if (song.thumbnailPath.isNotEmpty) {
      return song.thumbnailPath;
    }
    return _resolvedArtworkSongId == song.id ? _resolvedArtworkPath : '';
  }

  void _ensureCoverColor(String artworkPath) {
    if (_coverColorArtworkPath == artworkPath) {
      return;
    }
    _coverColorArtworkPath = artworkPath;
    if (artworkPath.isEmpty) {
      _coverColor = const Color(0xff5b87b6);
      return;
    }
    unawaited(
      extractPlayerArtworkAccentColor(artworkPath).then((color) {
        if (!mounted || _coverColorArtworkPath != artworkPath) {
          return;
        }
        _setCoverColor(color, artworkPath);
      }),
    );
  }

  void _setCoverColor(Color color, String artworkPath) {
    if (_coverColorArtworkPath != artworkPath || _coverColor == color) {
      return;
    }
    setState(() {
      _coverColor = color;
    });
  }

  void _handleMusicDialogSaved(LibrarySong song) {
    if (_resolvedArtworkSongId == song.id || _artworkLookupSongId == song.id) {
      _artworkLookupSongId = null;
      _resolvedArtworkSongId = null;
      _resolvedArtworkPath = '';
      _coverColorArtworkPath = '';
    }
    setState(() {
      _lyricsRefreshRevision += 1;
    });
    notifyLyricsSaved(ref, song.id);
  }

  List<MultiSelectCommandBarPlaylist> _customPlaylists(
    List<LibraryPlaylist> playlists,
  ) {
    return playlists
        .where((playlist) => !playlist.isBuiltIn)
        .map(
          (playlist) => MultiSelectCommandBarPlaylist(
            id: playlist.id,
            name: playlist.name,
            songIds: playlist.songIds,
          ),
        )
        .toList();
  }
}

String primaryImmersiveModeArtist(LibrarySong song, SmPlayerI18n i18n) {
  final artists = artists_model.getSongArtists(song);
  return artists.isEmpty ? i18n.t('common.artistUnknown') : artists.first;
}

String displayImmersiveModeAlbum(LibrarySong song, SmPlayerI18n i18n) {
  return song_display.displayAlbum(song, i18n);
}

bool _sameImmersiveModeSongIds(List<int> left, List<int> right) {
  if (left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index += 1) {
    if (left[index] != right[index]) {
      return false;
    }
  }
  return true;
}

@visibleForTesting
String formatImmersiveModeLyricSeekTime(double seconds) {
  return formatDuration(seconds);
}
