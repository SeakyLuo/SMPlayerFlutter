import 'dart:async';
import 'dart:io';

import '../library/ui/local_song_location.dart';
import '../playback/source_group_play.dart';
import '../remote/music_source_providers.dart';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smplayer_flutter/src/app/shell_layout_state.dart';
import 'package:smplayer_flutter/src/app/shell_models.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/data/library_models.dart';
import 'package:smplayer_flutter/src/library/data/library_providers.dart';
import 'package:smplayer_flutter/src/library/ui/music_dialog.dart';
import 'package:smplayer_flutter/src/library/ui/song_display_helpers.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_page.dart';
import 'package:smplayer_flutter/src/playback/media_control.dart';
import 'package:smplayer_flutter/src/playback/media_control_model.dart';
import 'package:smplayer_flutter/src/playback/media_control_provider.dart';
import 'package:smplayer_flutter/src/playback/mini_mode_surface.dart';
import 'package:smplayer_flutter/src/playback/playback_queue_actions.dart';
import 'package:smplayer_flutter/src/settings/settings_controller.dart';

typedef ShellPlayerDialog = ({LibrarySong song, SongDialogMode mode});

typedef ShellDesktopSync =
    void Function({
      required SmPlayerI18n i18n,
      required LibraryContentData? snapshot,
      required List<RecentLibrarySong> recentSongs,
      required MediaControlState mediaControlState,
      required LibrarySong? currentSong,
    });

class ShellPlayerHost extends StatelessWidget {
  const ShellPlayerHost({
    super.key,
    required this.layout,
    required this.immersiveOverlayVisible,
    required this.immersiveTransitionProgress,
    this.duoNavigation,
    required this.mediaControlController,
    required this.settingsController,
    required this.isWindowFullScreen,
    required this.playerDialogNotifier,
    required this.resolvePlayerSong,
    required this.playbackSongIds,
    required this.isPlaybackQueueEmpty,
    required this.scheduleRestorePlaybackTrack,
    required this.ensurePlayerArtworkResolved,
    required this.syncDesktopFeatures,
    required this.desktopLyricsForSong,
    required this.onTogglePlayPause,
    required this.onPlayWithoutTrack,
    required this.onPrevious,
    required this.onForcePrevious,
    required this.onNext,
    required this.onToggleShuffle,
    required this.onToggleDesktopLyrics,
    required this.onToggleFavorite,
    required this.onQuickPlay,
    required this.onOpenNowPlaying,
    required this.onArtworkError,
    required this.onToggleWindowFullScreen,
    required this.onEnterMiniMode,
    required this.onOpenVoiceAssistant,
    required this.onAddToNowPlaying,
    required this.onCreatePlaylist,
    required this.onAddToPlaylist,
    required this.onRevealPath,
    required this.onNavigate,
  });

  final ShellLayoutState layout;
  final bool immersiveOverlayVisible;
  final ValueListenable<double> immersiveTransitionProgress;
  final Widget? duoNavigation;
  final MediaControlController mediaControlController;
  final SettingsController settingsController;
  final bool isWindowFullScreen;
  final ValueNotifier<ShellPlayerDialog?> playerDialogNotifier;
  final LibrarySong? Function(
    MediaControlState mediaControlState,
    LibraryContentData? snapshot,
  )
  resolvePlayerSong;
  final List<int> Function(LibraryContentData snapshot) playbackSongIds;
  final bool Function(LibraryContentData? snapshot) isPlaybackQueueEmpty;
  final void Function(LibraryContentData? snapshot)
  scheduleRestorePlaybackTrack;
  final void Function(LibrarySong? currentSong, WidgetRef ref)
  ensurePlayerArtworkResolved;
  final ShellDesktopSync syncDesktopFeatures;
  final LyricsSnapshot? Function(LibrarySong? song) desktopLyricsForSong;
  final bool Function() onTogglePlayPause;
  final Future<void> Function() onPlayWithoutTrack;
  final Future<void> Function() onPrevious;
  final VoidCallback onForcePrevious;
  final Future<void> Function() onNext;
  final VoidCallback onToggleShuffle;
  final VoidCallback onToggleDesktopLyrics;
  final void Function(WidgetRef ref, LibrarySong song) onToggleFavorite;
  final Future<void> Function(WidgetRef ref) onQuickPlay;
  final VoidCallback onOpenNowPlaying;
  final void Function(LibrarySong song, WidgetRef ref) onArtworkError;
  final VoidCallback onToggleWindowFullScreen;
  final VoidCallback onEnterMiniMode;
  final void Function(LibraryContentData? snapshot, SmPlayerI18n i18n)?
  onOpenVoiceAssistant;
  final void Function(WidgetRef ref, LibrarySong song) onAddToNowPlaying;
  final void Function(WidgetRef ref, LibrarySong song, String name)
  onCreatePlaylist;
  final void Function(WidgetRef ref, LibrarySong song, int playlistId)
  onAddToPlaylist;
  final ValueChanged<String> onRevealPath;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      top: duoNavigation == null ? null : 0,
      height: duoNavigation == null ? layout.playerHeight : null,
      child: SizedBox.expand(
        key: SmPlayerShellKeys.reservedPlayer,
        child: ValueListenableBuilder<double>(
          valueListenable: immersiveTransitionProgress,
          builder:
              (context, progress, child) => IgnorePointer(
                ignoring: immersiveOverlayVisible,
                child: ExcludeFocus(
                  excluding: immersiveOverlayVisible,
                  child: ExcludeSemantics(
                    excluding: immersiveOverlayVisible,
                    child: Opacity(
                      // The normal player still covers the workspace edge
                      // while the immersive backdrop is fading.
                      opacity:
                          immersiveOverlayVisible
                              ? 1 - const Interval(0.65, 1).transform(progress)
                              : 1,
                      child: child,
                    ),
                  ),
                ),
              ),
          child: Consumer(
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
                    playbackNoticeKey: controller.state.playbackNoticeKey,
                    restartThresholdReached:
                        controller.state.progressSeconds >
                        previousTrackRestartThresholdSeconds,
                  ),
                ),
              );
              final mediaControlState = mediaControlController.state;
              final snapshot =
                  ref.watch(libraryContentDataProvider).valueOrNull;
              scheduleRestorePlaybackTrack(snapshot);
              final currentSong =
                  ref.watch(
                    librarySongOverridesProvider.select(
                      (songs) => songs[mediaControlState.track.id],
                    ),
                  ) ??
                  resolvePlayerSong(mediaControlState, snapshot);
              ref.watch(nowPlayingQueueOverrideProvider);
              final playbackIds =
                  snapshot == null ? const <int>[] : playbackSongIds(snapshot);
              final previousButtonRestartsTrack =
                  playbackIds.isNotEmpty &&
                  shouldRestartCurrentTrackForPrevious(
                    progressSeconds: mediaControlState.progressSeconds,
                    queueLength: playbackIds.length,
                    restartAfterThresholdEnabled:
                        settingsController.snapshot.previousButtonRestartsTrack,
                  );
              ensurePlayerArtworkResolved(currentSong, ref);
              final i18n =
                  ref.watch(smPlayerI18nProvider).valueOrNull ??
                  const SmPlayerI18n(
                    locale: smPlayerFallbackLocale,
                    messages: {},
                  );
              final recentSongs = ref.watch(recentSongsProvider);
              final librarySongs = snapshot?.songs ?? const <LibrarySong>[];
              final ValueChanged<List<int>>? playSongs =
                  snapshot == null
                      ? null
                      : (songIds) {
                        if (songIds.isEmpty) {
                          return;
                        }
                        replaceNowPlayingQueueAndPlayIndex(
                          ref: ref,
                          snapshot: snapshot,
                          i18n: i18n,
                          songIds: songIds,
                          queueIndex: 0,
                          mediaController: mediaControlController,
                        );
                      };
              return Stack(
                fit: StackFit.expand,
                children: [
                  MediaControl(
                    mobileBottomBar: layout.mobileBottomBar,
                    duoBar: layout.hasDuoRail ? layout.duoBar : null,
                    duoNavigation: duoNavigation,
                    track: mediaControlState.track,
                    currentSong: currentSong,
                    nowPlayingSongIds: snapshot?.nowPlaying.songIds ?? const [],
                    librarySongs: librarySongs,
                    libraryHasSongs:
                        (ref.watch(librarySongCountProvider).valueOrNull ?? 0) >
                        0,
                    recentSongs: recentSongs,
                    playlists: ref.watch(currentLibraryPlaylistsProvider),
                    folders: snapshot?.folders ?? const [],
                    onPlaySongs: playSongs,
                    onPlayArtist:
                        currentSong == null || playSongs == null
                            ? null
                            : () {
                              unawaited(
                                playSourceGroup(
                                  context: context,
                                  ref: ref,
                                  song: currentSong,
                                  artist: true,
                                  onPlaySongs: playSongs,
                                ),
                              );
                            },
                    onPlayAlbum:
                        currentSong == null || playSongs == null
                            ? null
                            : () {
                              unawaited(
                                playSourceGroup(
                                  context: context,
                                  ref: ref,
                                  song: currentSong,
                                  artist: false,
                                  onPlaySongs: playSongs,
                                ),
                              );
                            },
                    disabled: isPlaybackQueueEmpty(snapshot),
                    isPlaying: mediaControlState.isPlaying,
                    volume: mediaControlState.volume,
                    isMuted: mediaControlState.isMuted,
                    mode: mediaControlState.mode,
                    progressSeconds: mediaControlState.progressSeconds,
                    durationSeconds: mediaControlState.durationSeconds,
                    previousButtonRestartsTrack: previousButtonRestartsTrack,
                    playbackNoticeKey: mediaControlState.playbackNoticeKey,
                    leadingBuilder:
                        (context, compact) => _ShellPlayerTrackInfo(
                          currentSong: currentSong,
                          compact: compact,
                          desktopLyricsForSong: desktopLyricsForSong,
                          onArtworkError:
                              currentSong == null
                                  ? null
                                  : () {
                                    onArtworkError(currentSong, ref);
                                  },
                          onPressed: onOpenNowPlaying,
                        ),
                    onTogglePlayPause: onTogglePlayPause,
                    onPrevious: onPrevious,
                    onForcePrevious: onForcePrevious,
                    onNext: onNext,
                    onSeek: mediaControlController.onSeek,
                    onBeginSeek: mediaControlController.onBeginSeek,
                    onEndSeek: mediaControlController.onEndSeek,
                    onVolumeChange: mediaControlController.onVolumeChange,
                    onToggleMute: mediaControlController.onToggleMute,
                    onToggleShuffle: onToggleShuffle,
                    onToggleRepeat: mediaControlController.onToggleRepeat,
                    onToggleRepeatOne: mediaControlController.onToggleRepeatOne,
                    desktopLyricsEnabled:
                        settingsController.snapshot.desktopLyricsEnabled,
                    onToggleDesktopLyrics:
                        Platform.isAndroid || Platform.isIOS
                            ? null
                            : onToggleDesktopLyrics,
                    onToggleFavorite:
                        currentSong == null
                            ? mediaControlController.onToggleFavorite
                            : () {
                              onToggleFavorite(ref, currentSong);
                            },
                    onPlayWithoutTrack: onPlayWithoutTrack,
                    onQuickPlay: () => onQuickPlay(ref),
                    onOpenNowPlaying: onOpenNowPlaying,
                    onOpenQueue: () {
                      unawaited(showImmersiveModeQueueSheet(context));
                    },
                    onArtworkError:
                        currentSong == null
                            ? null
                            : () {
                              onArtworkError(currentSong, ref);
                            },
                    onToggleWindowFullScreen: onToggleWindowFullScreen,
                    isWindowFullScreen: isWindowFullScreen,
                    onEnterMiniMode: onEnterMiniMode,
                    onOpenVoiceAssistant:
                        onOpenVoiceAssistant == null
                            ? null
                            : () {
                              onOpenVoiceAssistant!(snapshot, i18n);
                            },
                    onAddToNowPlaying:
                        currentSong == null
                            ? null
                            : () {
                              onAddToNowPlaying(ref, currentSong);
                            },
                    onCreatePlaylist:
                        currentSong == null
                            ? null
                            : (name) {
                              onCreatePlaylist(ref, currentSong, name);
                            },
                    onAddToPlaylist:
                        currentSong == null
                            ? null
                            : (playlistId) {
                              onAddToPlaylist(ref, currentSong, playlistId);
                            },
                    onResolvePreferenceLevel:
                        currentSong == null
                            ? null
                            : () {
                              return ref
                                  .read(libraryRepositoryProvider)
                                  .getPreferenceLevel(
                                    'song',
                                    '${currentSong.id}',
                                  );
                            },
                    onUndoPreference:
                        currentSong == null
                            ? null
                            : () => ref
                                .read(libraryRepositoryProvider)
                                .removePreferenceItem(
                                  'song',
                                  '${currentSong.id}',
                                ),
                    onSetPreference:
                        currentSong == null
                            ? null
                            : (level) => ref
                                .read(libraryRepositoryProvider)
                                .addPreferenceItem(
                                  'song',
                                  '${currentSong.id}',
                                  currentSong.title,
                                  level,
                                ),
                    onSeeArtist:
                        currentSong == null
                            ? null
                            : () {
                              final artist = resolvePlayerArtistRouteName(
                                currentSong,
                                context.smPlayerI18n,
                              );
                              onNavigate(
                                '/artists?artist=${Uri.encodeQueryComponent(artist)}',
                              );
                            },
                    onSeeAlbum:
                        currentSong == null
                            ? null
                            : () {
                              final album =
                                  currentSong.album.isEmpty
                                      ? context.smPlayerI18n.t(
                                        'common.albumUnknown',
                                      )
                                      : currentSong.album;
                              onNavigate(
                                '/albums?album=${Uri.encodeQueryComponent(album)}',
                              );
                            },
                    onSeeMusicInfo:
                        currentSong == null
                            ? null
                            : () {
                              playerDialogNotifier.value = (
                                song: currentSong,
                                mode: SongDialogMode.properties,
                              );
                            },
                    onSeeLyrics:
                        currentSong == null
                            ? null
                            : () {
                              playerDialogNotifier.value = (
                                song: currentSong,
                                mode: SongDialogMode.lyrics,
                              );
                            },
                    onSeeAlbumArt:
                        currentSong == null
                            ? null
                            : () {
                              playerDialogNotifier.value = (
                                song: currentSong,
                                mode: SongDialogMode.albumArt,
                              );
                            },
                    onLocateLocal:
                        currentSong == null
                            ? null
                            : () => locateSongInLocal(
                              context,
                              currentSong.id,
                              onNavigate: onNavigate,
                            ),
                    onSeeLocal:
                        currentSong == null
                            ? null
                            : () {
                              onRevealPath(currentSong.path);
                            },
                  ),
                  _ShellPlayerDesktopSync(
                    mediaControlController: mediaControlController,
                    i18n: i18n,
                    snapshot: snapshot,
                    recentSongs: recentSongs,
                    currentSong: currentSong,
                    syncDesktopFeatures: syncDesktopFeatures,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ShellPlayerTrackInfo extends ConsumerWidget {
  const _ShellPlayerTrackInfo({
    required this.currentSong,
    required this.compact,
    required this.desktopLyricsForSong,
    required this.onArtworkError,
    required this.onPressed,
  });

  final LibrarySong? currentSong;
  final bool compact;
  final LyricsSnapshot? Function(LibrarySong? song) desktopLyricsForSong;
  final VoidCallback? onArtworkError;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mobile = Platform.isAndroid || Platform.isIOS;
    final mobileBottomBar = mobile && compact;
    final playback = ref.watch(
      mediaControlControllerProvider.select(
        (controller) => (
          track: controller.state.track,
          progressSeconds: mobile ? 0.0 : controller.state.progressSeconds,
          durationSeconds: mobile ? 0.0 : controller.state.durationSeconds,
        ),
      ),
    );
    final lyricsLine =
        mobile
            ? null
            : resolvePlayerLyricLine(
              lyrics: desktopLyricsForSong(currentSong),
              song: currentSong,
              progressSeconds: playback.progressSeconds,
              durationSeconds: playback.durationSeconds,
            );
    return LayoutBuilder(
      builder:
          (context, constraints) => Align(
            alignment: Alignment.centerLeft,
            child: MediaControlTrackInfo(
              track: playback.track.copyWith(
                title: currentSong?.title,
                artist:
                    currentSong == null
                        ? null
                        : displayArtists(currentSong!, context.smPlayerI18n),
              ),
              artworkPath: resolvePlayerArtworkPath(
                playback.track,
                currentSong,
              ),
              currentLyricsLine: lyricsLine,
              onArtworkError: onArtworkError,
              disabled: playback.track.id == null,
              compact: compact,
              mobileBottomBar: mobileBottomBar,
              showTrackCopy:
                  mobileBottomBar ||
                  mediaControlShowsTrackCopy(constraints.maxWidth),
              onPressed: onPressed,
            ),
          ),
    );
  }
}

class _ShellPlayerDesktopSync extends ConsumerWidget {
  const _ShellPlayerDesktopSync({
    required this.mediaControlController,
    required this.i18n,
    required this.snapshot,
    required this.recentSongs,
    required this.currentSong,
    required this.syncDesktopFeatures,
  });

  final MediaControlController mediaControlController;
  final SmPlayerI18n i18n;
  final LibraryContentData? snapshot;
  final List<RecentLibrarySong> recentSongs;
  final LibrarySong? currentSong;
  final ShellDesktopSync syncDesktopFeatures;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(
      mediaControlControllerProvider.select(
        (controller) => controller.state.progressSeconds.round(),
      ),
    );
    syncDesktopFeatures(
      i18n: i18n,
      snapshot: snapshot,
      recentSongs: recentSongs,
      mediaControlState: mediaControlController.state,
      currentSong: currentSong,
    );
    return const SizedBox.shrink();
  }
}
