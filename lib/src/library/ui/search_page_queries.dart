part of 'search_page.dart';

final _searchIndexProvider = FutureProvider.autoDispose.family<
  LibraryContentData,
  LibraryDataQuery
>((ref, query) async {
  var active = true;
  ref.onDispose(() => active = false);
  ref.watch(
    libraryQueryInvalidationProvider((
      LibraryQueryKind.artistIndex,
      query.source,
    )),
  );
  ref.watch(
    libraryQueryInvalidationProvider((
      LibraryQueryKind.albumIndex,
      query.source,
    )),
  );
  ref.watch(
    libraryQueryInvalidationProvider((
      LibraryQueryKind.directoryIndex,
      query.source,
    )),
  );
  ref.watch(
    libraryQueryInvalidationProvider((
      LibraryQueryKind.playlistIndex,
      query.source,
    )),
  );
  final source = ref
      .read(libraryRepositoryProvider)
      .dataSource(LibrarySource.fromDevice(query.source));
  final (artists, albums, directories, lists) =
      await (
        source.query(
          LibraryDataQuery(LibraryQueryKind.artistIndex, folder: query.folder),
        ),
        source.query(
          LibraryDataQuery(LibraryQueryKind.albumIndex, folder: query.folder),
        ),
        source.query(const LibraryDataQuery(LibraryQueryKind.directoryIndex)),
        source.query(const LibraryDataQuery(LibraryQueryKind.playlistIndex)),
      ).wait;
  if (active) retainLibraryQuery(ref);
  return directories
      .withPlaylists(lists.playlists)
      .withPage(
        artistSummaries: artists.artistSummaries,
        albumSummaries: albums.albumSummaries,
      );
});

extension _SearchQueries on _SearchPageState {
  LibraryDataQuery _queryForSongs(String source, String? folder) {
    final criterion = _settings.searchSongsCriterion;
    final order = switch (criterion) {
      SearchSortCriterion.artist => MusicLibrarySortCriterion.artist,
      SearchSortCriterion.album => MusicLibrarySortCriterion.album,
      SearchSortCriterion.duration => MusicLibrarySortCriterion.duration,
      SearchSortCriterion.playCount => MusicLibrarySortCriterion.playCount,
      SearchSortCriterion.dateAdded => MusicLibrarySortCriterion.dateAdded,
      _ => MusicLibrarySortCriterion.title,
    };
    return LibraryDataQuery(
      LibraryQueryKind.songs,
      source: source,
      text: widget.query.trim(),
      folder: folder,
      unknownArtist: context.smPlayerI18n.t('common.artistUnknown'),
      unknownAlbum: context.smPlayerI18n.t('common.albumUnknown'),
      order: order,
      descending: criterion == SearchSortCriterion.playCount,
      relevance: criterion == SearchSortCriterion.defaultCriterion,
      limit: 200,
    );
  }

  Future<List<int>> _cardIds(SearchResult card) =>
      card.scope == null
          ? Future.value(card.songIds)
          : ref
              .read(selectedLibraryDataSourceProvider)
              .resolveSongIds(card.scope!);

  Future<void> _selectSearchScope(List<String> keys, {required bool reverse}) {
    final source = ref.read(selectedLibraryDataSourceProvider);
    final query = _songQuery!;
    final lyricsQuery = _lyricsQuery;
    final filter = _activeFilter;
    return runMusicShareAction(
      context,
      showLoading:
          source.source.deviceId != 'local' &&
          (filter == SearchFilterKey.all ||
              filter == SearchFilterKey.songs ||
              filter == SearchFilterKey.lyrics),
      () async {
        final groups = await Future.wait([
          if (filter == SearchFilterKey.all || filter == SearchFilterKey.songs)
            source.resolveSongIds(query),
          if (filter == SearchFilterKey.all || filter == SearchFilterKey.lyrics)
            source.resolveSongIds(lyricsQuery!),
        ]);
        if (!mounted ||
            !_selection.multiSelect ||
            query != _songQuery ||
            lyricsQuery != _lyricsQuery ||
            filter != _activeFilter ||
            ref.read(selectedLibraryDataSourceProvider).source !=
                source.source) {
          return;
        }
        final allKeys = {
          ...keys,
          for (final ids in groups)
            for (final id in ids) 'songs:$id',
        };
        _updateSearchPageState(() {
          if (reverse) {
            _selection.reverseSelection(allKeys);
          } else {
            _selection.selectAll(allKeys);
          }
        });
      },
    );
  }

  void _accessSearchRow(int index) {
    final query = _songQuery!;
    final offset = (index + libraryWindowPrefetchRows) ~/ query.limit!;
    if (!_attemptedSongWindows.add(offset)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || query != _songQuery) return;
      unawaited(
        runMusicShareAction(context, () async {
          await ref
              .read(libraryPagedQueryProvider(query).notifier)
              .loadWindow(index);
          if (query == _songQuery) _attemptedSongWindows.remove(offset);
        }),
      );
    });
  }
}
