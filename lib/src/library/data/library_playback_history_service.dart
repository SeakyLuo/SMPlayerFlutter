import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';

import 'library_database_service.dart';
import 'library_models.dart';
import 'library_snapshot_service.dart';
import 'library_time_codec.dart';

const _activeState = 1;
const _inactiveState = 0;
const _recentRecordTypeSong = 0;
const _recentRecordTypePlaylist = 3;
const _recentRecordTypeAlbum = 4;
const _recentRecordTypeArtist = 5;
const _recentRecordTypeNowPlaying = 6;
const _playlistTypeHistory = 3;
const _recentSongLimit = 500;
const _recentCollectionLimit = 200;
const _recentNowPlayingLimit = RecentNowPlayingSnapshot.limit;

class LibraryPlaybackHistoryService {
  const LibraryPlaybackHistoryService();

  Future<RecentNowPlayingSnapshot?> replaceNowPlaying(
    File databaseFile,
    File nowPlayingFile,
    List<int> songIds, {
    bool recordHistory = false,
  }) => LibrarySnapshotService.runWrite(databaseFile.path, () {
    if (!databaseFile.existsSync()) {
      return null;
    }

    final db = LibraryDatabaseService.openQueuedWriteDatabase(
      databaseFile.path,
    );
    try {
      RecentNowPlayingSnapshot? history;
      if (recordHistory) {
        final previousPaths = _readNowPlayingPaths(nowPlayingFile);
        final previousSongIds = _readNowPlayingSongIdsFromPaths(
          db,
          previousPaths,
        );
        if (previousSongIds.isNotEmpty &&
            !listEquals(previousSongIds, songIds)) {
          history = _recordNowPlaying(db, previousPaths, previousSongIds);
        }
      }
      _writeNowPlayingSongIds(db, nowPlayingFile, songIds);
      return history;
    } finally {
      db.dispose();
    }
  });

  Future<void> removeSongFromNowPlaying(
    File databaseFile,
    File nowPlayingFile,
    int songId,
  ) => LibrarySnapshotService.runWrite(databaseFile.path, () {
    if (!databaseFile.existsSync()) {
      return;
    }

    final db = LibraryDatabaseService.openQueuedWriteDatabase(
      databaseFile.path,
    );
    try {
      final nextSongIds =
          _readNowPlayingSongIdsByPath(
            db,
            nowPlayingFile,
          ).where((queuedSongId) => queuedSongId != songId).toList();
      _writeNowPlayingSongIds(db, nowPlayingFile, nextSongIds);
    } finally {
      db.dispose();
    }
  });

  Future<void> removeRecentPlayed(File databaseFile, List<int> songIds) =>
      LibrarySnapshotService.runWrite(databaseFile.path, () {
        if (songIds.isEmpty) {
          return;
        }
        if (!databaseFile.existsSync()) {
          return;
        }

        final placeholders = List.filled(songIds.length, '?').join(', ');
        final db = LibraryDatabaseService.openQueuedWriteDatabase(
          databaseFile.path,
        );
        try {
          db.execute(
            '''
        UPDATE RecentRecord
        SET State = ?
        WHERE Type = $_recentRecordTypeSong
          AND ItemId IN ($placeholders)
      ''',
            [_inactiveState, ...songIds.map((songId) => songId.toString())],
          );
        } finally {
          db.dispose();
        }
      });

  Future<void> clearRecentPlayed(File databaseFile) =>
      LibrarySnapshotService.runWrite(databaseFile.path, () {
        if (!databaseFile.existsSync()) {
          return;
        }

        final db = LibraryDatabaseService.openQueuedWriteDatabase(
          databaseFile.path,
        );
        try {
          db.execute(
            '''
        UPDATE RecentRecord
        SET State = ?
        WHERE Type IN (
          $_recentRecordTypeSong,
          $_recentRecordTypePlaylist,
          $_recentRecordTypeAlbum,
          $_recentRecordTypeArtist,
          $_recentRecordTypeNowPlaying
        )
      ''',
            [_inactiveState],
          );
          _deactivateUnusedHistoryPlaylists(db);
        } finally {
          db.dispose();
        }
      });

  Future<void> restoreRecentPlayed(File databaseFile, List<int> songIds) =>
      LibrarySnapshotService.runWrite(databaseFile.path, () {
        if (songIds.isEmpty) {
          return;
        }
        if (!databaseFile.existsSync()) {
          return;
        }

        final placeholders = List.filled(songIds.length, '?').join(', ');
        final db = LibraryDatabaseService.openQueuedWriteDatabase(
          databaseFile.path,
        );
        try {
          db.execute(
            '''
        UPDATE RecentRecord
        SET State = ?
        WHERE Type = $_recentRecordTypeSong
          AND ItemId IN ($placeholders)
      ''',
            [_activeState, ...songIds.map((songId) => songId.toString())],
          );
        } finally {
          db.dispose();
        }
      });

  Future<void> markSongPlayed(File databaseFile, int songId) =>
      LibrarySnapshotService.runWrite(databaseFile.path, () {
        if (!databaseFile.existsSync()) {
          return;
        }

        final db = LibraryDatabaseService.openQueuedWriteDatabase(
          databaseFile.path,
        );
        try {
          db.execute('BEGIN IMMEDIATE');
          try {
            db.execute(
              '''
          UPDATE Music
          SET PlayCount = PlayCount + 1
          WHERE Id = ?
            AND State = ?
        ''',
              [songId, _activeState],
            );
            _recordRecentItemPlayed(
              db,
              songId.toString(),
              _recentRecordTypeSong,
            );
            db.execute('COMMIT');
          } on Object {
            db.execute('ROLLBACK');
            rethrow;
          }
        } finally {
          db.dispose();
        }
      });

  Future<RecentPlaylistPlayback> recordPlaylistPlayed(
    File databaseFile,
    int playlistId,
  ) async {
    final record = await _recordPlayed(
      databaseFile,
      playlistId.toString(),
      _recentRecordTypePlaylist,
    );
    return RecentPlaylistPlayback(
      id: record.id,
      playlistId: playlistId,
      playedAt: record.playedAt,
    );
  }

  Future<RecentAlbumPlayback> recordAlbumPlayed(
    File databaseFile,
    String album,
  ) async {
    final record = await _recordPlayed(
      databaseFile,
      album,
      _recentRecordTypeAlbum,
    );
    return RecentAlbumPlayback(
      id: record.id,
      album: album,
      playedAt: record.playedAt,
    );
  }

  Future<RecentArtistPlayback> recordArtistPlayed(
    File databaseFile,
    String artist,
  ) async {
    final record = await _recordPlayed(
      databaseFile,
      artist,
      _recentRecordTypeArtist,
    );
    return RecentArtistPlayback(
      id: record.id,
      artist: artist,
      playedAt: record.playedAt,
    );
  }

  void cleanupInvalidRecentPlayed(Database db) {
    db.execute(
      '''
      UPDATE RecentRecord
      SET State = ?
      WHERE Type = $_recentRecordTypeSong
        AND State = ?
        AND NOT EXISTS (
          SELECT 1
          FROM Music
          WHERE Music.Id = CAST(RecentRecord.ItemId AS INTEGER)
            AND Music.State = ?
        )
    ''',
      [_inactiveState, _activeState, _activeState],
    );
  }

  List<({int id, String playedAt})> readRecentSongReferences(Database db) {
    final rows = db.select(
      '''
      SELECT
        RecentRecord.ItemId AS itemId,
        CAST(RecentRecord.Time AS TEXT) AS playedAt
      FROM RecentRecord
      INNER JOIN Music
        ON Music.Id = CAST(RecentRecord.ItemId AS INTEGER)
      WHERE RecentRecord.Type = $_recentRecordTypeSong
        AND RecentRecord.State = ?
        AND Music.State = ?
      ORDER BY RecentRecord.Id DESC
      LIMIT ?
    ''',
      [_activeState, _activeState, _recentSongLimit],
    );
    return [
      for (final row in rows)
        (
          id: int.parse(row['itemId'] as String),
          playedAt: row['playedAt'] as String,
        ),
    ];
  }

  List<RecentLibrarySong> readRecentSongs(
    Database db,
    List<LibrarySong> songs,
  ) {
    final songsById = {for (final song in songs) song.id: song};
    return readRecentSongReferences(db).expand((row) {
      final song = songsById[row.id];
      return song == null
          ? const <RecentLibrarySong>[]
          : [RecentLibrarySong.fromSong(song, playedAt: row.playedAt)];
    }).toList();
  }

  List<RecentPlaylistPlayback> readRecentPlaylists(Database db) {
    final rows = db.select(
      '''
      SELECT
        RecentRecord.Id AS id,
        RecentRecord.ItemId AS itemId,
        CAST(RecentRecord.Time AS TEXT) AS playedAt
      FROM RecentRecord
      INNER JOIN Playlist
        ON Playlist.Id = CAST(RecentRecord.ItemId AS INTEGER)
      WHERE RecentRecord.Type = $_recentRecordTypePlaylist
        AND RecentRecord.State = ?
        AND Playlist.State = ?
        AND Playlist.Type <> $_playlistTypeHistory
      ORDER BY RecentRecord.Id DESC
      LIMIT ?
    ''',
      [_activeState, _activeState, _recentCollectionLimit],
    );
    return rows.map((row) {
      return RecentPlaylistPlayback(
        id: row['id'] as int,
        playlistId: int.parse(row['itemId'] as String),
        playedAt: row['playedAt'] as String,
      );
    }).toList();
  }

  List<RecentAlbumPlayback> readRecentAlbums(Database db) {
    final rows = db.select(
      '''
      SELECT
        Id AS id,
        ItemId AS itemId,
        CAST(Time AS TEXT) AS playedAt
      FROM RecentRecord
      WHERE Type = $_recentRecordTypeAlbum
        AND State = ?
      ORDER BY Id DESC
      LIMIT ?
    ''',
      [_activeState, _recentCollectionLimit],
    );
    return rows.map((row) {
      return RecentAlbumPlayback(
        id: row['id'] as int,
        album: row['itemId'] as String,
        playedAt: row['playedAt'] as String,
      );
    }).toList();
  }

  List<RecentArtistPlayback> readRecentArtists(Database db) {
    final rows = db.select(
      '''
      SELECT
        RecentRecord.Id AS id,
        RecentRecord.ItemId AS itemId,
        CAST(RecentRecord.Time AS TEXT) AS playedAt
      FROM RecentRecord
      WHERE RecentRecord.Type = $_recentRecordTypeArtist
        AND RecentRecord.State = ?
        AND EXISTS (
          SELECT 1
          FROM MusicArtist
          INNER JOIN Music
            ON Music.Id = MusicArtist.MusicId
          WHERE MusicArtist.Name = RecentRecord.ItemId
            AND MusicArtist.State = ?
            AND Music.State = ?
        )
      ORDER BY RecentRecord.Id DESC
      LIMIT ?
    ''',
      [_activeState, _activeState, _activeState, _recentCollectionLimit],
    );
    return rows.map((row) {
      return RecentArtistPlayback(
        id: row['id'] as int,
        artist: row['itemId'] as String,
        playedAt: row['playedAt'] as String,
      );
    }).toList();
  }

  List<RecentNowPlayingSnapshot> readRecentNowPlaying(Database db) {
    final rows = db.select(
      '''
      WITH RecentQueues AS (
        SELECT
          RecentRecord.Id AS recordId,
          CAST(RecentRecord.ItemId AS INTEGER) AS playlistId,
          CAST(RecentRecord.Time AS TEXT) AS createdAt
        FROM RecentRecord
        WHERE RecentRecord.Type = $_recentRecordTypeNowPlaying
          AND RecentRecord.State = ?
          AND RecentRecord.Id IN (
            SELECT MAX(Id)
            FROM RecentRecord
            WHERE Type = $_recentRecordTypeNowPlaying
              AND State = ?
            GROUP BY ItemId
          )
        ORDER BY RecentRecord.Id DESC
        LIMIT ?
      )
      SELECT
        RecentQueues.recordId AS recordId,
        RecentQueues.playlistId AS playlistId,
        RecentQueues.createdAt AS createdAt,
        PlaylistItem.ItemId AS songId
      FROM RecentQueues
      INNER JOIN Playlist
        ON Playlist.Id = RecentQueues.playlistId
       AND Playlist.Type = $_playlistTypeHistory
       AND Playlist.State = ?
      INNER JOIN PlaylistItem
        ON PlaylistItem.PlaylistId = Playlist.Id
       AND PlaylistItem.State = ?
      INNER JOIN Music
        ON Music.Id = PlaylistItem.ItemId
       AND Music.State = ?
      ORDER BY RecentQueues.recordId DESC, PlaylistItem.Id
    ''',
      [
        _activeState,
        _activeState,
        _recentNowPlayingLimit,
        _activeState,
        _activeState,
        _activeState,
      ],
    );
    final snapshots = <int, RecentNowPlayingSnapshot>{};
    for (final row in rows) {
      final recordId = row['recordId'] as int;
      final current = snapshots[recordId];
      snapshots[recordId] = RecentNowPlayingSnapshot(
        id: recordId,
        playlistId: row['playlistId'] as int,
        songIds: [...?current?.songIds, row['songId'] as int],
        createdAt: row['createdAt'] as String,
      );
    }
    return snapshots.values.toList();
  }

  NowPlayingSnapshot readNowPlaying(
    Database db,
    File nowPlayingFile,
    int fallbackPlaylistId,
  ) {
    final paths = _readNowPlayingPaths(nowPlayingFile);
    final songIds =
        !nowPlayingFile.existsSync()
            ? _readPlaylistSongIds(db, fallbackPlaylistId)
            : _readNowPlayingSongIdsFromPaths(db, paths);

    return NowPlayingSnapshot(playlistId: fallbackPlaylistId, songIds: songIds);
  }

  Future<({int id, String playedAt})> _recordPlayed(
    File databaseFile,
    String itemId,
    int type,
  ) => LibrarySnapshotService.runWrite(databaseFile.path, () {
    final db = LibraryDatabaseService.openQueuedWriteDatabase(
      databaseFile.path,
    );
    try {
      db.execute('BEGIN IMMEDIATE');
      try {
        final record = _recordRecentItemPlayed(db, itemId, type);
        db.execute('COMMIT');
        return record;
      } on Object {
        db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      db.dispose();
    }
  });

  ({int id, String playedAt}) _recordRecentItemPlayed(
    Database db,
    String itemId,
    int type,
  ) {
    final playedAt = LibraryTimeCodec.nowUnixMillisecondsString();
    db.execute(
      '''
      UPDATE RecentRecord
      SET State = ?
      WHERE Type = ?
        AND ItemId = ?
    ''',
      [_inactiveState, type, itemId],
    );
    db.execute(
      '''
      INSERT INTO RecentRecord (Type, ItemId, Time, State)
      VALUES (?, ?, ?, ?)
    ''',
      [type, itemId, playedAt, _activeState],
    );
    final id =
        db.select('SELECT last_insert_rowid() AS id').single['id'] as int;
    return (id: id, playedAt: playedAt);
  }

  List<int> _readNowPlayingSongIdsByPath(Database db, File nowPlayingFile) {
    final paths = _readNowPlayingPaths(nowPlayingFile);
    return _readNowPlayingSongIdsFromPaths(db, paths);
  }

  List<int> _readNowPlayingSongIdsFromPaths(Database db, List<String> paths) {
    if (paths.isEmpty) {
      return const [];
    }
    final placeholders = List.filled(paths.length, '?').join(', ');
    final rows = db.select(
      '''
      SELECT Id AS id, Path AS path
      FROM Music
      WHERE Path IN ($placeholders)
        AND State = ?
    ''',
      [...paths, _activeState],
    );
    final songIdsByPath = {
      for (final row in rows) row['path'] as String: row['id'] as int,
    };
    return paths.expand((songPath) {
      final songId = songIdsByPath[songPath];
      return songId == null ? const <int>[] : [songId];
    }).toList();
  }

  List<int> _readPlaylistSongIds(Database db, int playlistId) {
    if (playlistId <= 0) {
      return const [];
    }

    final rows = db.select(
      '''
      SELECT PlaylistItem.ItemId AS songId
      FROM PlaylistItem
      INNER JOIN Music
        ON Music.Id = PlaylistItem.ItemId
      WHERE PlaylistItem.PlaylistId = ?
        AND PlaylistItem.State = ?
        AND Music.State = ?
      ORDER BY PlaylistItem.Id
    ''',
      [playlistId, _activeState, _activeState],
    );
    return rows.map((row) => row['songId'] as int).toList();
  }

  List<String> _readNowPlayingPaths(File nowPlayingFile) {
    try {
      final data = jsonDecode(nowPlayingFile.readAsStringSync());
      return data is List
          ? data.whereType<String>().where((item) => item.isNotEmpty).toList()
          : const [];
    } on Object {
      return const [];
    }
  }

  ({List<String> songPaths, List<int> songIds}) _writeNowPlayingSongIds(
    Database db,
    File nowPlayingFile,
    List<int> songIds,
  ) {
    nowPlayingFile.parent.createSync(recursive: true);

    if (songIds.isEmpty) {
      nowPlayingFile.writeAsStringSync('[]');
      return (songPaths: const [], songIds: const []);
    }

    final placeholders = List.filled(songIds.length, '?').join(', ');
    final rows = db.select(
      '''
      SELECT Id AS id, Path AS path
      FROM Music
      WHERE Id IN ($placeholders)
        AND State = ?
    ''',
      [...songIds, _activeState],
    );
    final pathsById = {
      for (final row in rows) row['id'] as int: row['path'] as String,
    };
    final validSongIds =
        songIds.where((songId) => pathsById.containsKey(songId)).toList();
    final songPaths =
        validSongIds.map((songId) {
          final songPath = pathsById[songId];
          return songPath!;
        }).toList();

    nowPlayingFile.writeAsStringSync(jsonEncode(songPaths));
    return (songPaths: songPaths, songIds: validSongIds);
  }

  RecentNowPlayingSnapshot _recordNowPlaying(
    Database db,
    List<String> songPaths,
    List<int> songIds,
  ) {
    final snapshotKey = jsonEncode(songPaths);
    db.execute('BEGIN IMMEDIATE');
    try {
      final existingRows = db.select(
        '''
        SELECT Id
        FROM Playlist
        WHERE Type = $_playlistTypeHistory
          AND SnapshotKey = ?
        ORDER BY Id DESC
        LIMIT 1
      ''',
        [snapshotKey],
      );
      final playlistId =
          existingRows.isEmpty
              ? _insertHistoryPlaylist(db, snapshotKey)
              : existingRows.first['Id'] as int;
      db.execute('UPDATE Playlist SET State = ? WHERE Id = ?', [
        _activeState,
        playlistId,
      ]);
      db.execute('DELETE FROM PlaylistItem WHERE PlaylistId = ?', [playlistId]);
      final insertPlaylistItem = db.prepare('''
        INSERT INTO PlaylistItem (PlaylistId, ItemId, State)
        VALUES (?, ?, ?)
      ''');
      try {
        for (final songId in songIds) {
          insertPlaylistItem.execute([playlistId, songId, _activeState]);
        }
      } finally {
        insertPlaylistItem.dispose();
      }

      db.execute(
        '''
        UPDATE RecentRecord
        SET State = ?
        WHERE Type = $_recentRecordTypeNowPlaying
          AND State = ?
          AND ItemId = ?
      ''',
        [_inactiveState, _activeState, playlistId.toString()],
      );
      final createdAt = LibraryTimeCodec.nowUnixMillisecondsString();
      db.execute(
        '''
        INSERT INTO RecentRecord (Type, ItemId, Time, State)
        VALUES (?, ?, ?, ?)
      ''',
        [
          _recentRecordTypeNowPlaying,
          playlistId.toString(),
          createdAt,
          _activeState,
        ],
      );
      final historyId = db.lastInsertRowId;
      db.execute('''
        UPDATE RecentRecord
        SET State = $_inactiveState
        WHERE Type = $_recentRecordTypeNowPlaying
          AND State = $_activeState
          AND Id NOT IN (
            SELECT Id
            FROM RecentRecord
            WHERE Type = $_recentRecordTypeNowPlaying
              AND State = $_activeState
            ORDER BY Id DESC
            LIMIT $_recentNowPlayingLimit
          )
      ''');
      _deactivateUnusedHistoryPlaylists(db);
      db.execute('COMMIT');
      return RecentNowPlayingSnapshot(
        id: historyId,
        playlistId: playlistId,
        createdAt: createdAt,
        songIds: songIds,
      );
    } on Object {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  int _insertHistoryPlaylist(Database db, String snapshotKey) {
    db.execute(
      '''
      INSERT INTO Playlist (
        Name,
        Criterion,
        Priority,
        Type,
        SnapshotKey,
        State
      )
      VALUES ('', -1, -1, $_playlistTypeHistory, ?, $_activeState)
    ''',
      [snapshotKey],
    );
    return db.lastInsertRowId;
  }

  void _deactivateUnusedHistoryPlaylists(Database db) {
    db.execute('''
      UPDATE Playlist
      SET State = $_inactiveState
      WHERE Type = $_playlistTypeHistory
        AND NOT EXISTS (
          SELECT 1
          FROM RecentRecord
          WHERE RecentRecord.Type = $_recentRecordTypeNowPlaying
            AND RecentRecord.State = $_activeState
            AND CAST(RecentRecord.ItemId AS INTEGER) = Playlist.Id
        )
    ''');
    db.execute('''
      UPDATE PlaylistItem
      SET State = $_inactiveState
      WHERE PlaylistId IN (
        SELECT Id
        FROM Playlist
        WHERE Type = $_playlistTypeHistory
          AND State = $_inactiveState
      )
    ''');
  }
}
