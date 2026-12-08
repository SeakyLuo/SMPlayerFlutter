part of 'library_providers.dart';

final libraryDirectoryWindowsProvider = AsyncNotifierProvider.autoDispose
    .family<LibraryDirectoryWindows, LibraryContentData, LibraryDataQuery>(
      LibraryDirectoryWindows.new,
    );

// A resubscription can share a read, but a catalog change requires fresh data.
final _directoryReadsProvider = Provider(
  (ref) => <(LibraryDataQuery, Object), Future<LibraryContentData>>{},
);

class LibraryDirectoryWindows
    extends
        AutoDisposeFamilyAsyncNotifier<LibraryContentData, LibraryDataQuery> {
  final _windows = <(String, int), Map<int, LibrarySong>>{};
  var _generation = 0;
  Future<void>? _request;
  @override
  Future<LibraryContentData> build(LibraryDataQuery query) async {
    final generation = ++_generation;
    ref.onDispose(() => _generation++);
    final revision = ref.watch(
      libraryQueryInvalidationProvider((
        LibraryQueryKind.folders,
        query.source,
      )),
    );
    retainLibraryQuery(ref);
    _windows.clear();
    final page = await _readDirectory(query, revision);
    if (generation == _generation) {
      for (final entry in query.directWindows.entries)
        _windows[(entry.key, entry.value)] =
            page.folderSongRows[entry.key] ?? const {};
      await ref.read(libraryLoadedDataProvider.notifier).publish(page, query);
    }
    return page;
  }

  Future<LibraryContentData> _readDirectory(
    LibraryDataQuery query,
    Object revision,
  ) {
    final reads = ref.read(_directoryReadsProvider);
    final key = (query, revision);
    return reads.putIfAbsent(key, () {
      final repository = ref.read(libraryRepositoryProvider);
      return repository.queryLibrary(query).whenComplete(() {
        reads.remove(key);
      });
    });
  }

  Future<bool> loadWindow(String path, int offset) async {
    final generation = _generation;
    if (state.isLoading) {
      try {
        await future;
      } catch (_) {
        return false;
      }
    }
    while (_request != null) {
      await _request!;
      if (generation != _generation || state.hasError) return false;
    }
    if (generation != _generation || state.hasError) return false;

    final key = (path, offset);
    if (_windows.containsKey(key)) return true;

    final request = _readWindow(path, offset, generation);
    _request = request;
    try {
      await request;
      return generation == _generation && !state.hasError;
    } finally {
      if (identical(_request, request)) _request = null;
    }
  }

  Future<void> _readWindow(String path, int offset, int generation) async {
    try {
      final page = await _readDirectory(
        LibraryDataQuery(
          LibraryQueryKind.folders,
          source: arg.source,
          directWindows: {path: offset},
          order: arg.order,
          descending: arg.descending,
          libraryIndex: arg.libraryIndex,
          text: arg.text,
        ),
        ref.read(
          libraryQueryInvalidationProvider((
            LibraryQueryKind.folders,
            arg.source,
          )),
        ),
      );
      if (generation != _generation) return;
      _windows[(path, offset)] = page.folderSongRows[path] ?? const {};
      if (_windows.length > 3) _windows.remove(_windows.keys.first);
      final rows = <String, Map<int, LibrarySong>>{};
      for (final entry in _windows.entries) {
        rows.putIfAbsent(entry.key.$1, () => {}).addAll(entry.value);
      }
      final next = state.requireValue.withPage(
        folderSongRows: rows,
        songs: rows.values.expand((rows) => rows.values).toList(),
        songFolderPaths: {
          if (arg.source != 'local')
            for (final entry in rows.entries)
              for (final song in entry.value.values) song.id: entry.key,
        },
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
