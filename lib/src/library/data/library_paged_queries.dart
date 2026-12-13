part of 'library_providers.dart';

final libraryPagedQueryProvider = AsyncNotifierProvider.autoDispose
    .family<LibraryPagedQuery, LibraryContentData, LibraryDataQuery>(
      LibraryPagedQuery.new,
    );

class LibraryPagedQuery
    extends
        AutoDisposeFamilyAsyncNotifier<LibraryContentData, LibraryDataQuery> {
  var _generation = 0;
  var _visibleOffset = 0;
  var _visibleIndex = 0;
  var _resetForSort = false;
  final _pages = <int, Map<int, LibrarySong>>{};
  late final _requests = LibraryWindowRequests(_loadWindow);

  @override
  Future<LibraryContentData> build(LibraryDataQuery query) async {
    final generation = ++_generation;
    ref.onDispose(() {
      _generation++;
      _requests.clear();
    });
    ref.watch(libraryQueryInvalidationProvider((query.kind, query.source)));
    _watchLibraryCollectionQuery(ref, query);
    if (query.kind == LibraryQueryKind.playlists && query.playlistId != null) {
      ref.watch(
        libraryPlaylistQueryInvalidationProvider((
          query.source,
          query.playlistId!,
        )),
      );
    }
    final playlistOverrides = ref.read(libraryPlaylistOverridesProvider);
    final previous = _resetForSort ? null : state.valueOrNull;
    _resetForSort = false;
    final previousIndex = _visibleIndex;
    final anchor = previous?.songRows[previousIndex]?.id;
    _pages.clear();
    _requests.clear();
    final offset = previous == null ? query.offset : _visibleOffset;
    final raw = await ref
        .read(libraryRepositoryProvider)
        .queryLibrary(query.withPage(offset: offset, anchorSongId: anchor));
    final page = raw.withPage(
      anchorShift:
          previous == null
              ? 0
              : (raw.anchorIndex ?? previousIndex) - previousIndex,
      anchorRevision: generation,
    );
    if (_generation == generation) {
      if (page.playlists.isNotEmpty &&
          identical(
            playlistOverrides,
            ref.read(libraryPlaylistOverridesProvider),
          )) {
        final ids = page.playlists.map((list) => list.id).toSet();
        ref.read(libraryPlaylistOverridesProvider.notifier).state = {
          ...playlistOverrides,
        }..removeWhere((id, _) => ids.contains(id));
      }
      _visibleOffset = page.pageOffset;
      _visibleIndex = page.anchorIndex ?? previousIndex;
      _pages[page.pageOffset] = page.songRows;
      await ref.read(libraryLoadedDataProvider.notifier).publish(page, query);
      if (_generation == generation) retainLibraryQuery(ref);
    }
    return page;
  }

  // A deliberate reorder starts at the beginning, without following the old song.
  void resetForSort() {
    _resetForSort = true;
    _visibleIndex = 0;
  }

  bool hasWindow(int rowIndex) {
    final size = arg.limit!;
    return _pages.containsKey(rowIndex ~/ size * size);
  }

  Future<void> loadWindow(int rowIndex) async {
    final current = state.valueOrNull;
    if (current == null || current.totalSongCount == 0) return;
    final size = arg.limit!;
    final index = rowIndex.clamp(0, current.totalSongCount - 1);
    _visibleIndex = index;
    _visibleOffset = index ~/ size * size;
    await _requests.request(index);
  }

  Future<void> _loadWindow(int index) async {
    final current = state.valueOrNull;
    if (current == null || state.isLoading || state.hasError) return;

    final size = arg.limit!;
    final offset = index ~/ size * size;
    final generation = _generation;
    await _readPage(offset, generation);

    // A newer viewport supersedes any speculative fetch for this viewport.
    if (generation != _generation || state.hasError || index != _visibleIndex) {
      return;
    }
    final next = offset + size;
    if (shouldPrefetchLibraryWindow(
      index,
      size,
      state.requireValue.totalSongCount,
      (row) => _pages.containsKey(row),
    )) {
      await _readPage(next, generation);
    }
  }

  Future<void> _readPage(int offset, int generation) async {
    if (_pages.containsKey(offset)) return;
    try {
      final page = await ref
          .read(libraryRepositoryProvider)
          .queryLibrary(arg.withPage(offset: offset));
      if (generation != _generation) return;
      _pages[page.pageOffset] = page.songRows;
      final keep =
          _pages.keys.toList()..sort(
            (a, b) => (a - _visibleOffset).abs().compareTo(
              (b - _visibleOffset).abs(),
            ),
          );
      final retained = keep.take(3).toSet();
      _pages.removeWhere((key, _) => !retained.contains(key));
      final rows = <int, LibrarySong>{
        for (final page in _pages.values) ...page,
      };
      final positions = rows.keys.toList()..sort();
      if (!state.hasValue) return;
      final current = state.requireValue;
      final next = current.withPage(
        songs: [for (final position in positions) rows[position]!],
        songRows: rows,
        totalSongCount: page.totalSongCount,
        totalDuration: page.totalDuration,
      );
      state = AsyncData(next);
      await ref.read(libraryLoadedDataProvider.notifier).publish(next, arg);
    } catch (error, stack) {
      if (generation == _generation) {
        state = AsyncError<LibraryContentData>(
          error,
          stack,
        ).copyWithPrevious(state);
      }
    }
  }
}
