import 'dart:async';
import 'dart:isolate';

import 'library_browse_history_service.dart';
import 'library_search_history_service.dart';
import 'library_database_service.dart';
import 'package:sqlite3/sqlite3.dart';
import 'library_models.dart';
import 'library_playback_history_service.dart';
import 'library_read_service.dart';

class LibrarySnapshotService {
  const LibrarySnapshotService();

  static const _read = LibraryReadService();
  static const _history = LibraryPlaybackHistoryService();
  static const _browse = LibraryBrowseHistoryService();
  static Future<void> _pending = Future.value();

  static Database openReadDatabase(String path) =>
      LibraryDatabaseService.openDatabase(path, mode: OpenMode.readOnly);

  static Future<T> run<T>(T Function() operation) =>
      _schedule(() => Isolate.run(operation));

  static Future<T> runWrite<T>(String path, FutureOr<T> Function() operation) =>
      _schedule(() => LibraryDatabaseService.runWrite(path, operation));

  static Future<T> _schedule<T>(Future<T> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  static Future<void> runWriteIfCurrent(
    String path,
    void Function() operation,
    bool Function() isCurrent,
  ) => _schedule(
    () => LibraryDatabaseService.runWriteIfCurrent(path, operation, isCurrent),
  );

  static Future<void> waitForPendingOperations() => _pending;

  Future<int> readSongCount(String path) async {
    await waitForPendingOperations();
    return Isolate.run(() {
      final db = openReadDatabase(path);
      try {
        return _read.readLibrarySongCount(db);
      } finally {
        db.dispose();
      }
    });
  }

  Future<List<LibrarySong>> readSongs(
    String path, {
    required List<int> songIds,
  }) async {
    await waitForPendingOperations();
    return Isolate.run(() {
      final db = openReadDatabase(path);
      try {
        db.execute('BEGIN');
        final songs = _read.readSongs(
          db,
          songIds: songIds,
          includeInactive: true,
        );
        db.execute('COMMIT');
        return songs;
      } finally {
        db.dispose();
      }
    });
  }

  Future<RecentPageData> readRecent(LibraryContentData content) async {
    final path = content.databasePath;
    final songs = content.songs;
    await waitForPendingOperations();
    final recent = await Isolate.run(() {
      final db = openReadDatabase(path);
      try {
        return (
          songs: _history.readRecentSongs(db, songs),
          playlists: _history.readRecentPlaylists(db),
          albums: _history.readRecentAlbums(db),
          artists: _history.readRecentArtists(db),
          nowPlaying: _history.readRecentNowPlaying(db),
          browses: _browse.read(db),
          searches: const LibrarySearchHistoryService(
            database: LibraryDatabaseService(),
          ).readRecentSearches(db),
        );
      } finally {
        db.dispose();
      }
    });
    return RecentPageData(
      songs: songs,
      recentSongs: recent.songs,
      recentPlaylists: recent.playlists,
      recentAlbums: recent.albums,
      recentArtists: recent.artists,
      recentNowPlaying: recent.nowPlaying,
      recentBrowses: recent.browses,
      recentSearches: recent.searches,
      playlists: content.playlists,
      favoritePlaylistId: content.favoritePlaylistId,
      nowPlaying: content.nowPlaying,
      showCount: content.showCount,
      hideMultiSelectCommandBarAfterOperation:
          content.hideMultiSelectCommandBarAfterOperation,
    );
  }
}
