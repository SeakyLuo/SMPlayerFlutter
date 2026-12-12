part of 'albums_page.dart';

typedef _AlbumsLibraryDataRequest =
    ({
      LibraryContentData snapshot,
      Map<int, LibrarySong> songOverrides,
      SmPlayerI18n i18n,
    });

class _AlbumsLibraryData {
  const _AlbumsLibraryData({
    required this.snapshot,
    required this.albums,
    required this.songsById,
  });

  final LibraryContentData snapshot;
  final List<AlbumView> albums;
  final Map<int, LibrarySong> songsById;
}

final _albumsLibraryDataProvider = Provider.autoDispose.family<
  _AlbumsLibraryData,
  _AlbumsLibraryDataRequest
>((ref, request) {
  final snapshot = applyLibraryFavoriteOverrides(
    request.snapshot,
    const {},
    request.songOverrides,
    ref.watch(libraryPlaylistOverridesProvider),
    ref.watch(libraryDeletedPlaylistIdsProvider),
    ref.watch(libraryPlaylistOrderProvider),
  );
  return _AlbumsLibraryData(
    snapshot: snapshot,
    albums: [
      for (final item in snapshot.albumSummaries)
        AlbumView(
          name:
              item.name.isEmpty
                  ? request.i18n.t('common.albumUnknown')
                  : item.name,
          rawName: item.name,
          unknownArtistGroup: item.unknownArtistGroup,
          artist:
              item.artists.isEmpty || item.artists.first.isEmpty
                  ? request.i18n.t('common.artistUnknown')
                  : item.unknownArtistGroup == null
                  ? item.artists.first
                  : item.artists.join(request.i18n.t('common.artistSeparator')),
          artists: [
            for (final artist in item.artists)
              artist.isEmpty ? request.i18n.t('common.artistUnknown') : artist,
          ],
          songs: const [],
          duration: item.duration,
          artworkSong: null,
          artworkPath: item.artworkPath,
          summarySongCount: item.songCount,
        ),
    ],
    songsById: {for (final song in snapshot.songs) song.id: song},
  );
});

typedef _VisibleAlbumsRequest =
    ({
      List<AlbumView> albums,
      AlbumSortCriterion criterion,
      String searchQuery,
      bool reverse,
      LibraryIndex libraryIndex,
    });

const _minimumAlbumsForSections = 20;

class _VisibleAlbumsData {
  const _VisibleAlbumsData({
    required this.albums,
    required this.sections,
    required this.indexKeys,
  });

  final List<AlbumView> albums;
  final Map<String, List<AlbumView>> sections;
  final List<String> indexKeys;
}

final _visibleAlbumsProvider = Provider.autoDispose
    .family<_VisibleAlbumsData, _VisibleAlbumsRequest>((ref, request) {
      final baseAlbums =
          request.searchQuery.trim().isEmpty
              ? sortAlbums(
                request.albums,
                request.criterion,
                libraryIndex: request.libraryIndex,
              )
              : searchAlbums(request.albums, request.searchQuery);
      final albums =
          request.reverse ? baseAlbums.reversed.toList() : baseAlbums;
      if (albums.length < _minimumAlbumsForSections) {
        return _VisibleAlbumsData(
          albums: albums,
          sections: const {},
          indexKeys: const [],
        );
      }

      final keys = libraryQuickJumpKeys(index: request.libraryIndex);
      final indexKeys = request.reverse ? keys.reversed.toList() : keys;
      final grouped = <String, List<AlbumView>>{};
      for (final album in albums) {
        final key = _albumIndexBucket(
          album,
          request.criterion,
          libraryIndex: request.libraryIndex,
        );
        (grouped[key] ??= []).add(album);
      }
      return _VisibleAlbumsData(
        albums: albums,
        sections: {
          for (final key in indexKeys)
            if (grouped.containsKey(key)) key: grouped[key]!,
        },
        indexKeys: indexKeys,
      );
    });

typedef _AlbumSearchSuggestionsRequest =
    ({List<AlbumView> albums, String searchDraft});

final _albumSearchSuggestionsProvider = Provider.autoDispose
    .family<List<String>, _AlbumSearchSuggestionsRequest>((ref, request) {
      if (request.searchDraft.trim().isEmpty) {
        return const [];
      }
      return searchAlbums(
        request.albums,
        request.searchDraft,
      ).map((album) => album.name).toSet().take(8).toList();
    });

extension _AlbumSummaryActions on _AlbumsPageState {
  Future<void> _playAlbumSummary(AlbumView album, {bool shuffle = false}) {
    final source = ref.read(selectedLibraryDataSourceProvider);
    return runMusicShareAction(
      context,
      showLoading: source.source.deviceId != 'local',
      () async {
        final ids = await source.resolveSongIds(album.collectionQuery);
        if (!mounted ||
            ref.read(selectedLibraryDataSourceProvider).source != source.source)
          return;
        if (ids.isEmpty) {
          showAppNotification(
            context: context,
            message: context.smPlayerI18n.t('random.noPlayableSongs'),
          );
          return;
        }
        await recordRecentAlbumPlayback(ref, album.name);
        if (mounted) await _playSongIds(ids, shuffle: shuffle);
      },
    );
  }
}
