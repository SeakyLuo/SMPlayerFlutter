part of 'search_page.dart';

class _LyricsWindow {
  const _LyricsWindow(this.total, this.rows);
  final int total;
  final Map<int, SearchLyricsResult> rows;
}

final _lyricsWindowProvider = AsyncNotifierProvider.autoDispose
    .family<_LyricsWindowNotifier, _LyricsWindow, LibraryDataQuery>(
      _LyricsWindowNotifier.new,
    );

class _LyricsWindowNotifier
    extends AutoDisposeFamilyAsyncNotifier<_LyricsWindow, LibraryDataQuery> {
  final _pages = <int, Map<int, SearchLyricsResult>>{};
  late final _requests = LibraryWindowRequests(_loadWindow);
  var _visibleIndex = 0;
  var _generation = 0;
  @override
  Future<_LyricsWindow> build(LibraryDataQuery query) async {
    final generation = ++_generation;
    ref.onDispose(() {
      _generation++;
      _requests.clear();
    });
    ref.watch(
      libraryQueryInvalidationProvider((LibraryQueryKind.lyrics, query.source)),
    );
    _pages.clear();
    _requests.clear();
    final page = await _read(query, 0);
    if (generation == _generation) {
      _pages[0] = page.rows;
      retainLibraryQuery(ref);
    }
    return page;
  }

  Future<_LyricsWindow> _read(LibraryDataQuery query, int offset) async {
    final source = ref
        .read(libraryRepositoryProvider)
        .dataSource(LibrarySource.fromDevice(query.source));
    final page = await source.searchLyrics(
      query.text,
      folderPath: query.folder ?? '',
      offset: offset,
      order: query.relevance ? null : query.order,
    );
    final songs = {for (final song in page.songs) song.id: song};
    return _LyricsWindow(page.totalCount, {
      for (var index = 0; index < page.matches.length; index++)
        offset + index: SearchLyricsResult(
          song: songs[page.matches[index].songId]!,
          match: page.matches[index],
        ),
    });
  }

  Future<void> loadWindow(int index) {
    _visibleIndex = index;
    return _requests.request(index);
  }

  Future<void> _loadWindow(int index) async {
    if (!state.hasValue || state.isLoading || state.hasError) return;
    final size = arg.limit!;
    final offset = index ~/ size * size;
    final generation = _generation;
    await _loadPage(offset, generation);
    if (generation != _generation || state.hasError || index != _visibleIndex) {
      return;
    }
    final next = offset + size;
    if (shouldPrefetchLibraryWindow(
      index,
      size,
      state.requireValue.total,
      (row) => _pages.containsKey(row),
    )) {
      await _loadPage(next, generation);
    }
  }

  Future<void> _loadPage(int offset, int generation) async {
    if (_pages.containsKey(offset)) return;
    try {
      final page = await _read(arg, offset);
      if (generation != _generation) return;
      _pages[offset] = page.rows;
      final keys =
          _pages.keys.toList()
            ..sort((a, b) => (a - offset).abs().compareTo((b - offset).abs()));
      final keep = keys.take(3).toSet();
      _pages.removeWhere((key, _) => !keep.contains(key));
      state = AsyncData(
        _LyricsWindow(page.total, {for (final rows in _pages.values) ...rows}),
      );
    } catch (error, stack) {
      if (generation == _generation) {
        state = AsyncError<_LyricsWindow>(error, stack).copyWithPrevious(state);
      }
    }
  }
}

extension _SearchLyricsAccess on _SearchPageState {
  LibraryDataQuery _queryForLyrics(String source, String? folder) =>
      LibraryDataQuery(
        LibraryQueryKind.lyrics,
        source: source,
        folder: folder,
        text: widget.query.trim(),
        limit: 100,
        relevance: _lyricsCriterion == SearchSortCriterion.defaultCriterion,
        order: switch (_lyricsCriterion) {
          SearchSortCriterion.artist => MusicLibrarySortCriterion.artist,
          SearchSortCriterion.album => MusicLibrarySortCriterion.album,
          SearchSortCriterion.duration => MusicLibrarySortCriterion.duration,
          _ => MusicLibrarySortCriterion.title,
        },
      );
  void _accessLyricsRow(int index) {
    final query = _lyricsQuery!;
    final offset = (index + libraryWindowPrefetchRows) ~/ query.limit!;
    if (!_attemptedLyricsWindows.add(offset)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || query != _lyricsQuery) return;
      unawaited(
        runMusicShareAction(context, () async {
          await ref
              .read(_lyricsWindowProvider(query).notifier)
              .loadWindow(index);
          if (query == _lyricsQuery) _attemptedLyricsWindows.remove(offset);
        }),
      );
    });
  }
}
