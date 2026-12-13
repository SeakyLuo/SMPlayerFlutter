import 'library_scope_access.dart';
import 'package:smplayer_flutter/src/library/ui/library_load_failure.dart';
import '../../remote/music_source_providers.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/data/library_models.dart';
import 'package:smplayer_flutter/src/library/data/library_providers.dart';
import 'package:smplayer_flutter/src/library/ui/headered_playlist_control.dart';
import 'package:smplayer_flutter/src/library/ui/library_page_actions.dart';
import 'package:smplayer_flutter/src/playback/media_control_provider.dart';
import 'package:smplayer_flutter/src/playback/playback_queue_actions.dart';

class MyFavoritesPage extends ConsumerWidget {
  const MyFavoritesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!TickerMode.valuesOf(context).enabled) return const SizedBox.shrink();
    final i18nValue = ref.watch(smPlayerI18nProvider);
    final local =
        ref.watch(selectedLibraryDataSourceProvider).source.deviceId == 'local';
    final pageQuery = LibraryDataQuery(
      LibraryQueryKind.favorites,
      limit: 200,
      usePlaylistOrder: local,
    );
    const indexQuery = LibraryDataQuery(LibraryQueryKind.playlistIndex);
    final index =
        local ? ref.watch(libraryPageQueryProvider(indexQuery)) : null;
    listenLibraryPageFailure(ref, pageQuery);
    final snapshotValue = ref.watch(browsingLibraryPageProvider(pageQuery));
    final favoriteOverrides = ref.watch(libraryFavoriteOverridesProvider);
    final songOverrides = ref.watch(librarySongOverridesProvider);

    if (index != null && !index.hasValue && index.hasError) {
      return LibraryLoadFailure.forQuery(ref, indexQuery);
    }
    if ((index != null && !index.hasValue) ||
        (i18nValue.isLoading && !i18nValue.hasValue) ||
        (snapshotValue.isLoading && !snapshotValue.hasValue)) {
      return const HeaderedPlaylistLoadingState(
        type: HeaderedPlaylistType.favorites,
      );
    }

    final i18n = i18nValue.valueOrNull;
    if (i18n == null) {
      return const _FavoritesPagePanel(child: SizedBox.shrink());
    }

    return snapshotValue.when(
      skipLoadingOnReload: true,
      loading:
          () => const HeaderedPlaylistLoadingState(
            type: HeaderedPlaylistType.favorites,
          ),
      error:
          (_, _) => _FavoritesPagePanel(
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
        final favoritesPlaylist =
            snapshot.playlists
                .where((playlist) => playlist.id == snapshot.favoritePlaylistId)
                .firstOrNull;
        final favoriteSongIdSet =
            favoritesPlaylist?.songIds.toSet() ??
            snapshot.songs
                .where((song) => song.favorite)
                .map((song) => song.id)
                .toSet();
        final songsById = {for (final song in snapshot.songs) song.id: song};
        final songs =
            favoriteSongIdSet
                .map((songId) => songsById[songId])
                .whereType<LibrarySong>()
                .toList();
        final mediaControl = ref.watch(
          mediaControlControllerProvider.select(
            (controller) => (
              trackId: controller.state.track.id,
              isPlaying: controller.state.isPlaying,
            ),
          ),
        );
        final artworkUrl =
            songs
                .where((song) => song.thumbnailPath.isNotEmpty)
                .map((song) => song.thumbnailPath)
                .firstOrNull ??
            '';

        return SmPlayerI18nScope(
          i18n: i18n,
          child: HeaderedPlaylistControl(
            key: const ValueKey('HeaderedPlaylist.Favorites'),
            type: HeaderedPlaylistType.favorites,
            query: pageQuery,
            page: snapshot,
            routeLocation: '/favorites',
            title: i18n.t('common.myFavorites'),
            songs: songs,
            selectedTrackId: mediaControl.trackId,
            isPlaying: mediaControl.isPlaying,
            playlists: snapshot.playlists,
            favoritePlaylistId: snapshot.favoritePlaylistId,
            artworkUrl: artworkUrl,
            removable: true,
            showAlbum: true,
            canClear: songs.isNotEmpty,
            canSetPreferred: true,
            sortCriterion:
                favoritesPlaylist?.sortCriterion ?? PlaylistSortCriterion.title,
            preferenceType: 'my-favorites',
            preferenceItemId: '6',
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
            onPlayNext: (song) {
              _playNext(context, ref, snapshot, song);
            },
            onTogglePlayPause:
                ref.read(mediaControlControllerProvider).onTogglePlayPause,
            onAddSongToPlaylist: (playlistId, songId) {
              unawaited(
                addSongsToPlaylistFromControl(ref, playlistId, [songId]),
              );
            },
            onAddSongsToPlaylist: (playlistId, songIds) {
              unawaited(
                addSongsToPlaylistFromControl(ref, playlistId, songIds),
              );
            },
            onRemoveSongs: (songIds) async {
              await setSongsFavorite(ref, songIds, false);
            },
            onClear: () async {
              final songIds = await ref
                  .read(selectedLibraryDataSourceProvider)
                  .resolveSongIds(
                    const LibraryDataQuery(LibraryQueryKind.favorites),
                  );
              await setSongsFavorite(ref, songIds, false);
            },
            onSetPreferred: (level) async {
              await ref
                  .read(libraryRepositoryProvider)
                  .addPreferenceItem(
                    'my-favorites',
                    '6',
                    i18n.t('common.myFavorites'),
                    level,
                  );
            },
            onSortSongs:
                !local
                    ? null
                    : (songIds, sortCriterion) async {
                      final playlist = favoritesPlaylist!;
                      final order = mergeVisiblePlaylistOrder(
                        playlist.songIds,
                        songIds,
                      );
                      await ref
                          .read(libraryRepositoryProvider)
                          .reorderPlaylistSongs(
                            playlist.id,
                            order,
                            sortCriterion,
                          );
                      if (!context.mounted) return;
                      ref
                          .read(libraryPagedQueryProvider(pageQuery).notifier)
                          .resetForSort();
                      patchLibraryPlaylistOverride(
                        ref,
                        playlist.copyWith(
                          songIds: order,
                          sortCriterion: sortCriterion,
                        ),
                      );
                      ref.invalidate(
                        libraryQueryInvalidationProvider((
                          LibraryQueryKind.favorites,
                          'local',
                        )),
                      );
                      await ref.read(
                        libraryPagedQueryProvider(pageQuery).future,
                      );
                    },
            onArtistClick: (artist) {
              context.go('/artists?artist=${Uri.encodeQueryComponent(artist)}');
            },
            onAlbumClick: (album) {
              context.go('/albums?album=${Uri.encodeQueryComponent(album)}');
            },
            onToggleFavorite: (songId, favorite) async {
              await setSongsFavoriteFromControl(ref, [songId], favorite);
            },
          ),
        );
      },
    );
  }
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
  LibrarySong song,
) {
  playSongNextWithUndo(
    context: context,
    ref: ref,
    i18n: context.smPlayerI18n,
    persistedSongIds: snapshot.nowPlaying.songIds,
    songId: song.id,
    songTitle: song.title,
  );
}

class _FavoritesPagePanel extends StatelessWidget {
  const _FavoritesPagePanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(child: child);
  }
}
