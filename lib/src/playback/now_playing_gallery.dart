import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/loading_state.dart';
import '../app/shell_colors.dart';
import '../app/smplayer_vector_icons.dart';
import '../i18n/app_i18n.dart';
import '../library/data/library_models.dart';
import '../library/data/library_providers.dart';
import '../library/ui/artwork_floating_action_button.dart';
import '../library/ui/library_load_failure.dart';
import '../library/ui/library_scope_access.dart';
import '../library/ui/song_display_helpers.dart';
import '../remote/music_share_access.dart';
import 'media_control_provider.dart';
import 'now_playing_gallery_stage.dart';
import 'playing_wave.dart';

class NowPlayingGallery extends ConsumerStatefulWidget {
  const NowPlayingGallery({
    super.key,
    required this.queueIds,
    required this.readQueueIds,
    required this.queueIndexes,
    required this.locateRevision,
    required this.onPlayQueueTrack,
    required this.onOpenAddToPlaylist,
    required this.onOpenContextMenu,
    required this.onRemoveQueueIndex,
  });

  final List<int> queueIds;
  final List<int> readQueueIds;
  final List<int> queueIndexes;
  final int locateRevision;
  final void Function(LibrarySong song, int queueIndex) onPlayQueueTrack;
  final Future<void> Function(BuildContext context, LibrarySong song)
  onOpenAddToPlaylist;
  final Future<void> Function(Offset position, LibrarySong song, int queueIndex)
  onOpenContextMenu;
  final void Function(int queueIndex, LibrarySong song) onRemoveQueueIndex;

  @override
  ConsumerState<NowPlayingGallery> createState() => _NowPlayingGalleryState();
}

class _NowPlayingGalleryState extends ConsumerState<NowPlayingGallery> {
  List<LibrarySong>? _loadedSongs;

  @override
  Widget build(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final content =
        widget.queueIds.isEmpty
            ? _EmptyGallery(i18n: i18n)
            : _buildGallery(i18n);

    final scheme = Theme.of(context).colorScheme;
    final surface = ShellThemeColors.of(context).workspaceSolidSurface;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.15),
          radius: 0.72,
          colors: [
            Color.alphaBlend(scheme.primary.withValues(alpha: 0.09), surface),
            surface,
          ],
        ),
      ),
      child: SizedBox.expand(child: content),
    );
  }

  Widget _buildGallery(SmPlayerI18n i18n) {
    final queueIds = widget.readQueueIds;
    final query = LibraryDataQuery(
      LibraryQueryKind.queue,
      useSongIds: true,
      songIds: queueIds,
      limit: queueIds.length,
    );
    final provider = libraryPageQueryProvider(query);
    listenLibraryQueryFailure(ref, provider, () => ref.invalidate(provider));
    final page = ref.watch(provider);
    return page.when(
      skipLoadingOnReload: true,
      loading: () {
        final songs = _loadedSongs;
        return songs == null
            ? const SmPlayerLoadingState()
            : _buildCovers(songs, i18n, loading: true);
      },
      error:
          (_, _) => LibraryLoadFailure(onRetry: () => ref.invalidate(provider)),
      data: (data) {
        _loadedSongs = data.songs;
        return _buildCovers(data.songs, i18n);
      },
    );
  }

  Widget _buildCovers(
    List<LibrarySong> loadedSongs,
    SmPlayerI18n i18n, {
    bool loading = false,
  }) {
    final queueIds = widget.queueIds;
    final queueIndexes = widget.queueIndexes;
    final removeQueueIndex = widget.onRemoveQueueIndex;
    final effectiveSongs = applyFavoriteOverridesToSongs(
      loadedSongs,
      ref.watch(libraryFavoriteOverridesProvider),
      ref.watch(librarySongOverridesProvider),
    );
    final songs = {for (final song in effectiveSongs) song.id: song};
    final playback = ref.watch(
      mediaControlControllerProvider.select(
        (controller) => (
          id: controller.state.track.id,
          index: controller.state.selectedQueueIndex,
          playing: controller.state.isPlaying,
        ),
      ),
    );
    final artworkSongs = <Object, LibrarySong>{};
    final tracks = <Object, (LibrarySong, int)>{};
    for (final (i, id) in queueIds.indexed) {
      if (songs[id] case final song?) {
        final key = _albumKey(song);
        final queueIndex = queueIndexes[i];
        final representative = artworkSongs.putIfAbsent(key, () => song);
        if (representative.thumbnailPath.isEmpty &&
            song.thumbnailPath.isNotEmpty) {
          artworkSongs[key] = song;
          tracks[key] = (song, queueIndex);
        }
        tracks.putIfAbsent(key, () => (song, queueIndex));
      }
    }
    if (tracks.isEmpty) {
      return loading ? const SmPlayerLoadingState() : _EmptyGallery(i18n: i18n);
    }
    final activeSong = songs[playback.id];
    final activeAlbumKey = activeSong == null ? null : _albumKey(activeSong);
    if ((activeSong, playback.index) case (final song?, final index?)) {
      final visibleIndex = queueIndexes.indexOf(index);
      if (visibleIndex >= 0 && queueIds[visibleIndex] == song.id) {
        tracks[_albumKey(song)] = (song, index);
      }
    }
    return NowPlayingGalleryStage(
      albums: [
        for (final MapEntry(key: key, value: (song, _)) in tracks.entries)
          GalleryAlbum(
            key: key,
            artworkPath: artworkSongs[key]!.thumbnailPath,
            title:
                canonicalAlbumName(song).isEmpty
                    ? song.title
                    : displayAlbum(song, i18n),
            trackTitle: song.title,
            artist: displayArtists(song, i18n),
            favorite: song.favorite,
          ),
      ],
      playingAlbumKey: activeAlbumKey,
      locateRevision: widget.locateRevision,
      i18n: i18n,
      onDismissCover: (album) {
        final (song, queueIndex) = tracks[album.key]!;
        removeQueueIndex(queueIndex, song);
      },
      onCoverMenu: (album, position) {
        final (song, queueIndex) = tracks[album.key]!;
        return widget.onOpenContextMenu(position, song, queueIndex);
      },
      buildCoverActions: (album, hovered) {
        final (song, queueIndex) = tracks[album.key]!;
        final current =
            song.id == playback.id &&
            (playback.index == null || queueIndex == playback.index);
        final showPause = current && playback.playing;
        return _GalleryCoverControls(
          hovered: hovered,
          current: current,
          playing: playback.playing,
          actions: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ArtworkFloatingActionButton(
                tooltip: i18n.t(showPause ? 'player.pause' : 'context.play'),
                showTooltip: false,
                icon:
                    showPause
                        ? const SmPlayerPauseIcon(size: 20, color: Colors.white)
                        : const SmPlayerPlayIcon(size: 20, color: Colors.white),
                onPressed:
                    current
                        ? ref
                            .read(mediaControlControllerProvider)
                            .onTogglePlayPause
                        : canPlayLibrarySong(song)
                        ? () => widget.onPlayQueueTrack(song, queueIndex)
                        : null,
              ),
              const SizedBox(width: 10),
              Builder(
                builder:
                    (buttonContext) => ArtworkFloatingActionButton(
                      tooltip: i18n.t('context.addToPlaylist'),
                      showTooltip: false,
                      icon: const Icon(FluentIcons.add_20_regular, size: 20),
                      onPressed:
                          () => widget.onOpenAddToPlaylist(buttonContext, song),
                    ),
              ),
            ],
          ),
        );
      },
    );
  }

  Object _albumKey(LibrarySong song) {
    final album = canonicalAlbumName(song);
    return album.isEmpty ? song.id : (song.source, album);
  }
}

class _GalleryCoverControls extends StatelessWidget {
  const _GalleryCoverControls({
    required this.hovered,
    required this.current,
    required this.playing,
    required this.actions,
  });

  final ValueListenable<bool> hovered;
  final bool current;
  final bool playing;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final touch = switch (Theme.of(context).platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => true,
      _ => false,
    };
    if (touch) return Center(child: actions);
    return ValueListenableBuilder(
      valueListenable: hovered,
      child: actions,
      builder:
          (context, hovered, actions) => Center(
            child:
                hovered
                    ? actions
                    : current
                    ? IgnorePointer(
                      child: SmPlayerPlayingWaveGlass(
                        playing: playing,
                        dimension: 48,
                        keyPrefix: 'NowPlayingGallery.PlayingWave',
                      ),
                    )
                    : null,
          ),
    );
  }
}

class _EmptyGallery extends StatelessWidget {
  const _EmptyGallery({required this.i18n});

  final SmPlayerI18n i18n;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          i18n.t('nowPlaying.queueEmpty'),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
