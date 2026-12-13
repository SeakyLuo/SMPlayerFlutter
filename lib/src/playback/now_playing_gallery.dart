import 'package:smplayer_flutter/src/app/touch_actions.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/smplayer_vector_icons.dart';
import '../i18n/app_i18n.dart';
import '../library/data/library_models.dart';
import '../library/ui/album_cover_hero.dart';
import '../library/ui/artwork_floating_action_button.dart';
import '../library/ui/library_page_actions.dart';
import '../library/ui/song_display_helpers.dart';
import '../remote/music_share_access.dart';
import 'media_control_model.dart' show formatDuration;
import 'media_control_provider.dart';
import 'now_playing_gallery_stage.dart';
import 'playing_wave.dart';
import 'song_metadata_link_style.dart';

class NowPlayingGallery extends ConsumerStatefulWidget {
  const NowPlayingGallery({
    super.key,
    required this.queueIds,
    required this.songsById,
    required this.currentVisibleIndex,
    required this.isPlaying,
    required this.onFocusWindow,
    required this.queueIndexes,
    required this.locateRevision,
    required this.selectedIndexes,
    required this.onToggleSelection,
    required this.onPlayQueueTrack,
    required this.onOpenAddToPlaylist,
    required this.onOpenContextMenu,
    required this.onRemoveQueueIndex,
  });

  final List<int> queueIds;
  final Map<int, LibrarySong> songsById;
  final int currentVisibleIndex;
  final bool isPlaying;
  final ValueChanged<int> onFocusWindow;
  final List<int> queueIndexes;
  final int locateRevision;
  final Set<int>? selectedIndexes;
  final ValueChanged<int> onToggleSelection;
  final Future<void> Function(LibrarySong song, int queueIndex)
  onPlayQueueTrack;
  final Future<void> Function(BuildContext context, LibrarySong song)
  onOpenAddToPlaylist;
  final Future<void> Function(Offset position, LibrarySong song, int queueIndex)
  onOpenContextMenu;
  final void Function(int queueIndex, LibrarySong song) onRemoveQueueIndex;

  @override
  ConsumerState<NowPlayingGallery> createState() => _NowPlayingGalleryState();
}

class _NowPlayingGalleryState extends ConsumerState<NowPlayingGallery> {
  late _GalleryQueueIndex _queue = _GalleryQueueIndex(widget.queueIds);
  int? _lastEmptiedSongId;

  @override
  void didUpdateWidget(covariant NowPlayingGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(widget.queueIds, oldWidget.queueIds)) {
      _queue = _GalleryQueueIndex(widget.queueIds);
    }
    if (oldWidget.queueIds.length == 1 && widget.queueIds.isEmpty) {
      _lastEmptiedSongId = oldWidget.queueIds.single;
    } else if (_lastEmptiedSongId != null &&
        widget.queueIds.isNotEmpty &&
        !widget.queueIds.contains(_lastEmptiedSongId)) {
      _lastEmptiedSongId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final content =
        widget.queueIds.isEmpty
            ? _EmptyGallery(i18n: i18n)
            : _buildGallery(i18n);

    return SizedBox.expand(child: content);
  }

  Widget _buildGallery(SmPlayerI18n i18n) {
    final queue = _queue;
    final selectedIndexes = widget.selectedIndexes;
    final touchSelection = mobileControls(context) && selectedIndexes != null;
    final playingKey =
        widget.currentVisibleIndex < 0
            ? null
            : queue.keys[widget.currentVisibleIndex];

    LibrarySong? songFor(Object key) =>
        widget.songsById[widget.queueIds[queue.positions[key]!]];
    int indexFor(Object key) => widget.queueIndexes[queue.positions[key]!];

    return NowPlayingGalleryStage(
      onFocusWindow: widget.onFocusWindow,
      albums: GalleryAlbums(
        keys: queue.keys,
        indexOf: (key) => queue.positions[key] ?? -1,
        buildAlbum: (key) {
          final song = songFor(key);
          if (song == null) return GalleryAlbum.loading(key);
          final index = indexFor(key);
          final artists = _galleryArtistNames(song, i18n);
          return GalleryAlbum(
            key: key,
            artworkPath: song.thumbnailPath,
            title: song.title,
            trackTitle: song.title,
            artist: artists.join(i18n.t('common.artistSeparator')),
            artistLinks: [
              for (final artist in artists)
                (
                  name: artist,
                  onPressed: () => context.go(_galleryArtistLocation(artist)),
                ),
            ],
            favorite: song.favorite,
            onPlay:
                key == playingKey
                    ? ref.read(mediaControlControllerProvider).onTogglePlayPause
                    : canPlayLibrarySong(song)
                    ? () => widget.onPlayQueueTrack(song, index)
                    : null,
            onToggleFavorite:
                selectedIndexes == null
                    ? () => setSongsFavoriteFromControl(ref, [
                      song.id,
                    ], !song.favorite)
                    : null,
            selection:
                selectedIndexes == null
                    ? null
                    : (
                      checked: selectedIndexes.contains(index),
                      onToggle: () => widget.onToggleSelection(index),
                    ),
            playing: key == playingKey ? widget.isPlaying : null,
          );
        },
      ),
      playingAlbumKey: playingKey,
      initialDropKey:
          _lastEmptiedSongId != null && !MediaQuery.disableAnimationsOf(context)
              ? (_lastEmptiedSongId!, 0)
              : null,
      locateRevision: widget.locateRevision,
      i18n: i18n,
      buildSubtitle: (album) => _GallerySongMetadata(song: songFor(album.key)!),
      onDismissCover:
          touchSelection
              ? null
              : (album) => widget.onRemoveQueueIndex(
                indexFor(album.key),
                songFor(album.key)!,
              ),
      onCoverMenu:
          touchSelection
              ? null
              : (album, position) => widget.onOpenContextMenu(
                position,
                songFor(album.key)!,
                indexFor(album.key),
              ),
      buildCoverActions: (album, hovered) {
        final song = songFor(album.key)!;
        final current = album.playing != null;
        final showPause = album.playing == true;
        return _GalleryCoverControls(
          hovered: hovered,
          current: current,
          playing: showPause,
          selectionMode: album.selection != null,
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
                onPressed: album.onPlay,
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
}

String _galleryArtistLocation(String artist) =>
    Uri(path: '/artists', queryParameters: {'artist': artist}).toString();

List<String> _galleryArtistNames(LibrarySong song, SmPlayerI18n i18n) {
  final names = songArtists(song);
  return names.isEmpty ? [i18n.t('common.artistUnknown')] : names;
}

class _GallerySongMetadata extends StatelessWidget {
  const _GallerySongMetadata({required this.song});

  final LibrarySong song;

  @override
  Widget build(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final separatorStyle = theme.textTheme.bodyLarge?.copyWith(color: color);
    final artists = _galleryArtistNames(song, i18n);
    final album = displayAlbum(song, i18n);
    final linkStyle = songMetadataLinkStyle(
      context,
      color: color,
      textStyle: theme.textTheme.bodyLarge,
      minimumSize: const Size(0, 24),
    );

    Widget link(String name, String location) => TextButton(
      style: linkStyle,
      onPressed: () => context.go(location),
      child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (index, artist) in artists.indexed) ...[
              if (index > 0)
                Text(i18n.t('common.artistSeparator'), style: separatorStyle),
              link(artist, _galleryArtistLocation(artist)),
            ],
            Text(' · ', style: separatorStyle),
            link(album, albumDetailLocation(album)),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          formatDuration(song.duration.toDouble()),
          style: theme.textTheme.bodySmall?.copyWith(color: color),
        ),
      ],
    );
  }
}

class _GalleryCoverControls extends StatelessWidget {
  const _GalleryCoverControls({
    required this.hovered,
    required this.current,
    required this.playing,
    required this.selectionMode,
    required this.actions,
  });

  final ValueListenable<bool> hovered;
  final bool current;
  final bool playing;
  final bool selectionMode;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final touch = switch (Theme.of(context).platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => true,
      _ => false,
    };
    if (touch) return Center(child: selectionMode ? null : actions);
    return ValueListenableBuilder(
      valueListenable: hovered,
      child: actions,
      builder:
          (context, hovered, actions) => Center(
            child:
                hovered && !selectionMode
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

// Page eviction changes metadata availability, never the order of the queue.
class _GalleryQueueIndex {
  _GalleryQueueIndex(List<int> ids) {
    final occurrences = <int, int>{};
    for (final id in ids) {
      final occurrence = occurrences[id] ?? 0;
      occurrences[id] = occurrence + 1;
      final key = (id, occurrence);
      positions[key] = keys.length;
      keys.add(key);
    }
  }

  final keys = <Object>[];
  final positions = <Object, int>{};
}
