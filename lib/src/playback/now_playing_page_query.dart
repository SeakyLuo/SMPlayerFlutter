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

extension _NowPlayingQueuePaging on _NowPlayingPageState {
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
