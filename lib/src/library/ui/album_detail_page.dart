import 'album_cover_hero.dart';
import 'library_scope_access.dart';
import '../../remote/music_source_providers.dart';
import 'package:smplayer_flutter/src/library/ui/library_load_failure.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/data/library_models.dart';
import 'package:smplayer_flutter/src/library/data/library_providers.dart';
import 'package:smplayer_flutter/src/library/ui/album_artwork_dialog.dart';
import 'package:smplayer_flutter/src/library/ui/artists_page_model.dart';
import 'package:smplayer_flutter/src/library/ui/headered_playlist_control.dart';
import 'package:smplayer_flutter/src/library/ui/headered_playlist_model.dart';
import 'package:smplayer_flutter/src/library/ui/library_page_actions.dart';
import 'package:smplayer_flutter/src/library/ui/song_display_helpers.dart'
    as song_display;
import 'package:smplayer_flutter/src/playback/media_control_provider.dart';
import 'package:smplayer_flutter/src/playback/playback_queue_actions.dart';

class AlbumDetailPage extends ConsumerStatefulWidget {
  const AlbumDetailPage({
    super.key,
    required this.albumName,
    this.coverTransition,
    this.unknownArtistGroup,
  });

  final String albumName;
  final String? unknownArtistGroup;
  final AlbumCoverTransition? coverTransition;

  @override
  ConsumerState<AlbumDetailPage> createState() => _AlbumDetailPageState();
}

class _AlbumDetailPageState extends ConsumerState<AlbumDetailPage> {
  var _showArtworkDialog = false;
  String? _recordedBrowseAlbum;

  void _recordBrowseAfterFrame(String albumName) {
    if (_recordedBrowseAlbum == albumName) {
      return;
    }
    _recordedBrowseAlbum = albumName;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _recordedBrowseAlbum != albumName) {
        return;
      }
      unawaited(_recordBrowse(albumName));
    });
  }

  Future<void> _recordBrowse(String albumName) async {
    await ref
        .read(recentBrowsesProvider.notifier)
        .recordBrowse(RecentBrowseType.album, albumName);
  }

  @override
  Widget build(BuildContext context) {
    if (!TickerMode.valuesOf(context).enabled) return const SizedBox.shrink();
    final i18nValue = ref.watch(smPlayerI18nProvider);
    final pageQuery = LibraryDataQuery(
      LibraryQueryKind.album,
      limit: 200,
      unknownAlbumArtistGroups: [
        if (widget.unknownArtistGroup case final group?) group,
      ],
      album:
          widget.unknownArtistGroup != null ||
                  widget.albumName ==
                      context.smPlayerI18n.t('common.albumUnknown')
              ? ''
              : widget.albumName,
    );
    listenLibraryPageFailure(ref, pageQuery);
    final snapshotValue = ref.watch(browsingLibraryPageProvider(pageQuery));
    final favoriteOverrides = ref.watch(libraryFavoriteOverridesProvider);
    final songOverrides = ref.watch(librarySongOverridesProvider);

    if ((i18nValue.isLoading && !i18nValue.hasValue) ||
        (snapshotValue.isLoading && !snapshotValue.hasValue)) {
      return HeaderedPlaylistLoadingState(
        type: HeaderedPlaylistType.album,
        coverTransition: widget.coverTransition,
      );
    }

    final i18n = i18nValue.valueOrNull;
    if (i18n == null) {
      return const _AlbumDetailPanel(child: SizedBox.shrink());
    }

    return SmPlayerI18nScope(
      i18n: i18n,
      child: snapshotValue.when(
        skipLoadingOnReload: true,
        loading:
            () => HeaderedPlaylistLoadingState(
              type: HeaderedPlaylistType.album,
              coverTransition: widget.coverTransition,
            ),
        error:
            (_, _) => _AlbumDetailPanel(
              child: LibraryLoadFailure.forQuery(ref, pageQuery),
            ),
        data: (rawSnapshot) {
          final snapshot = applyLibraryFavoriteOverrides(
            rawSnapshot,
            favoriteOverrides,
            songOverrides,
            ref.watch(libraryPlaylistOverridesProvider),
            ref.watch(libraryDeletedPlaylistIdsProvider),
            ref.watch(libraryPlaylistOrderProvider),
          );
          final routeAlbumName =
              widget.unknownArtistGroup == null
                  ? widget.albumName
                  : i18n.t('common.albumUnknown');
          final albumSongs =
              snapshot.songs
                  .where(
                    (song) =>
                        song_display.displayAlbum(song, i18n) == routeAlbumName,
                  )
                  .toList()
                ..sort(
                  (left, right) => compareArtistText(left.title, right.title),
                );
          if (albumSongs.isEmpty && snapshotValue.isLoading) {
            return HeaderedPlaylistLoadingState(
              type: HeaderedPlaylistType.album,
              coverTransition: widget.coverTransition,
            );
          }
          if (albumSongs.isEmpty && snapshotValue.hasError) {
            return _AlbumDetailPanel(
              child: LibraryLoadFailure.forQuery(ref, pageQuery),
            );
          }
          if (routeAlbumName.isEmpty || albumSongs.isEmpty) {
            return _AlbumDetailPanel(
              child: _AlbumDetailEmptyState(
                title: i18n.t('collection.albumNotFound'),
                message: i18n.t('collection.albumNotFoundCopy'),
              ),
            );
          }
          final preferenceAlbumId = song_display.canonicalAlbumName(
            albumSongs.first,
          );

          _recordBrowseAfterFrame(routeAlbumName);

          final mediaControl = ref.watch(
            mediaControlControllerProvider.select(
              (controller) => (
                trackId: controller.state.track.id,
                isPlaying: controller.state.isPlaying,
              ),
            ),
          );
          final artworkSong =
              albumSongs
                  .where((song) => song.thumbnailPath.isNotEmpty)
                  .firstOrNull ??
              albumSongs.first;
          final artworkUrl = artworkSong.thumbnailPath;

          return Stack(
            children: [
              HeaderedPlaylistControl(
                type: HeaderedPlaylistType.album,
                query: pageQuery,
                page: snapshot,
                routeLocation: GoRouterState.of(context).uri.toString(),
                title:
                    widget.unknownArtistGroup == null
                        ? routeAlbumName
                        : '$routeAlbumName · ${song_display.displayArtists(albumSongs.first, i18n)}',
                songs: albumSongs,
                selectedTrackId: mediaControl.trackId,
                isPlaying: mediaControl.isPlaying,
                playlists: snapshot.playlists,
                favoritePlaylistId: snapshot.favoritePlaylistId,
                artworkUrl: artworkUrl,
                coverTransition: widget.coverTransition,
                showAlbum: false,
                canEditArtwork: true,
                canSetPreferred: widget.unknownArtistGroup == null,
                preferenceType: 'album',
                preferenceItemId: preferenceAlbumId,
                onPlayTrack: (trackId, queueSongIds) {
                  _playTrack(ref, snapshot, i18n, trackId, queueSongIds);
                },
                onMoveToMusicOrPlay: (songId) {
                  insertOrPlayNowPlayingSong(
                    ref: ref,
                    snapshot: snapshot,
                    i18n: i18n,
                    songId: songId,
                  );
                },
                onPlayNext: (songId) {
                  _playNext(context, ref, snapshot, songId);
                },
                onTogglePlayPause:
                    ref.read(mediaControlControllerProvider).onTogglePlayPause,
                onAddSongToPlaylist: (playlistId, songId) {
                  unawaited(addSongsToPlaylist(ref, playlistId, [songId]));
                },
                onAddSongsToPlaylist: (playlistId, songIds) {
                  unawaited(addSongsToPlaylist(ref, playlistId, songIds));
                },
                onToggleFavorite: (songId, favorite) async {
                  await setSongsFavoriteFromControl(ref, [songId], favorite);
                },
                onRecordPlay: () {
                  unawaited(recordRecentAlbumPlayback(ref, routeAlbumName));
                },
                onSetPreferred: (level) async {
                  await ref
                      .read(libraryRepositoryProvider)
                      .addPreferenceItem(
                        'album',
                        preferenceAlbumId,
                        getAlbumPreferenceDisplayName(
                          routeAlbumName,
                          albumSongs,
                          i18n,
                        ),
                        level,
                      );
                },
                onEditArtwork: () {
                  setState(() {
                    _showArtworkDialog = true;
                  });
                },
                onArtistClick: (artist) {
                  context.go(
                    '/artists?artist=${Uri.encodeQueryComponent(artist)}',
                  );
                },
                onAlbumClick: (album) {
                  context.go(
                    '/albums?album=${Uri.encodeQueryComponent(album)}',
                  );
                },
              ),
              if (_showArtworkDialog)
                AlbumArtworkDialog(
                  albumName: routeAlbumName,
                  artworkUrl: artworkUrl,
                  songId: artworkSong.id,
                  albumQuery:
                      widget.unknownArtistGroup == null ? null : pageQuery,
                  onClose: () {
                    setState(() {
                      _showArtworkDialog = false;
                    });
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AlbumDetailPanel extends StatelessWidget {
  const _AlbumDetailPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: SizedBox.expand(child: child),
    );
  }
}

class _AlbumDetailEmptyState extends StatelessWidget {
  const _AlbumDetailEmptyState({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _AlbumDetailColors.emptyStateSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _AlbumDetailColors.emptyStateBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: _AlbumDetailColors.textStrong,
                fontSize: 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Text(
                message,
                style: const TextStyle(
                  color: _AlbumDetailColors.textMuted,
                  fontSize: 14,
                  height: 1.65,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlbumDetailColors {
  const _AlbumDetailColors._();

  static const textStrong = Color(0xff111827);
  static const textMuted = Color(0xff5b697a);
  static const emptyStateSurface = Color(0x94ffffff);
  static const emptyStateBorder = Color(0x94ffffff);
}

void _playTrack(
  WidgetRef ref,
  LibraryContentData snapshot,
  SmPlayerI18n i18n,
  int trackId,
  List<int> queueSongIds,
) {
  replaceNowPlayingQueueAndPlayIndex(
    ref: ref,
    snapshot: snapshot,
    i18n: i18n,
    songIds: queueSongIds,
    queueIndex: queueSongIds.indexOf(trackId),
  );
}

void _playNext(
  BuildContext context,
  WidgetRef ref,
  LibraryContentData snapshot,
  int songId,
) {
  final previousSongIds = currentNowPlayingSongIds(ref, snapshot);
  final queueSongIds = previousSongIds.toList();
  final insertIndex = insertIndexAfterCurrentOccurrence(
    ref.read(mediaControlControllerProvider).state,
    queueSongIds,
  );
  queueSongIds.insert(insertIndex, songId);
  setNowPlayingQueue(ref, queueSongIds);
  final songsById = {for (final song in snapshot.songs) song.id: song};
  showPlayNextUndoNotification(
    context: context,
    i18n: context.smPlayerI18n,
    songTitle: songsById[songId]!.title,
    onUndo: () {
      setNowPlayingQueue(ref, previousSongIds);
    },
  );
}
