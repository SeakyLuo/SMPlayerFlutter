part of 'media_control.dart';

class _CompactMediaControlLayout extends StatelessWidget {
  const _CompactMediaControlLayout({
    this.leading,
    this.pressOnlyButtonSurface = false,
    this.onMoreClick,
    required this.mobileBottomBar,
    required this.narrow,
    required this.track,
    required this.disabled,
    required this.isPlaying,
    required this.volume,
    required this.isMuted,
    required this.mode,
    required this.progressSeconds,
    required this.durationSeconds,
    required this.previousButtonRestartsTrack,
    required this.onTogglePlayPause,
    this.playButtonDisabled,
    this.playButtonTooltip,
    this.onPlayButtonPressed,
    required this.onPrevious,
    this.onForcePrevious,
    required this.onNext,
    required this.onSeek,
    required this.onBeginSeek,
    required this.onEndSeek,
    required this.onVolumeChange,
    required this.onToggleMute,
    required this.onToggleShuffle,
    required this.onToggleRepeat,
    required this.onToggleRepeatOne,
    required this.onToggleFavorite,
    required this.desktopLyricsEnabled,
    this.onToggleDesktopLyrics,
    required this.onQuickPlay,
    required this.onOpenNowPlaying,
    this.onOpenQueue,
    this.onToggleWindowFullScreen,
    required this.isWindowFullScreen,
    this.onEnterMiniMode,
    this.onOpenVoiceAssistant,
    this.playbackNoticeKey,
    this.currentLyricsLine,
    this.currentSong,
    this.nowPlayingSongIds = const [],
    this.randomPlaySubmenu,
    this.loadRandomPlaySubmenu,
    this.randomPlayDisabled = false,
    this.onPlayArtist,
    this.onPlayAlbum,
    this.onArtworkError,
    this.playlists = const [],
    this.preferenceLevel,
    this.onResolvePreferenceLevel,
    this.onAddToNowPlaying,
    this.onCreatePlaylist,
    this.onAddToPlaylist,
    this.onUndoPreference,
    this.onSetPreference,
    required this.onSeeArtist,
    required this.onSeeAlbum,
    required this.onSeeMusicInfo,
    required this.onSeeLyrics,
    required this.onSeeAlbumArt,
    required this.onSeeLocal,
    this.onLocateLocal,
  });

  final Widget? leading;
  final bool pressOnlyButtonSurface;
  final ValueChanged<BuildContext>? onMoreClick;
  final bool mobileBottomBar;
  final bool narrow;
  final MediaControlTrack track;
  final bool disabled;
  final bool isPlaying;
  final int volume;
  final bool isMuted;
  final PlaybackMode mode;
  final double progressSeconds;
  final double durationSeconds;
  final bool previousButtonRestartsTrack;
  final bool? playButtonDisabled;
  final String? playButtonTooltip;
  final VoidCallback onTogglePlayPause;
  final VoidCallback? onPlayButtonPressed;
  final VoidCallback onPrevious;
  final VoidCallback? onForcePrevious;
  final VoidCallback onNext;
  final ValueChanged<double> onSeek;
  final VoidCallback onBeginSeek;
  final VoidCallback onEndSeek;
  final ValueChanged<int> onVolumeChange;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleShuffle;
  final VoidCallback onToggleRepeat;
  final VoidCallback onToggleRepeatOne;
  final VoidCallback onToggleFavorite;
  final bool desktopLyricsEnabled;
  final VoidCallback? onToggleDesktopLyrics;
  final VoidCallback onQuickPlay;
  final VoidCallback onOpenNowPlaying;
  final VoidCallback? onOpenQueue;
  final VoidCallback? onToggleWindowFullScreen;
  final bool isWindowFullScreen;
  final VoidCallback? onEnterMiniMode;
  final VoidCallback? onOpenVoiceAssistant;
  final String? playbackNoticeKey;
  final String? currentLyricsLine;
  final LibrarySong? currentSong;
  final List<int> nowPlayingSongIds;
  final List<MenuFlyoutItem>? randomPlaySubmenu;
  final Future<List<MenuFlyoutItem>> Function(BuildContext)?
  loadRandomPlaySubmenu;
  final bool randomPlayDisabled;
  final VoidCallback? onPlayArtist;
  final VoidCallback? onPlayAlbum;
  final VoidCallback? onArtworkError;
  final List<LibraryPlaylist> playlists;
  final String? preferenceLevel;
  final FutureOr<String?> Function()? onResolvePreferenceLevel;
  final VoidCallback? onAddToNowPlaying;
  final ValueChanged<String>? onCreatePlaylist;
  final ValueChanged<int>? onAddToPlaylist;
  final FutureOr<void> Function()? onUndoPreference;
  final FutureOr<void> Function(String)? onSetPreference;
  final VoidCallback onSeeArtist;
  final VoidCallback onSeeAlbum;
  final VoidCallback onSeeMusicInfo;
  final VoidCallback onSeeLyrics;
  final VoidCallback onSeeAlbumArt;
  final VoidCallback onSeeLocal;
  final VoidCallback? onLocateLocal;

  @override
  Widget build(BuildContext context) {
    final i18n = _mediaControlI18n(context);
    const mobileButtonSize = 36.0;
    const mobileButtonPadding = 7.0;
    final primarySize =
        mobileBottomBar ? mobileButtonSize : (narrow ? 48.0 : 52.0);
    final primaryPadding =
        mobileBottomBar ? mobileButtonPadding : (narrow ? 12.0 : 13.0);
    final primaryIconSize = primarySize - primaryPadding * 2;
    final utilityButtonCount = 2 + (onOpenVoiceAssistant == null ? 0 : 1);
    final compactUtility = narrow || utilityButtonCount >= 3;
    final utilitySize =
        mobileBottomBar ? mobileButtonSize : (compactUtility ? 34.0 : 36.0);
    final utilityPadding =
        mobileBottomBar ? mobileButtonPadding : (compactUtility ? 5.0 : 6.0);
    final utilityIconSize = utilitySize - utilityPadding * 2;
    final utilityGap = mobileBottomBar ? 8.0 : 6.0;
    const utilityControlOuterSlack = 4.0;
    final resolvedPlayButtonDisabled = playButtonDisabled ?? disabled;
    final playButtonTitle =
        playButtonTooltip ??
        (isPlaying ? i18n.t('player.pause') : i18n.t('player.play'));
    final previousTitle =
        previousButtonRestartsTrack
            ? i18n.t('player.restartCurrentTrackHoldPrevious')
            : i18n.t('player.previous');

    final playButton = _PlayerIconButton(
      key: const ValueKey('MediaControl.PlayPauseButton'),
      tooltip: playButtonTitle,
      icon: isPlaying ? _pauseIcon : _playIcon,
      primary: true,
      buttonSize: primarySize,
      padding: primaryPadding,
      iconSize: primaryIconSize,
      loading: track.isLoading,
      disabled: resolvedPlayButtonDisabled,
      onPressed: onPlayButtonPressed ?? onTogglePlayPause,
    );

    final previousButton = _PlayerIconButton(
      key: const ValueKey('MediaControl.PreviousButton'),
      tooltip: previousTitle,
      longPressTooltip: i18n.t('player.forcePrevious'),
      icon: _previousIcon,
      buttonSize: 36,
      padding: 6,
      iconSize: 21,
      disabled: disabled,
      showDisabledSurface: false,
      onPressed: onPrevious,
      onLongPress: previousButtonRestartsTrack ? onForcePrevious : null,
    );
    final nextButton = _PlayerIconButton(
      key: const ValueKey('MediaControl.NextButton'),
      tooltip: i18n.t('player.next'),
      icon: _nextIcon,
      buttonSize: 36,
      padding: 6,
      iconSize: 21,
      disabled: disabled,
      showDisabledSurface: false,
      onPressed: onNext,
    );
    final transportControls = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        previousButton,
        const SizedBox(width: 16),
        playButton,
        const SizedBox(width: 16),
        nextButton,
      ],
    );

    final openQueue = onOpenQueue;
    final utilityButtons = <Widget>[
      if (openQueue != null)
        _PlayerIconButton(
          key: const ValueKey('MediaControl.QueueButton'),
          tooltip: i18n.t('common.nowPlaying'),
          icon: nowPlayingQueueIcon,
          disabled: false,
          buttonSize: utilitySize,
          padding: utilityPadding,
          iconSize: utilityIconSize,
          showSecondarySurface: mobileBottomBar,
          pressOnlySurface: pressOnlyButtonSurface,
          onPressed: openQueue,
        )
      else
        Builder(
          builder: (modeButtonContext) {
            return _PlayerIconButton(
              key: const ValueKey('MediaControl.CompactModeButton'),
              tooltip:
                  '${i18n.t('player.playbackMode')}: ${_playbackModeName(i18n, mode)}',
              icon: _playbackModeIcon(mode),
              disabled: false,
              buttonSize: utilitySize,
              padding: utilityPadding,
              iconSize: utilityIconSize,
              centerListIcon: mobileBottomBar,
              showSecondarySurface: mobileBottomBar,
              pressOnlySurface: pressOnlyButtonSurface,
              showLongPressProgress: false,
              holdDuration: const Duration(milliseconds: 520),
              onPressed: () {
                _cyclePlaybackMode(
                  mode: mode,
                  onToggleShuffle: onToggleShuffle,
                  onToggleRepeat: onToggleRepeat,
                  onToggleRepeatOne: onToggleRepeatOne,
                );
              },
              onLongPress: () {
                _showPlaybackModeMenu(
                  modeButtonContext,
                  i18n: i18n,
                  mode: mode,
                  onToggleShuffle: onToggleShuffle,
                  onToggleRepeat: onToggleRepeat,
                  onToggleRepeatOne: onToggleRepeatOne,
                );
              },
              onSecondaryTap: () {
                _showPlaybackModeMenu(
                  modeButtonContext,
                  i18n: i18n,
                  mode: mode,
                  onToggleShuffle: onToggleShuffle,
                  onToggleRepeat: onToggleRepeat,
                  onToggleRepeatOne: onToggleRepeatOne,
                );
              },
            );
          },
        ),
      if (onOpenVoiceAssistant != null)
        _PlayerIconButton(
          tooltip: i18n.t('player.voiceAssistant'),
          icon: _voiceIcon,
          showSecondarySurface: mobileBottomBar,
          pressOnlySurface: pressOnlyButtonSurface,
          buttonSize: utilitySize,
          padding: utilityPadding,
          iconSize: utilityIconSize,
          disabled: false,
          onPressed: onOpenVoiceAssistant!,
        ),
      Builder(
        builder: (moreButtonContext) {
          return _PlayerIconButton(
            key: const ValueKey('MediaControl.MoreButton'),
            tooltip: i18n.t('player.more'),
            icon: _moreIcon,
            showSecondarySurface: mobileBottomBar,
            pressOnlySurface: pressOnlyButtonSurface,
            disabled: false,
            buttonSize: utilitySize,
            padding: utilityPadding,
            iconSize: utilityIconSize,
            onPressed: () {
              if (onMoreClick case final callback?) {
                callback(moreButtonContext);
                return;
              }
              _showCompactMoreMenu(
                moreButtonContext,
                i18n: i18n,
                isMuted: isMuted,
                volumeValue: volume,
                playbackModeItem:
                    openQueue != null
                        ? MenuFlyoutItem(
                          key: 'player-playback-mode',
                          text:
                              '${i18n.t('player.playbackMode')}: ${_playbackModeName(i18n, mode)}',
                          icon: _playbackModeIcon(mode),
                          submenu: buildPlaybackModeMenuFlyoutItems(
                            i18n: i18n,
                            mode: mode,
                            onToggleShuffle: onToggleShuffle,
                            onToggleRepeat: onToggleRepeat,
                            onToggleRepeatOne: onToggleRepeatOne,
                          ),
                        )
                        : null,
                desktopLyricsEnabled: desktopLyricsEnabled,
                onToggleDesktopLyrics: onToggleDesktopLyrics,
                onQuickPlay: onQuickPlay,
                randomPlaySubmenu: randomPlaySubmenu,
                loadRandomPlaySubmenu: loadRandomPlaySubmenu,
                randomPlayDisabled: randomPlayDisabled,
                onPlayArtist: onPlayArtist,
                onPlayAlbum: onPlayAlbum,
                onToggleMute: onToggleMute,
                onToggleWindowFullScreen: onToggleWindowFullScreen,
                isWindowFullScreen: isWindowFullScreen,
                onEnterMiniMode: onEnterMiniMode,
                currentSong: currentSong,
                nowPlayingSongIds: nowPlayingSongIds,
                playlists: playlists,
                preferenceLevel: preferenceLevel,
                onResolvePreferenceLevel: onResolvePreferenceLevel,
                onAddToNowPlaying: onAddToNowPlaying,
                onCreatePlaylist: onCreatePlaylist,
                onAddToPlaylist: onAddToPlaylist,
                onUndoPreference: onUndoPreference,
                onSetPreference: onSetPreference,
                onSeeArtist: onSeeArtist,
                onSeeAlbum: onSeeAlbum,
                onSeeMusicInfo: onSeeMusicInfo,
                onSeeLyrics: onSeeLyrics,
                onSeeAlbumArt: onSeeAlbumArt,
                onLocateLocal: onLocateLocal,
                onSeeLocal: onSeeLocal,
              );
            },
          );
        },
      ),
    ];

    Widget trackInfo({required bool showTrackCopy}) =>
        leading ??
        MediaControlTrackInfo(
          track: track,
          artworkPath: resolvePlayerArtworkPath(track, currentSong),
          currentLyricsLine: currentLyricsLine,
          onArtworkError: onArtworkError,
          disabled: track.id == null,
          compact: true,
          showTrackCopy: showTrackCopy,
          onPressed: onOpenNowPlaying,
        );

    final progress = _CompactMediaProgressRow(
      mobileBottomBar: mobileBottomBar,
      isLoading: track.isLoading,
      disabled: disabled,
      progressSeconds: progressSeconds,
      durationSeconds: durationSeconds,
      onSeek: onSeek,
      onBeginSeek: onBeginSeek,
      onEndSeek: onEndSeek,
    );
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (mobileBottomBar) {
                return Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: trackInfo(showTrackCopy: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: utilityGap,
                      children: [playButton, ...utilityButtons],
                    ),
                  ],
                );
              }

              final utilityWidth =
                  utilitySize * utilityButtonCount +
                  utilityGap * (utilityButtonCount - 1) +
                  utilityControlOuterSlack;
              final transportWidth = narrow ? 160.0 : 192.0;
              final transportOpticalOffset = narrow ? 6.0 : 10.0;
              final layoutWidth = max(
                constraints.maxWidth,
                transportWidth + 2 * (utilityWidth + transportOpticalOffset),
              );
              final leadingWidth = max(
                0.0,
                (layoutWidth - transportWidth) / 2 + transportOpticalOffset,
              );

              return FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: layoutWidth,
                  height: constraints.maxHeight,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
                        child: Transform.translate(
                          offset: Offset(transportOpticalOffset, 0),
                          child: SizedBox(
                            width: transportWidth,
                            child: transportControls,
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: leadingWidth,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: trackInfo(
                              showTrackCopy: mediaControlShowsTrackCopy(
                                leadingWidth,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: SizedBox(
                          width: utilityWidth,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            spacing: utilityGap,
                            children: utilityButtons,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: EdgeInsets.only(right: pressOnlyButtonSurface ? 14 : 0),
          child: progress,
        ),
      ],
    );
  }

  Future<void> _showCompactMoreMenu(
    BuildContext context, {
    required SmPlayerI18n i18n,
    required bool isMuted,
    required int volumeValue,
    MenuFlyoutItem? playbackModeItem,
    required bool desktopLyricsEnabled,
    VoidCallback? onToggleDesktopLyrics,
    required VoidCallback onQuickPlay,
    List<MenuFlyoutItem>? randomPlaySubmenu,
    Future<List<MenuFlyoutItem>> Function(BuildContext)? loadRandomPlaySubmenu,
    required bool randomPlayDisabled,
    VoidCallback? onPlayArtist,
    VoidCallback? onPlayAlbum,
    required VoidCallback onToggleMute,
    VoidCallback? onToggleWindowFullScreen,
    required bool isWindowFullScreen,
    VoidCallback? onEnterMiniMode,
    LibrarySong? currentSong,
    List<int> nowPlayingSongIds = const [],
    List<LibraryPlaylist> playlists = const [],
    String? preferenceLevel,
    FutureOr<String?> Function()? onResolvePreferenceLevel,
    VoidCallback? onAddToNowPlaying,
    ValueChanged<String>? onCreatePlaylist,
    ValueChanged<int>? onAddToPlaylist,
    FutureOr<void> Function()? onUndoPreference,
    FutureOr<void> Function(String)? onSetPreference,
    required VoidCallback onSeeArtist,
    required VoidCallback onSeeAlbum,
    required VoidCallback onSeeMusicInfo,
    required VoidCallback onSeeLyrics,
    required VoidCallback onSeeAlbumArt,
    required VoidCallback onSeeLocal,
    VoidCallback? onLocateLocal,
  }) async {
    await showMediaControlMoreMenu(
      context: context,
      i18n: i18n,
      isMuted: isMuted,
      volumeValue: volumeValue,
      playbackModeItem: playbackModeItem,
      desktopLyricsEnabled: desktopLyricsEnabled,
      onToggleDesktopLyrics: onToggleDesktopLyrics,
      onQuickPlay: onQuickPlay,
      alwaysShowQuickPlay: true,
      randomPlaySubmenu: randomPlaySubmenu,
      loadRandomPlaySubmenu: loadRandomPlaySubmenu,
      randomPlayDisabled: randomPlayDisabled,
      onVolumeChange: onVolumeChange,
      onToggleMute: onToggleMute,
      onToggleFavorite: onToggleFavorite,
      onToggleWindowFullScreen: onToggleWindowFullScreen,
      isWindowFullScreen: isWindowFullScreen,
      onEnterMiniMode: onEnterMiniMode,
      isCompact: true,
      currentSong: currentSong,
      nowPlayingSongIds: nowPlayingSongIds,
      playlists: playlists,
      preferenceLevel: preferenceLevel,
      onResolvePreferenceLevel: onResolvePreferenceLevel,
      onAddToNowPlaying: onAddToNowPlaying,
      onCreatePlaylist: onCreatePlaylist,
      onAddToPlaylist: onAddToPlaylist,
      onUndoPreference: onUndoPreference,
      onSetPreference: onSetPreference,
      onPlayArtist: onPlayArtist,
      onPlayAlbum: onPlayAlbum,
      onSeeArtist: onSeeArtist,
      onSeeAlbum: onSeeAlbum,
      onSeeMusicInfo: onSeeMusicInfo,
      onSeeLyrics: onSeeLyrics,
      onSeeAlbumArt: onSeeAlbumArt,
      onLocateLocal: onLocateLocal,
      onSeeLocal: onSeeLocal,
    );
  }
}

void _showPlaybackModeMenu(
  BuildContext context, {
  required SmPlayerI18n i18n,
  required PlaybackMode mode,
  required VoidCallback onToggleShuffle,
  required VoidCallback onToggleRepeat,
  required VoidCallback onToggleRepeatOne,
}) {
  showMenuFlyout(
    context,
    anchorPlacement: MenuFlyoutAnchorPlacement.above,
    avoidPlayerBar: false,
    items: buildPlaybackModeMenuFlyoutItems(
      i18n: i18n,
      mode: mode,
      onToggleShuffle: onToggleShuffle,
      onToggleRepeat: onToggleRepeat,
      onToggleRepeatOne: onToggleRepeatOne,
    ),
  );
}

class _CompactMediaProgressRow extends StatefulWidget {
  const _CompactMediaProgressRow({
    required this.mobileBottomBar,
    required this.isLoading,
    required this.disabled,
    required this.progressSeconds,
    required this.durationSeconds,
    required this.onSeek,
    required this.onBeginSeek,
    required this.onEndSeek,
  });

  final bool mobileBottomBar;
  final bool isLoading;
  final bool disabled;
  final double progressSeconds;
  final double durationSeconds;
  final ValueChanged<double> onSeek;
  final VoidCallback onBeginSeek;
  final VoidCallback onEndSeek;

  @override
  State<_CompactMediaProgressRow> createState() =>
      _CompactMediaProgressRowState();
}

class _CompactMediaProgressRowState extends State<_CompactMediaProgressRow> {
  var _isProgressSeeking = false;
  var _draftProgressSeconds = 0.0;

  @override
  Widget build(BuildContext context) {
    final progressMax =
        widget.durationSeconds > 0 ? widget.durationSeconds : 0.0;
    final textMuted = MediaControlColors.textMutedFor(context);
    final sliderColors = MediaControlSliderColors.forBrightness(
      Theme.of(context).brightness,
    );
    final displayProgressSeconds =
        _isProgressSeeking ? _draftProgressSeconds : widget.progressSeconds;
    final progressValue =
        widget.disabled || progressMax <= 0
            ? 0.0
            : displayProgressSeconds.clamp(0, progressMax).toDouble();

    final rowHeight = widget.mobileBottomBar ? 24.0 : 28.0;
    final timeStyle = TextStyle(
      fontSize: widget.mobileBottomBar ? 11 : 12,
      color: textMuted,
    );
    return SizedBox(
      height: rowHeight,
      child: Row(
        children: [
          SizedBox(
            width: 42,
            child: Text(formatDuration(progressValue), style: timeStyle),
          ),
          Expanded(
            child:
                widget.isLoading
                    ? const _MediaProgressLoading()
                    : _MediaProgressSlider(
                      value: progressValue,
                      max: progressMax,
                      disabled: widget.disabled || widget.durationSeconds <= 0,
                      activeTrackColor: sliderColors.progressActive,
                      inactiveTrackColor: sliderColors.progressInactive,
                      thumbColor: sliderColors.progressThumb,
                      thumbRadius:
                          widget.mobileBottomBar ? 6 : _mediaSliderThumbRadius,
                      inputHeight:
                          widget.mobileBottomBar
                              ? rowHeight
                              : _mediaSliderInputHeight,
                      thumbShadow: sliderColors.progressThumbShadow,
                      overlayColor: Colors.transparent,
                      onChanged: (value) {
                        setState(() {
                          _draftProgressSeconds = value;
                        });
                      },
                      onChangeStart: (_) {
                        setState(() {
                          _isProgressSeeking = true;
                          _draftProgressSeconds = progressValue;
                        });
                        widget.onBeginSeek();
                      },
                      onChangeEnd: (value) {
                        if (!_isProgressSeeking) {
                          return;
                        }
                        widget.onSeek(value);
                        widget.onEndSeek();
                        setState(() {
                          _isProgressSeeking = false;
                        });
                      },
                    ),
          ),
          SizedBox(
            width: 42,
            child: Text(
              formatDuration(widget.durationSeconds),
              textAlign: TextAlign.end,
              style: timeStyle,
            ),
          ),
        ],
      ),
    );
  }
}
