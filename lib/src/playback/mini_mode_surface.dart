import 'dart:async';
import 'dart:math';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smplayer_flutter/src/app/shell_widgets.dart';
import 'package:smplayer_flutter/src/app/smplayer_vector_icons.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/data/library_models.dart';
import 'package:smplayer_flutter/src/library/data/library_repository.dart';
import 'package:smplayer_flutter/src/library/ui/menu_flyout.dart';
import 'package:smplayer_flutter/src/library/ui/default_album_artwork.dart';
import 'package:smplayer_flutter/src/library/ui/song_artwork.dart';
import 'package:smplayer_flutter/src/library/ui/song_display_helpers.dart';
import 'package:smplayer_flutter/src/lyrics/lyric_text_resolver.dart';
import 'package:smplayer_flutter/src/playback/media_control.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_constants.dart';
import 'package:smplayer_flutter/src/platform/desktop_feature_service.dart';
import 'package:smplayer_flutter/src/playback/media_control_model.dart';
import 'package:smplayer_flutter/src/playback/media_control_provider.dart';
import 'package:smplayer_flutter/src/settings/settings_model.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../app/smplayer_glass.dart';
import '../app/window_drag_provider.dart';
import '../platform/desktop_popup_menu.dart';

part 'mini_mode_button.dart';
part 'mini_mode_controls.dart';
part 'mini_mode_icons.dart';
part 'mini_mode_toolbar.dart';

class MiniModeSurface extends ConsumerStatefulWidget {
  const MiniModeSurface({
    super.key,
    required this.state,
    required this.i18n,
    required this.currentSong,
    required this.repository,
    required this.playerLyricsSource,
    required this.lyricsRefreshRevision,
    required this.previousButtonRestartsTrack,
    required this.activePanel,
    required this.onExit,
    required this.onOpenLyrics,
    required this.onOpenQueue,
    required this.onOpenMore,
    required this.onTogglePlayPause,
    required this.onPrevious,
    required this.onForcePrevious,
    required this.onNext,
    required this.onSeek,
    required this.onBeginSeek,
    required this.onEndSeek,
    required this.onToggleFavorite,
    required this.onPlayWithoutTrack,
    required this.onCyclePlaybackMode,
    required this.onToggleShuffle,
    required this.onToggleRepeat,
    required this.onToggleRepeatOne,
    required this.onToggleMute,
    required this.onVolumeChange,
    required this.onOpenVoiceAssistant,
    required this.onWindowDragStart,
    required this.onWindowDragEnd,
  });

  final MediaControlState state;
  final SmPlayerI18n i18n;
  final LibrarySong? currentSong;
  final LibraryRepository repository;
  final LyricsRequestMode playerLyricsSource;
  final int lyricsRefreshRevision;
  final bool previousButtonRestartsTrack;
  final MiniModePanel? activePanel;
  final VoidCallback onExit;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenQueue;
  final Future<void> Function(BuildContext) onOpenMore;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onPrevious;
  final VoidCallback onForcePrevious;
  final VoidCallback onNext;
  final ValueChanged<double> onSeek;
  final VoidCallback onBeginSeek;
  final VoidCallback onEndSeek;
  final VoidCallback onToggleFavorite;
  final VoidCallback onPlayWithoutTrack;
  final VoidCallback onCyclePlaybackMode;
  final VoidCallback onToggleShuffle;
  final VoidCallback onToggleRepeat;
  final VoidCallback onToggleRepeatOne;
  final VoidCallback onToggleMute;
  final ValueChanged<int> onVolumeChange;
  final Future<void> Function()? onOpenVoiceAssistant;
  final VoidCallback? onWindowDragStart;
  final VoidCallback? onWindowDragEnd;

  @override
  ConsumerState<MiniModeSurface> createState() => _MiniModeSurfaceState();
}

class _MiniModeSurfaceState extends ConsumerState<MiniModeSurface> {
  static const _macToolbarWidth = 102.0;
  static const _macToolbarHeight = 32.0;
  static const _toolbarInset = 8.0;
  static const _animationDuration = Duration(milliseconds: 180);

  final _isMacOS = defaultTargetPlatform == TargetPlatform.macOS;
  double _macToolbarTop = 0;
  Timer? _controlsHideTimer;
  var _controlsVisible = false;
  var _volumeOpen = false;
  var _voiceAssistantOpen = false;
  var _moreOpen = false;
  var _isProgressSeeking = false;
  var _draftProgressSeconds = 0.0;
  LyricsSnapshot? _lyrics;
  int? _loadingLyricsSongId;

  @override
  void initState() {
    super.initState();
    _loadLyricsForSong();
    if (_isMacOS) unawaited(_attachMacToolbar());
  }

  Future<void> _attachMacToolbar() async {
    final center = await attachMacosMiniToolbar(
      width: _macToolbarWidth,
      height: _macToolbarHeight,
      right: _toolbarInset,
    );
    if (!mounted) return;
    setState(() => _macToolbarTop = max(0.0, center - _macToolbarHeight / 2));
    await setMacosMiniToolbarVisible(_controlsVisible);
  }

  @override
  void didUpdateWidget(covariant MiniModeSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentSong?.id != widget.currentSong?.id ||
        oldWidget.playerLyricsSource != widget.playerLyricsSource ||
        oldWidget.lyricsRefreshRevision != widget.lyricsRefreshRevision) {
      _lyrics = null;
      _loadLyricsForSong();
    }
  }

  @override
  void dispose() {
    _controlsHideTimer?.cancel();
    if (_isMacOS) unawaited(detachMacosMiniToolbar());
    super.dispose();
  }

  void _showControls([PointerEvent? _]) {
    _controlsHideTimer?.cancel();
    if (!_controlsVisible) {
      setState(() {
        _controlsVisible = true;
      });
      if (_isMacOS) unawaited(setMacosMiniToolbarVisible(true));
    }
  }

  void _scheduleControlsHide([PointerEvent? _]) {
    _controlsHideTimer?.cancel();
    if (_voiceAssistantOpen || _moreOpen || widget.activePanel != null) return;
    _controlsHideTimer = Timer(playerControlsHideDelay, () {
      if (!mounted) {
        return;
      }
      setState(() {
        _controlsVisible = false;
        _volumeOpen = false;
      });
      if (_isMacOS) unawaited(setMacosMiniToolbarVisible(false));
    });
  }

  void _openTopAction(VoidCallback open) {
    _showControls();
    if (_volumeOpen) setState(() => _volumeOpen = false);
    open();
  }

  Future<void> _openMore(BuildContext anchor) async {
    if (_moreOpen) return;
    _showControls();
    setState(() {
      _volumeOpen = false;
      _moreOpen = true;
    });
    try {
      await widget.onOpenMore(anchor);
    } finally {
      if (mounted) {
        setState(() => _moreOpen = false);
        _scheduleControlsHide();
      }
    }
  }

  Widget _visibleControls(Widget child, {Key? key}) {
    return IgnorePointer(
      ignoring: !_controlsVisible,
      child: AnimatedOpacity(
        key: key,
        opacity: _controlsVisible ? 1 : 0,
        duration: _animationDuration,
        curve: Curves.ease,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final windows = defaultTargetPlatform == TargetPlatform.windows;
    final windowControls =
        windows ? ref.watch(smPlayerWindowControlsProvider) : null;
    final playbackProgress = ref.watch(
      mediaControlControllerProvider.select(
        (controller) => (
          progressSeconds: controller.state.progressSeconds,
          durationSeconds: controller.state.durationSeconds,
        ),
      ),
    );
    final i18n = widget.i18n;
    final currentSong = widget.currentSong;
    final artworkPath = currentSong?.thumbnailPath ?? state.track.artworkUrl;
    final songTitle = currentSong?.title ?? state.track.title;
    final title =
        songTitle.isEmpty ? i18n.t('nowPlaying.noActiveTrack') : songTitle;
    final artist =
        currentSong != null
            ? displayArtists(currentSong, i18n)
            : state.track.artist.isEmpty
            ? i18n.t('common.artistUnknown')
            : state.track.artist;
    final effectiveDuration =
        playbackProgress.durationSeconds > 0
            ? playbackProgress.durationSeconds
            : currentSong?.duration.toDouble() ?? 0;
    final duration = effectiveDuration <= 0 ? 1.0 : effectiveDuration;
    final displayProgressSeconds =
        _isProgressSeeking
            ? _draftProgressSeconds
            : playbackProgress.progressSeconds;
    final progress = displayProgressSeconds.clamp(0, duration).toDouble();
    final lyricLine = resolvePlayerLyricLine(
      lyrics: _lyrics,
      song: currentSong,
      progressSeconds: playbackProgress.progressSeconds,
      durationSeconds: effectiveDuration,
    );
    final emptyTrack = state.track.id == null;
    final transportDisabled = state.disabled || emptyTrack;
    final playButtonDisabled = emptyTrack ? false : state.disabled;
    final playButtonTooltip =
        state.isPlaying ? i18n.t('player.pause') : i18n.t('player.play');
    final playbackModeTooltip =
        '${i18n.t('player.playbackMode')}: ${_miniModePlaybackModeName(i18n, state.mode)}';

    return MouseRegion(
      onEnter: _showControls,
      onHover: _showControls,
      onExit: _scheduleControlsHide,
      child: Focus(
        onFocusChange: (focused) {
          if (focused) {
            _showControls();
          }
        },
        child: ColoredBox(
          color: const Color(0xff050607),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _MiniModeArtwork(path: artworkPath),
              AnimatedContainer(
                duration: _animationDuration,
                curve: Curves.ease,
                color: Colors.black.withValues(
                  alpha: _controlsVisible ? 0.75 : 0,
                ),
              ),
              Positioned(
                top: 0,
                right:
                    _isMacOS && _controlsVisible
                        ? _toolbarInset + _macToolbarWidth
                        : 0,
                left: 0,
                height: 32,
                child: ShellWindowDragRegion(
                  onWindowDragStart: widget.onWindowDragStart,
                  onWindowDragEnd: widget.onWindowDragEnd,
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned(
                top: _isMacOS ? _macToolbarTop : 7,
                left: windows ? _toolbarInset : null,
                right: windows ? null : _toolbarInset,
                child: _visibleControls(
                  _MiniModeToolbar(
                    i18n: i18n,
                    activePanel: widget.activePanel,
                    onLyrics: () => _openTopAction(widget.onOpenLyrics),
                    onQueue: () => _openTopAction(widget.onOpenQueue),
                    buttonHeight: _isMacOS ? _macToolbarHeight - 6 : 32,
                    onExit: widget.onExit,
                  ),
                ),
              ),
              if (windowControls != null)
                Positioned(
                  top: 0,
                  right: 0,
                  width: WindowsAppTitleBar.controlsWidth,
                  height: 32,
                  child: _visibleControls(
                    WindowsAppTitleBar(
                      isMaximized: windowControls.isMaximized,
                      light: true,
                      showDragRegion: false,
                      onWindowDragStart: null,
                      onWindowDragEnd: null,
                      onTitlebarTap: null,
                      onMinimize: windowControls.onMinimize,
                      onToggleMaximize: windowControls.onToggleMaximize,
                      onClose: windowControls.onClose,
                    ),
                  ),
                ),
              Center(
                child: _visibleControls(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _MiniModeButton(
                        key: const ValueKey('MiniMode.PreviousButton'),
                        tooltip:
                            widget.previousButtonRestartsTrack
                                ? i18n.t(
                                  'player.restartCurrentTrackHoldPrevious',
                                )
                                : i18n.t('player.previous'),
                        icon: _MiniModeIconName.previous,
                        disabled: transportDisabled,
                        onPressed: widget.onPrevious,
                        size: 40,
                        padding: 9,
                      ),
                      const SizedBox(width: 10),
                      _MiniModeButton(
                        key: const ValueKey('MiniMode.PlayPauseButton'),
                        primary: true,
                        tooltip: playButtonTooltip,
                        icon:
                            state.isPlaying
                                ? _MiniModeIconName.pause
                                : _MiniModeIconName.play,
                        loading: state.track.isLoading,
                        disabled: playButtonDisabled,
                        onPressed: () {
                          if (emptyTrack) {
                            widget.onPlayWithoutTrack();
                            return;
                          }
                          widget.onTogglePlayPause();
                        },
                        size: 48,
                        padding: 12,
                      ),
                      const SizedBox(width: 10),
                      _MiniModeButton(
                        key: const ValueKey('MiniMode.NextButton'),
                        tooltip: i18n.t('player.next'),
                        icon: _MiniModeIconName.next,
                        disabled: transportDisabled,
                        onPressed: widget.onNext,
                        size: 40,
                        padding: 9,
                      ),
                    ],
                  ),
                ),
              ),
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final copyHidden = constraints.maxHeight <= 249;
                    final showControlLyrics = constraints.maxHeight >= 361;
                    final copyCenter =
                        (constraints.maxHeight / 2 +
                            24 +
                            constraints.maxHeight -
                            52) /
                        2;
                    return Stack(
                      children: [
                        if (!copyHidden)
                          Positioned(
                            top: copyCenter,
                            right: 16,
                            left: 16,
                            child: AnimatedSlide(
                              duration: _animationDuration,
                              curve: Curves.ease,
                              offset:
                                  _controlsVisible
                                      ? Offset.zero
                                      : const Offset(0, 0.18),
                              child: Transform.translate(
                                offset: const Offset(0, -27),
                                child: _visibleControls(
                                  _MiniModeTrackCopy(
                                    title: title,
                                    artist: artist,
                                    lyricLine:
                                        showControlLyrics ? lyricLine : null,
                                  ),
                                  key: const ValueKey(
                                    'MiniMode.TrackCopyOpacity',
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (lyricLine != null)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            left: 0,
                            height: 58,
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                opacity: _controlsVisible ? 0 : 1,
                                duration: _animationDuration,
                                curve: Curves.ease,
                                child: _MiniModeLyricsStrip(
                                  lyricLine: lyricLine,
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              Positioned(
                right: 10,
                bottom: 0,
                left: 10,
                child: IgnorePointer(
                  ignoring: !_controlsVisible,
                  child: AnimatedOpacity(
                    opacity: _controlsVisible ? 1 : 0,
                    duration: _animationDuration,
                    curve: Curves.ease,
                    child: SizedBox(
                      height: 220,
                      child: AnimatedSlide(
                        duration: _animationDuration,
                        curve: Curves.ease,
                        offset:
                            _controlsVisible
                                ? Offset.zero
                                : const Offset(0, 0.3),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            if (_volumeOpen)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 50,
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    final gaps =
                                        2 +
                                        (currentSong != null ? 1 : 0) +
                                        (widget.onOpenVoiceAssistant != null
                                            ? 1
                                            : 0);
                                    final buttonSpacing =
                                        (constraints.maxWidth - 34) / gaps;
                                    return Padding(
                                      padding: EdgeInsets.only(
                                        right: buttonSpacing - 4,
                                      ),
                                      child: Align(
                                        alignment: Alignment.centerRight,
                                        child: _MiniModeVolumePopover(
                                          value: clampVolumeValue(state.volume),
                                          disabled: state.disabled,
                                          onChange: widget.onVolumeChange,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            Positioned(
                              right: 0,
                              bottom: 18,
                              left: 0,
                              height: 34,
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Builder(
                                    builder: (modeButtonContext) {
                                      return _MiniModeButton(
                                        key: const ValueKey(
                                          'MiniMode.PlaybackModeButton',
                                        ),
                                        tooltip: playbackModeTooltip,
                                        icon: _miniModePlaybackModeIcon(
                                          state.mode,
                                        ),
                                        disabled: false,
                                        onPressed: () {
                                          setState(() {
                                            _volumeOpen = false;
                                          });
                                          widget.onCyclePlaybackMode();
                                        },
                                        onLongPress: () {
                                          setState(() {
                                            _volumeOpen = false;
                                            _controlsVisible = true;
                                          });
                                          _showMiniModePlaybackModeMenu(
                                            modeButtonContext,
                                            i18n: i18n,
                                            mode: state.mode,
                                            onToggleShuffle:
                                                widget.onToggleShuffle,
                                            onToggleRepeat:
                                                widget.onToggleRepeat,
                                            onToggleRepeatOne:
                                                widget.onToggleRepeatOne,
                                          );
                                        },
                                        size: 34,
                                        padding: 8,
                                      );
                                    },
                                  ),
                                  if (currentSong != null)
                                    _MiniModeButton(
                                      key: const ValueKey(
                                        'MiniMode.FavoriteButton',
                                      ),
                                      tooltip:
                                          state.track.favorite
                                              ? i18n.t('player.unlike')
                                              : i18n.t('player.like'),
                                      icon:
                                          state.track.favorite
                                              ? _MiniModeIconName.heartFilled
                                              : _MiniModeIconName.heart,
                                      disabled: state.disabled,
                                      favorite: state.track.favorite,
                                      onPressed: widget.onToggleFavorite,
                                      size: 34,
                                      padding: 8,
                                    ),
                                  if (widget.onOpenVoiceAssistant != null)
                                    _MiniModeButton(
                                      key: const ValueKey(
                                        'MiniMode.VoiceAssistantButton',
                                      ),
                                      tooltip: i18n.t('player.voiceAssistant'),
                                      icon: _MiniModeIconName.voice,
                                      disabled: false,
                                      active: _voiceAssistantOpen,
                                      onPressed: () async {
                                        setState(() {
                                          _volumeOpen = false;
                                          _voiceAssistantOpen = true;
                                        });
                                        _showControls();
                                        try {
                                          await widget.onOpenVoiceAssistant!();
                                        } finally {
                                          if (mounted) {
                                            setState(
                                              () => _voiceAssistantOpen = false,
                                            );
                                            _scheduleControlsHide();
                                          }
                                        }
                                      },
                                      size: 34,
                                      padding: 8,
                                    ),
                                  _MiniModeButton(
                                    key: const ValueKey(
                                      'MiniMode.VolumeButton',
                                    ),
                                    tooltip: i18n.t('player.volume'),
                                    icon: _miniModeVolumeIcon(
                                      state.volume,
                                      state.isMuted,
                                    ),
                                    disabled: state.disabled,
                                    active: _volumeOpen,
                                    onPressed: () {
                                      setState(() {
                                        _volumeOpen = !_volumeOpen;
                                        _controlsVisible = true;
                                      });
                                    },
                                    size: 34,
                                    padding: 8,
                                  ),
                                  Builder(
                                    builder:
                                        (anchor) => _MiniModeButton(
                                          key: const ValueKey(
                                            'MiniMode.MoreButton',
                                          ),
                                          tooltip: i18n.t('player.more'),
                                          icon: _MiniModeIconName.more,
                                          disabled: false,
                                          active: _moreOpen,
                                          onPressed: () => _openMore(anchor),
                                          size: 34,
                                          padding: 8,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              left: 0,
                              height: 18,
                              child: _MiniModeProgressSlider(
                                value: progress,
                                max: duration,
                                disabled:
                                    transportDisabled || effectiveDuration <= 0,
                                onBeginSeek: () {
                                  setState(() {
                                    _isProgressSeeking = true;
                                    _draftProgressSeconds = progress;
                                    _controlsVisible = true;
                                  });
                                  widget.onBeginSeek();
                                },
                                onChanged: (value) {
                                  setState(() {
                                    _draftProgressSeconds = value;
                                  });
                                },
                                onEndSeek: (value) {
                                  widget.onSeek(value);
                                  widget.onEndSeek();
                                  setState(() {
                                    _isProgressSeeking = false;
                                  });
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadLyricsForSong() async {
    final song = widget.currentSong;
    if (song == null) {
      _loadingLyricsSongId = null;
      return;
    }

    final songId = song.id;
    _loadingLyricsSongId = songId;
    final lyrics = await widget.repository.getSongLyrics(
      songId,
      mode: widget.playerLyricsSource,
    );
    if (!mounted || _loadingLyricsSongId != songId) {
      return;
    }
    setState(() {
      _lyrics = lyrics;
    });
  }
}
