import '../library/data/library_models.dart';
import '../library/data/library_queries.dart';

/// The catalog in SQLite stores the actual metadata. An ID-only import creates
/// a placeholder, so only completed detail reads count as fresh this session.
class MusicShareSongRequests {
  final _loaded = <int, String>{};
  final _pending = <int, Future<void>>{};
  final _pages = <LibraryDataQuery, Future<LibraryContentData>>{};
  final _selections = <LibraryDataQuery, Future<List<int>>>{};
  int _revision = 0;

  bool contains(int id, String path) => _loaded[id] == path;

  void invalidate([Set<String>? paths]) {
    _revision++;
    _pages.clear();
    _selections.clear();
    _pending.clear();
    if (paths == null) {
      _loaded.clear();
    } else {
      _loaded.removeWhere((_, path) => paths.contains(path));
    }
  }

  Future<T> _share<T>(
    Map<LibraryDataQuery, Future<T>> requests,
    LibraryDataQuery query,
    Future<T> Function() fetch,
  ) {
    return requests.putIfAbsent(query, () {
      final revision = _revision;
      return fetch().whenComplete(() {
        if (_revision == revision) requests.remove(query);
      });
    });
  }

  Future<List<int>> select(
    LibraryDataQuery query,
    Future<List<int>> Function() fetch,
  ) => _share(_selections, query, fetch);

  Future<LibraryContentData> page(
    LibraryDataQuery query,
    Future<LibraryContentData> Function() fetch,
  ) => _share(_pages, query, () async {
    final revision = _revision;
    final page = await fetch();
    if (revision == _revision) {
      for (final song in page.songs) {
        if (song.isActive) _loaded[song.id] = song.path;
      }
    }
    return page;
  });

  Future<bool> load(
    Map<int, String> references,
    Future<void> Function(List<int>) fetch, {
    required bool refresh,
  }) async {
    final waiting = <Future<void>>{};
    final missing = <int>[];
    for (final entry in references.entries) {
      final pending = _pending[entry.key];
      if (pending != null) {
        waiting.add(pending);
      } else if (refresh || !contains(entry.key, entry.value)) {
        missing.add(entry.key);
      }
    }
    if (missing.isNotEmpty) {
      final revision = _revision;
      final task = fetch(missing).whenComplete(() {
        if (revision == _revision) {
          for (final id in missing) {
            _pending.remove(id);
          }
        }
      });
      for (final id in missing) {
        _pending[id] = task;
      }
      waiting.add(task);
    }
    if (waiting.isEmpty) return false;
    await Future.wait(waiting);
    return true;
  }
}
