part of 'media_control.dart';

class MediaControlSurfaceBar extends StatelessWidget {
  const MediaControlSurfaceBar({
    super.key,
    required this.artworkPath,
    required this.padding,
    required this.leading,
    required this.surfaceFlex,
    required this.trackId,
    required this.isLoading,
    required this.favorite,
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
    this.desktopLyricsEnabled = false,
    this.onToggleDesktopLyrics,
    required this.utilityCondensed,
    required this.onMoreClick,
    this.borderRadius = const BorderRadius.vertical(top: Radius.circular(18)),
    this.leadingFlex,
    this.leadingWidth,
    this.utilityWidth,
    this.utilityFlex,
    this.columnGap = 0,
    this.onOpenVoiceAssistant,
    this.condensed = false,
    this.navMinimal = false,
    this.utilityMinimal = false,
    this.sliderActiveColor,
    this.sliderInactiveColor,
    this.sliderThumbColor,
    this.sliderThumbShadow,
    this.sliderOverlayColor,
    this.volumeSliderActiveColor,
    this.volumeSliderInactiveColor,
    this.volumeSliderThumbColor,
    this.volumeSliderThumbShadow,
    this.volumeSliderOverlayColor,
    this.preserveWideBackground = false,
    this.showBackground = true,
  });

  final String? artworkPath;
  final EdgeInsetsGeometry padding;
  final Widget leading;
  final int? leadingFlex;
  final double? leadingWidth;
  final double? utilityWidth;
  final int? utilityFlex;
  final double columnGap;
  final int surfaceFlex;
  final int? trackId;
  final bool isLoading;
  final bool favorite;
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
  final VoidCallback? onOpenVoiceAssistant;
  final bool condensed;
  final bool navMinimal;
  final bool utilityCondensed;
  final bool utilityMinimal;
  final Color? sliderActiveColor;
  final Color? sliderInactiveColor;
  final Color? sliderThumbColor;
  final BoxShadow? sliderThumbShadow;
  final Color? sliderOverlayColor;
  final Color? volumeSliderActiveColor;
  final Color? volumeSliderInactiveColor;
  final Color? volumeSliderThumbColor;
  final BoxShadow? volumeSliderThumbShadow;
  final Color? volumeSliderOverlayColor;
  final bool preserveWideBackground;
  final bool showBackground;
  final ValueChanged<BuildContext> onMoreClick;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final navTopRowHeight =
        navMinimal
            ? (utilityWidth != null && utilityWidth! <= 68 ? 72.0 : 74.0)
            : null;
    Widget navMinimalSideSlot(Widget child) {
      if (navTopRowHeight == null) {
        return child;
      }
      return Align(
        alignment: Alignment.topCenter,
        child: SizedBox(height: navTopRowHeight, child: child),
      );
    }

    final resolvedUtilityWidth = _resolvedMediaControlUtilityWidth(
      width: utilityWidth,
      minimal: utilityMinimal,
      condensed: utilityCondensed,
      hasVoiceAssistant: onOpenVoiceAssistant != null,
      hasDesktopLyrics: onToggleDesktopLyrics != null,
    );
    final leadingContentAligned = leadingWidth == null && utilityFlex != null;
    final fixedSideLayout =
        navMinimal && leadingWidth != null && utilityWidth != null;
    final surface = MediaControlSurface(
      trackId: trackId,
      isLoading: isLoading,
      favorite: favorite,
      disabled: disabled,
      isPlaying: isPlaying,
      volume: volume,
      isMuted: isMuted,
      mode: mode,
      progressSeconds: progressSeconds,
      durationSeconds: durationSeconds,
      previousButtonRestartsTrack: previousButtonRestartsTrack,
      onTogglePlayPause: onTogglePlayPause,
      playButtonDisabled: playButtonDisabled,
      playButtonTooltip: playButtonTooltip,
      onPlayButtonPressed: onPlayButtonPressed,
      onPrevious: onPrevious,
      onForcePrevious: onForcePrevious,
      onNext: onNext,
      onSeek: onSeek,
      onBeginSeek: onBeginSeek,
      onEndSeek: onEndSeek,
      onVolumeChange: onVolumeChange,
      onToggleMute: onToggleMute,
      onToggleShuffle: onToggleShuffle,
      onToggleRepeat: onToggleRepeat,
      onToggleRepeatOne: onToggleRepeatOne,
      onToggleFavorite: onToggleFavorite,
      desktopLyricsEnabled: desktopLyricsEnabled,
      onToggleDesktopLyrics: onToggleDesktopLyrics,
      onOpenVoiceAssistant: onOpenVoiceAssistant,
      condensed: condensed,
      navMinimal: navMinimal,
      utilityCondensed: utilityCondensed,
      utilityMinimal: utilityMinimal,
      utilityWidth: utilityWidth,
      includeUtility: false,
      progressSideOverflow: 0,
      sliderActiveColor: sliderActiveColor,
      sliderInactiveColor: sliderInactiveColor,
      sliderThumbColor: sliderThumbColor,
      sliderThumbShadow: sliderThumbShadow,
      sliderOverlayColor: sliderOverlayColor,
      onMoreClick: onMoreClick,
    );
    final fixedUtility = _MediaControlSurfaceBarUtility(
      width: resolvedUtilityWidth,
      trackId: trackId,
      favorite: favorite,
      disabled: disabled,
      volume: volume,
      isMuted: isMuted,
      mode: mode,
      onVolumeChange: onVolumeChange,
      onToggleMute: onToggleMute,
      onToggleShuffle: onToggleShuffle,
      onToggleRepeat: onToggleRepeat,
      onToggleRepeatOne: onToggleRepeatOne,
      onToggleFavorite: onToggleFavorite,
      desktopLyricsEnabled: desktopLyricsEnabled,
      onToggleDesktopLyrics: onToggleDesktopLyrics,
      onOpenVoiceAssistant: onOpenVoiceAssistant,
      utilityCondensed: utilityCondensed,
      utilityMinimal: utilityMinimal,
      sliderActiveColor: sliderActiveColor,
      sliderInactiveColor: sliderInactiveColor,
      sliderThumbColor: sliderThumbColor,
      sliderThumbShadow: sliderThumbShadow,
      sliderOverlayColor: sliderOverlayColor,
      volumeSliderActiveColor: volumeSliderActiveColor,
      volumeSliderInactiveColor: volumeSliderInactiveColor,
      volumeSliderThumbColor: volumeSliderThumbColor,
      volumeSliderThumbShadow: volumeSliderThumbShadow,
      volumeSliderOverlayColor: volumeSliderOverlayColor,
      onMoreClick: onMoreClick,
    );

    return MediaControlPlayerFrame(
      artworkPath: artworkPath,
      borderRadius: borderRadius,
      preserveWideBackground: preserveWideBackground,
      showBackground: showBackground,
      child: Padding(
        padding: padding,
        child:
            fixedSideLayout
                ? Stack(
                  fit: StackFit.expand,
                  children: [
                    surface,
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: leadingWidth,
                        child: navMinimalSideSlot(leading),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: SizedBox(
                        width: resolvedUtilityWidth,
                        child: navMinimalSideSlot(fixedUtility),
                      ),
                    ),
                  ],
                )
                : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (leadingWidth == null)
                      Expanded(
                        flex: leadingFlex!,
                        child:
                            leadingContentAligned
                                ? Align(
                                  alignment: Alignment.centerLeft,
                                  child: leading,
                                )
                                : leading,
                      )
                    else
                      SizedBox(
                        width: leadingWidth,
                        child: navMinimalSideSlot(leading),
                      ),
                    if (columnGap > 0) SizedBox(width: columnGap),
                    Expanded(flex: surfaceFlex, child: surface),
                    if (columnGap > 0) SizedBox(width: columnGap),
                    if (utilityWidth == null && utilityFlex != null)
                      Expanded(
                        flex: utilityFlex!,
                        child: navMinimalSideSlot(
                          Align(
                            alignment: Alignment.centerRight,
                            child: SizedBox(
                              width: resolvedUtilityWidth,
                              child: _MediaControlSurfaceBarUtility(
                                width: resolvedUtilityWidth,
                                trackId: trackId,
                                favorite: favorite,
                                disabled: disabled,
                                volume: volume,
                                isMuted: isMuted,
                                mode: mode,
                                onVolumeChange: onVolumeChange,
                                onToggleMute: onToggleMute,
                                onToggleShuffle: onToggleShuffle,
                                onToggleRepeat: onToggleRepeat,
                                onToggleRepeatOne: onToggleRepeatOne,
                                onToggleFavorite: onToggleFavorite,
                                desktopLyricsEnabled: desktopLyricsEnabled,
                                onToggleDesktopLyrics: onToggleDesktopLyrics,
                                onOpenVoiceAssistant: onOpenVoiceAssistant,
                                utilityCondensed: utilityCondensed,
                                utilityMinimal: utilityMinimal,
                                sliderActiveColor: sliderActiveColor,
                                sliderInactiveColor: sliderInactiveColor,
                                sliderThumbColor: sliderThumbColor,
                                sliderThumbShadow: sliderThumbShadow,
                                sliderOverlayColor: sliderOverlayColor,
                                volumeSliderActiveColor:
                                    volumeSliderActiveColor,
                                volumeSliderInactiveColor:
                                    volumeSliderInactiveColor,
                                volumeSliderThumbColor: volumeSliderThumbColor,
                                volumeSliderThumbShadow:
                                    volumeSliderThumbShadow,
                                volumeSliderOverlayColor:
                                    volumeSliderOverlayColor,
                                onMoreClick: onMoreClick,
                              ),
                            ),
                          ),
                        ),
                      )
                    else if (utilityWidth == null)
                      SizedBox(
                        width: resolvedUtilityWidth,
                        child: navMinimalSideSlot(
                          _MediaControlSurfaceBarUtility(
                            width: resolvedUtilityWidth,
                            trackId: trackId,
                            favorite: favorite,
                            disabled: disabled,
                            volume: volume,
                            isMuted: isMuted,
                            mode: mode,
                            onVolumeChange: onVolumeChange,
                            onToggleMute: onToggleMute,
                            onToggleShuffle: onToggleShuffle,
                            onToggleRepeat: onToggleRepeat,
                            onToggleRepeatOne: onToggleRepeatOne,
                            onToggleFavorite: onToggleFavorite,
                            desktopLyricsEnabled: desktopLyricsEnabled,
                            onToggleDesktopLyrics: onToggleDesktopLyrics,
                            onOpenVoiceAssistant: onOpenVoiceAssistant,
                            utilityCondensed: utilityCondensed,
                            utilityMinimal: utilityMinimal,
                            sliderActiveColor: sliderActiveColor,
                            sliderInactiveColor: sliderInactiveColor,
                            sliderThumbColor: sliderThumbColor,
                            sliderThumbShadow: sliderThumbShadow,
                            sliderOverlayColor: sliderOverlayColor,
                            volumeSliderActiveColor: volumeSliderActiveColor,
                            volumeSliderInactiveColor:
                                volumeSliderInactiveColor,
                            volumeSliderThumbColor: volumeSliderThumbColor,
                            volumeSliderThumbShadow: volumeSliderThumbShadow,
                            volumeSliderOverlayColor: volumeSliderOverlayColor,
                            onMoreClick: onMoreClick,
                          ),
                        ),
                      )
                    else
                      SizedBox(
                        width: resolvedUtilityWidth,
                        child: navMinimalSideSlot(
                          _MediaControlSurfaceBarUtility(
                            width: resolvedUtilityWidth,
                            trackId: trackId,
                            favorite: favorite,
                            disabled: disabled,
                            volume: volume,
                            isMuted: isMuted,
                            mode: mode,
                            onVolumeChange: onVolumeChange,
                            onToggleMute: onToggleMute,
                            onToggleShuffle: onToggleShuffle,
                            onToggleRepeat: onToggleRepeat,
                            onToggleRepeatOne: onToggleRepeatOne,
                            onToggleFavorite: onToggleFavorite,
                            desktopLyricsEnabled: desktopLyricsEnabled,
                            onToggleDesktopLyrics: onToggleDesktopLyrics,
                            onOpenVoiceAssistant: onOpenVoiceAssistant,
                            utilityCondensed: utilityCondensed,
                            utilityMinimal: utilityMinimal,
                            sliderActiveColor: sliderActiveColor,
                            sliderInactiveColor: sliderInactiveColor,
                            sliderThumbColor: sliderThumbColor,
                            sliderThumbShadow: sliderThumbShadow,
                            sliderOverlayColor: sliderOverlayColor,
                            volumeSliderActiveColor: volumeSliderActiveColor,
                            volumeSliderInactiveColor:
                                volumeSliderInactiveColor,
                            volumeSliderThumbColor: volumeSliderThumbColor,
                            volumeSliderThumbShadow: volumeSliderThumbShadow,
                            volumeSliderOverlayColor: volumeSliderOverlayColor,
                            onMoreClick: onMoreClick,
                          ),
                        ),
                      ),
                  ],
                ),
      ),
    );
  }
}

class _MediaControlSurfaceBarUtility extends StatelessWidget {
  const _MediaControlSurfaceBarUtility({
    required this.width,
    required this.trackId,
    required this.favorite,
    required this.disabled,
    required this.volume,
    required this.isMuted,
    required this.mode,
    required this.onVolumeChange,
    required this.onToggleMute,
    required this.onToggleShuffle,
    required this.onToggleRepeat,
    required this.onToggleRepeatOne,
    required this.onToggleFavorite,
    required this.desktopLyricsEnabled,
    required this.onToggleDesktopLyrics,
    required this.onOpenVoiceAssistant,
    required this.utilityCondensed,
    required this.utilityMinimal,
    required this.sliderActiveColor,
    required this.sliderInactiveColor,
    required this.sliderThumbColor,
    required this.sliderThumbShadow,
    required this.sliderOverlayColor,
    required this.volumeSliderActiveColor,
    required this.volumeSliderInactiveColor,
    required this.volumeSliderThumbColor,
    required this.volumeSliderThumbShadow,
    required this.volumeSliderOverlayColor,
    required this.onMoreClick,
  });

  final double width;
  final int? trackId;
  final bool favorite;
  final bool disabled;
  final int volume;
  final bool isMuted;
  final PlaybackMode mode;
  final ValueChanged<int> onVolumeChange;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleShuffle;
  final VoidCallback onToggleRepeat;
  final VoidCallback onToggleRepeatOne;
  final VoidCallback onToggleFavorite;
  final bool desktopLyricsEnabled;
  final VoidCallback? onToggleDesktopLyrics;
  final VoidCallback? onOpenVoiceAssistant;
  final bool utilityCondensed;
  final bool utilityMinimal;
  final Color? sliderActiveColor;
  final Color? sliderInactiveColor;
  final Color? sliderThumbColor;
  final BoxShadow? sliderThumbShadow;
  final Color? sliderOverlayColor;
  final Color? volumeSliderActiveColor;
  final Color? volumeSliderInactiveColor;
  final Color? volumeSliderThumbColor;
  final BoxShadow? volumeSliderThumbShadow;
  final Color? volumeSliderOverlayColor;
  final ValueChanged<BuildContext> onMoreClick;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: utilityMinimal ? Alignment.center : Alignment.centerRight,
      child: MediaControlUtilityRows(
        trackId: trackId,
        favorite: favorite,
        disabled: disabled,
        volumeValue: clampVolumeValue(volume),
        isMuted: isMuted,
        mode: mode,
        onVolumeChange: onVolumeChange,
        onToggleMute: onToggleMute,
        onToggleShuffle: onToggleShuffle,
        onToggleRepeat: onToggleRepeat,
        onToggleRepeatOne: onToggleRepeatOne,
        onToggleFavorite: onToggleFavorite,
        desktopLyricsEnabled: desktopLyricsEnabled,
        onToggleDesktopLyrics: onToggleDesktopLyrics,
        onOpenVoiceAssistant: onOpenVoiceAssistant,
        condensed: utilityCondensed,
        minimal: utilityMinimal,
        width: width,
        sliderActiveColor: sliderActiveColor,
        sliderInactiveColor: sliderInactiveColor,
        sliderThumbColor: sliderThumbColor,
        sliderThumbShadow: sliderThumbShadow,
        sliderOverlayColor: sliderOverlayColor,
        volumeSliderActiveColor: volumeSliderActiveColor,
        volumeSliderInactiveColor: volumeSliderInactiveColor,
        volumeSliderThumbColor: volumeSliderThumbColor,
        volumeSliderThumbShadow: volumeSliderThumbShadow,
        volumeSliderOverlayColor: volumeSliderOverlayColor,
        onMoreClick: onMoreClick,
      ),
    );
  }
}
