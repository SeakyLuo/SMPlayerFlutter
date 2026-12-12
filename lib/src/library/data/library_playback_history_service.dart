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

  Future<void> migrateNowPlayingPaths(File databaseFile, File nowPlayingFile) =>
      LibrarySnapshotService.runWrite(databaseFile.path, () {
        if (!databaseFile.existsSync()) return;
        final entries = _readNowPlayingEntries(nowPlayingFile);
        final paths = entries.whereType<String>().toList();
        if (paths.isEmpty) return;
        final db = LibraryDatabaseService.openQueuedWriteDatabase(
          databaseFile.path,
        );
        try {
          final ids = _findSongIdsByPath(db, paths);
          if (ids.isEmpty) return;
          final migrated = [
            for (final entry in entries)
              if (entry is String) ids[entry] ?? entry else entry,
          ];
          _writeNowPlayingEntries(nowPlayingFile, migrated);
        } finally {
          db.dispose();
        }
      });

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
        final previousSongIds = _readNowPlayingSongIds(db, nowPlayingFile);
        if (previousSongIds.isNotEmpty &&
            !listEquals(previousSongIds, songIds)) {
          final paths = _findActiveSongPaths(db, previousSongIds);
          history = _recordNowPlaying(db, [
            for (final id in previousSongIds) paths[id]!,
          ], previousSongIds);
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
          _readNowPlayingSongIds(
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
    final songIds =
        !nowPlayingFile.existsSync()
            ? _readPlaylistSongIds(db, fallbackPlaylistId)
            : _readNowPlayingSongIds(db, nowPlayingFile);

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

  List<int> _readNowPlayingSongIds(Database db, File nowPlayingFile) {
    final entries = _readNowPlayingEntries(nowPlayingFile);
    final songPaths = _findActiveSongPaths(
      db,
      entries.whereType<int>().toList(),
    );
    final songIds = _findSongIdsByPath(
      db,
      entries.whereType<String>().toList(),
    );
    return [
      for (final entry in entries)
        if (entry is int && songPaths.containsKey(entry))
          entry
        else if (songIds[entry] case final id?)
          id,
    ];
  }

  Map<String, int> _findSongIdsByPath(Database db, List<String> paths) {
    if (paths.isEmpty) return const {};
    final rows = db.select(
      '''
      SELECT Id AS id, Path AS path
      FROM Music
      WHERE Path IN (SELECT value FROM json_each(?))
        AND State = ?
    ''',
      [jsonEncode(paths), _activeState],
    );
    return {for (final row in rows) row['path'] as String: row['id'] as int};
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

  List<Object> _readNowPlayingEntries(File nowPlayingFile) {
    try {
      final data = jsonDecode(nowPlayingFile.readAsStringSync());
      return data is List
          ? [
            for (final entry in data)
              if (entry is int || (entry is String && entry.isNotEmpty))
                entry as Object,
          ]
          : const [];
    } on Object {
      return const [];
    }
  }

  void _writeNowPlayingSongIds(Database db, File queueFile, List<int> ids) {
    final active = _findActiveSongPaths(db, ids);
    _writeNowPlayingEntries(queueFile, ids.where(active.containsKey).toList());
  }

  void _writeNowPlayingEntries(File queueFile, List<Object> entries) {
    queueFile.parent.createSync(recursive: true);
    final pending = File('${queueFile.path}.pending');
    pending.writeAsStringSync(jsonEncode(entries), flush: true);
    pending.renameSync(queueFile.path);
  }

  Map<int, String> _findActiveSongPaths(Database db, List<int> songIds) {
    if (songIds.isEmpty) return const {};
    final rows = db.select(
      '''
      SELECT Id AS id, Path AS path
      FROM Music
      WHERE Id IN (SELECT value FROM json_each(?))
        AND State = ?
    ''',
      [jsonEncode(songIds), _activeState],
    );
    return {for (final row in rows) row['id'] as int: row['path'] as String};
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
