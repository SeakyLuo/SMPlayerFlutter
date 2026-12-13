part of 'now_playing_page.dart';

// Keep the original read scope while the live queue only loses entries.
List<int>? _queueReadPositions(List<int> liveIds, List<int> readIds) {
  final positions = <int>[];
  var index = 0;
  for (final id in liveIds) {
    while (index < readIds.length && readIds[index] != id) {
      index++;
    }
    if (index == readIds.length) return null;
    positions.add(index++);
  }
  return positions;
}

(List<int>, List<int>, List<int>, List<int>) _queueViewRows(
  List<int> liveIds,
  List<int> readIds,
  List<int>? positions,
  List<int>? searchResults,
) {
  if (searchResults == null) {
    final indexes = List<int>.generate(
      liveIds.length,
      (i) => i,
      growable: false,
    );
    return (indexes, liveIds, readIds, positions ?? indexes);
  }
  final matchingIds = searchResults.toSet();
  final indexes = [
    for (var i = 0; i < liveIds.length; i++)
      if (matchingIds.contains(liveIds[i])) i,
  ];
  final visible = [for (final i in indexes) liveIds[i]];
  final filtered = readIds.where(matchingIds.contains).toList();
  return (indexes, visible, filtered, _queueReadPositions(visible, filtered)!);
}

extension _NowPlayingQueuePaging on _NowPlayingPageState {
  LibraryContentData _applyQueueSongOverrides(LibraryContentData snapshot) {
    final songOverrides = ref.watch(librarySongOverridesProvider);
    final favorites = ref.watch(libraryFavoriteOverridesProvider);
    if (songOverrides.isEmpty && favorites.isEmpty) return snapshot;
    final rows = snapshot.songRows.entries.toList();
    final songs = applyFavoriteOverridesToSongs(
      [for (final row in rows) row.value],
      favorites,
      songOverrides,
    );
    return snapshot.withPage(
      songRows: {
        for (final (index, row) in rows.indexed) row.key: songs[index],
      },
    );
  }

  ValueChanged<int> _galleryWindowLoader(
    LibraryDataQuery query,
    List<int> positions,
  ) {
    final pages = ref.read(libraryPagedQueryProvider(query).notifier);
    final size = query.limit!;
    return (index) {
      final center = positions[index];
      var target = center;
      if (pages.hasWindow(center)) {
        final left =
            positions[(index - libraryWindowPrefetchRows).clamp(0, index)];
        final right =
            positions[(index + libraryWindowPrefetchRows).clamp(
              index,
              positions.length - 1,
            )];
        if (!pages.hasWindow(left)) {
          target = left;
        } else if (!pages.hasWindow(right)) {
          target = right;
        } else {
          return;
        }
      }
      _attemptedWindows.clear();
      // Use the page start so a speculative load cannot prefetch a fourth page.
      unawaited(pages.loadWindow(target ~/ size * size));
    };
  }

  void _prefetchQueueRow(
    int index,
    LibraryDataQuery query,
    LibraryContentData snapshot,
  ) {
    final loaded = snapshot.songRows.containsKey(index);
    if (loaded &&
        !shouldPrefetchLibraryWindow(
          index,
          query.limit!,
          snapshot.totalSongCount,
          snapshot.songRows.containsKey,
        )) {
      return;
    }
    final target = loaded ? index + libraryWindowPrefetchRows : index;
    final offset = target ~/ query.limit!;
    if (!_attemptedWindows.add(offset)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || query != _windowQuery) return;
      unawaited(
        runMusicShareAction(context, () async {
          await ref
              .read(libraryPagedQueryProvider(query).notifier)
              .loadWindow(index);
        }),
      );
    });
  }
}

final _queueSearchIdsProvider = FutureProvider.autoDispose
    .family<List<int>, LibraryDataQuery>((ref, query) async {
      ref.watch(
        libraryQueryInvalidationProvider((
          LibraryQueryKind.queue,
          query.source,
        )),
      );
      final repository = ref.read(libraryRepositoryProvider);
      final paths = await repository.songReferences(query.songIds);
      final groups = <LibrarySource, List<int>>{};
      for (final entry in paths.entries) {
        groups
            .putIfAbsent(LibrarySource.fromPath(entry.value), () => [])
            .add(entry.key);
      }
      final matches = await Future.wait(
        groups.entries.map(
          (entry) => repository
              .dataSource(entry.key)
              .resolveSongIds(
                LibraryDataQuery(
                  LibraryQueryKind.songs,
                  songIds: entry.value,
                  text: query.text,
                  substringSearch: true,
                ),
              ),
        ),
      );
      return matches.expand((ids) => ids).toList();
    });
