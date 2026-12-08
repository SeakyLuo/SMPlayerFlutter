import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import 'library_database_service.dart';
import 'library_models.dart';
import 'library_snapshot_service.dart';

part 'library_playlist_sort_values.dart';

const _activeState = 1;
const _inactiveState = 0;
const _playlistTypeUser = 0;
const _playlistTypeMyFavorites = 1;
const _playlistTypeNowPlaying = 2;
const _playlistTypeHistory = 3;
const _nowPlayingPlaylistName = 'Now Playing';

class PlaylistNameConflict extends ArgumentError {
  PlaylistNameConflict(String name) : super('Playlist "$name" already exists.');
}

class LibraryPlaylistService {
  const LibraryPlaylistService();

  void cleanupInvalidPlaylistItems(Database db) {
    db.execute(
      '''
      UPDATE PlaylistItem
      SET State = ?
      WHERE State = ?
        AND (
          NOT EXISTS (
            SELECT 1
            FROM Playlist
            WHERE Playlist.Id = PlaylistItem.PlaylistId
              AND Playlist.State = ?
          )
          OR NOT EXISTS (
            SELECT 1
            FROM Music
            WHERE Music.Id = PlaylistItem.ItemId
              AND Music.State = ?
          )
        )
    ''',
      [_inactiveState, _activeState, _activeState, _activeState],
    );
  }

  void cleanupInvalidLastPlaylist(Database db) {
    db.execute(
      '''
      UPDATE Settings
      SET LastPlaylist = MyFavorites
      WHERE LastPlaylist > 0
        AND NOT EXISTS (
          SELECT 1
          FROM Playlist
          WHERE Playlist.Id = Settings.LastPlaylist
            AND Playlist.State = ?
            AND Playlist.Type <> $_playlistTypeHistory
        )
    ''',
      [_activeState],
    );
  }

  List<LibraryPlaylist> readPlaylists(Database db) {
    final playlistRows = db.select(
      '''
      SELECT
        Playlist.Id AS id,
        Playlist.Name AS name,
        Playlist.Type AS type,
        Playlist.Criterion AS criterion,
        Playlist.Priority AS priority,
        COUNT(Music.Id) AS songCount,
        COALESCE(SUM(Music.Duration),0) AS duration,
        COALESCE(SUM(Music.PlayCount),0) AS playCount,
        MIN(CASE WHEN Music.ThumbnailPath <> '' THEN Music.Id END) AS artworkId
      FROM Playlist
      LEFT JOIN PlaylistItem
        ON PlaylistItem.PlaylistId = Playlist.Id
       AND PlaylistItem.State = ?
      LEFT JOIN Music
        ON Music.Id = PlaylistItem.ItemId
       AND Music.State = ?
      WHERE Playlist.State = ?
        AND Playlist.Type <> $_playlistTypeHistory
      GROUP BY
        Playlist.Id,
        Playlist.Name,
        Playlist.Type,
        Playlist.Criterion,
        Playlist.Priority
      ORDER BY
        CASE
          WHEN Playlist.Type = $_playlistTypeMyFavorites THEN 0
          WHEN Playlist.Type = $_playlistTypeNowPlaying THEN 1
          ELSE 2
        END,
        CASE WHEN Playlist.Priority < 0 THEN 2147483647 ELSE Playlist.Priority END,
        LOWER(Playlist.Name),
        Playlist.Id
    ''',
      [_activeState, _activeState, _activeState],
    );
    final itemRows = db.select(
      '''
      SELECT
        PlaylistItem.PlaylistId AS playlistId,
        PlaylistItem.ItemId AS songId
      FROM PlaylistItem
      INNER JOIN Playlist
        ON Playlist.Id = PlaylistItem.PlaylistId
      INNER JOIN Music
        ON Music.Id = PlaylistItem.ItemId
      WHERE PlaylistItem.State = ?
        AND Playlist.State = ?
        AND Playlist.Type <> $_playlistTypeHistory
        AND Music.State = ?
      ORDER BY PlaylistItem.Id
    ''',
      [_activeState, _activeState, _activeState],
    );
    final playlistSongIds = <int, List<int>>{};
    for (final row in itemRows) {
      final playlistId = row['playlistId'] as int;
      final songIds = playlistSongIds[playlistId] ?? <int>[];
      songIds.add(row['songId'] as int);
      playlistSongIds[playlistId] = songIds;
    }

    final covers = db.select('''WITH Albums AS (
      SELECT PlaylistItem.PlaylistId AS playlist, Music.Album, MIN(Music.Id) AS artworkId
      FROM PlaylistItem INNER JOIN Music ON Music.Id = PlaylistItem.ItemId
      WHERE PlaylistItem.State = 1 AND Music.State = 1 AND Music.ThumbnailPath <> ''
      GROUP BY PlaylistItem.PlaylistId, Music.Album,
        CASE WHEN NULLIF(TRIM(Music.Album), '') IS NULL THEN Music.Id END
    ), Ranked AS (
      SELECT playlist, artworkId, ROW_NUMBER() OVER(
        PARTITION BY playlist ORDER BY Album COLLATE NOCASE, artworkId
      ) AS position FROM Albums
    )
    SELECT playlist, Music.ThumbnailPath AS artwork, artworkId
    FROM Ranked INNER JOIN Music ON Music.Id = Ranked.artworkId
    WHERE position <= 4 ORDER BY playlist, position''');
    final artwork = <int, Map<int, String>>{};
    for (final row in covers) {
      final playlistCovers = artwork.putIfAbsent(
        row['playlist'] as int,
        () => {},
      );
      playlistCovers[row['artworkId'] as int] = row['artwork'] as String;
    }
    return playlistRows.map((row) {
      final id = row['id'] as int;
      return LibraryPlaylist(
        id: id,
        artworkPaths: artwork[id]?.values.toList() ?? const [],
        artworkSongIds: artwork[id]?.keys.toList() ?? const [],
        name: row['name'] as String,
        priority: row['priority'] as int,
        songCount: row['songCount'] as int,
        duration: row['duration'] as int,
        playCount: row['playCount'] as int,
        artworkSongId: row['artworkId'] as int? ?? 0,
        songIds: playlistSongIds[id] ?? const [],
        sortCriterion: _fromStoredPlaylistSortCriterion(
          row['criterion'] as int,
        ),
        isBuiltIn: (row['type'] as int) != _playlistTypeUser,
      );
    }).toList();
  }

  Future<LibraryPlaylist> createPlaylist(
    File databaseFile,
    String name,
    List<int> songIds,
  ) => LibrarySnapshotService.runWrite(databaseFile.path, () {
    final db = LibraryDatabaseService.openQueuedWriteDatabase(
      databaseFile.path,
    );
    try {
      final settings = _readPlaylistSettings(db);
      final nextName = _validatePlaylistName(db, name);
      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute(
          '''
          UPDATE Playlist
          SET Priority = Priority + 1
          WHERE State = ?
            AND Type = $_playlistTypeUser
            AND Id NOT IN (?, ?)
            AND Name <> ?
        ''',
          [
            _activeState,
            settings.myFavoritesId,
            settings.nowPlayingId,
            _nowPlayingPlaylistName,
          ],
        );
        db.execute(
          '''
          INSERT INTO Playlist (Name, Criterion, Priority, Type, State)
          VALUES (?, -1, ?, $_playlistTypeUser, ?)
        ''',
          [nextName, 0, _activeState],
        );
        final playlistId = db.lastInsertRowId;
        _setPlaylistSongsState(db, playlistId, songIds, true);
        db.execute('COMMIT');
        final playlistSongIds = _uniqueSongIds(songIds);
        return LibraryPlaylist(
          id: playlistId,
          name: nextName,
          priority: 0,
          songCount: playlistSongIds.length,
          songIds: playlistSongIds,
          sortCriterion: PlaylistSortCriterion.title,
          isBuiltIn: false,
        );
      } on Object {
        db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      db.dispose();
    }
  });

  Future<void> deletePlaylist(File databaseFile, int playlistId) =>
      LibrarySnapshotService.runWrite(databaseFile.path, () {
        if (!databaseFile.existsSync()) {
          return;
        }

        final db = LibraryDatabaseService.openQueuedWriteDatabase(
          databaseFile.path,
        );
        try {
          final settings = _readPlaylistSettings(db);
          if (playlistId == settings.myFavoritesId ||
              playlistId == settings.nowPlayingId) {
            throw StateError('Built-in playlists cannot be deleted.');
          }

          db.execute('BEGIN IMMEDIATE');
          try {
            db.execute('UPDATE Playlist SET State = ? WHERE Id = ?', [
              _inactiveState,
              playlistId,
            ]);
            db.execute(
              'UPDATE PlaylistItem SET State = ? WHERE PlaylistId = ?',
              [_inactiveState, playlistId],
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

  Future<void> restorePlaylist(File databaseFile, LibraryPlaylist playlist) =>
      LibrarySnapshotService.runWrite(databaseFile.path, () {
        if (!databaseFile.existsSync()) {
          return;
        }

        final db = LibraryDatabaseService.openQueuedWriteDatabase(
          databaseFile.path,
        );
        try {
          final settings = _readPlaylistSettings(db);
          if (playlist.id == settings.myFavoritesId ||
              playlist.id == settings.nowPlayingId) {
            throw StateError('Built-in playlists cannot be restored.');
          }

          db.execute('BEGIN IMMEDIATE');
          try {
            db.execute(
              '''
          UPDATE Playlist
          SET Priority = Priority + 1
          WHERE State = ?
            AND Type = $_playlistTypeUser
            AND Id NOT IN (?, ?, ?)
            AND Name <> ?
            AND Priority >= ?
        ''',
              [
                _activeState,
                settings.myFavoritesId,
                settings.nowPlayingId,
                playlist.id,
                _nowPlayingPlaylistName,
                playlist.priority,
              ],
            );
            db.execute(
              '''
          UPDATE Playlist
          SET Name = ?,
              Criterion = ?,
              Priority = ?,
              State = ?
          WHERE Id = ?
        ''',
              [
                _validatePlaylistName(
                  db,
                  playlist.name,
                  currentPlaylistId: playlist.id,
                ),
                _toStoredPlaylistSortCriterion(playlist.sortCriterion),
                playlist.priority,
                _activeState,
                playlist.id,
              ],
            );
            db.execute(
              'UPDATE PlaylistItem SET State = ? WHERE PlaylistId = ?',
              [_inactiveState, playlist.id],
            );
            _setPlaylistSongsState(db, playlist.id, playlist.songIds, true);
            db.execute('COMMIT');
          } on Object {
            db.execute('ROLLBACK');
            rethrow;
          }
        } finally {
          db.dispose();
        }
      });

  Future<void> renamePlaylist(File databaseFile, int playlistId, String name) =>
      LibrarySnapshotService.runWrite(databaseFile.path, () {
        if (!databaseFile.existsSync()) {
          return;
        }

        final db = LibraryDatabaseService.openQueuedWriteDatabase(
          databaseFile.path,
        );
        try {
          final settings = _readPlaylistSettings(db);
          if (playlistId == settings.myFavoritesId ||
              playlistId == settings.nowPlayingId) {
            throw StateError('Built-in playlists cannot be renamed.');
          }

          final nextName = _validatePlaylistName(
            db,
            name,
            currentPlaylistId: playlistId,
          );
          db.execute('UPDATE Playlist SET Name = ? WHERE Id = ?', [
            nextName,
            playlistId,
          ]);
        } finally {
          db.dispose();
        }
      });

  void reorderPlaylists(File databaseFile, List<int> playlistIds) {
    if (!databaseFile.existsSync()) {
      return;
    }

    final db = LibraryDatabaseService.openQueuedWriteDatabase(
      databaseFile.path,
    );
    try {
      final settings = _readPlaylistSettings(db);
      final rows = db.select(
        '''
        SELECT Playlist.Id AS id
        FROM Playlist
        WHERE Playlist.State = ?
          AND Playlist.Type = $_playlistTypeUser
          AND Playlist.Id NOT IN (?, ?)
          AND Playlist.Name <> ?
        ORDER BY
          CASE WHEN Playlist.Priority < 0 THEN 2147483647 ELSE Playlist.Priority END,
          LOWER(Playlist.Name),
          Playlist.Id
      ''',
        [
          _activeState,
          settings.myFavoritesId,
          settings.nowPlayingId,
          _nowPlayingPlaylistName,
        ],
      );
      final currentPlaylistIds = rows.map((row) => row['id'] as int).toList();
      if (currentPlaylistIds.length <= 1) {
        return;
      }

      if (currentPlaylistIds.length != playlistIds.length ||
          currentPlaylistIds.any(
            (playlistId) => !playlistIds.contains(playlistId),
          )) {
        throw StateError(
          'Playlist reorder request is out of sync with the current playlist list.',
        );
      }

      final firstChangedIndex =
          playlistIds.indexed
              .where((entry) => entry.$2 != currentPlaylistIds[entry.$1])
              .map((entry) => entry.$1)
              .firstOrNull;
      if (firstChangedIndex == null) {
        return;
      }

      final reversedChangedIndex =
          playlistIds.reversed.indexed
              .where(
                (entry) =>
                    entry.$2 !=
                    currentPlaylistIds[currentPlaylistIds.length -
                        1 -
                        entry.$1],
              )
              .map((entry) => entry.$1)
              .first;
      final lastChangedIndex = playlistIds.length - 1 - reversedChangedIndex;
      final changedPlaylistIds = playlistIds.sublist(
        firstChangedIndex,
        lastChangedIndex + 1,
      );
      final priorityCases = List.filled(
        changedPlaylistIds.length,
        'WHEN ? THEN ?',
      ).join(' ');
      final playlistIdPlaceholders = List.filled(
        changedPlaylistIds.length,
        '?',
      ).join(', ');
      final priorityCaseValues =
          changedPlaylistIds.indexed
              .expand((entry) => [entry.$2, firstChangedIndex + entry.$1])
              .toList();

      db.execute(
        '''
        UPDATE Playlist
        SET Priority = CASE Id $priorityCases END
        WHERE Id IN ($playlistIdPlaceholders)
      ''',
        [...priorityCaseValues, ...changedPlaylistIds],
      );
    } finally {
      db.dispose();
    }
  }

  Future<List<int>> setSongsFavorite(
    File databaseFile,
    List<int> songIds,
    bool favorite,
  ) => LibrarySnapshotService.runWrite(databaseFile.path, () {
    if (!databaseFile.existsSync()) {
      return <int>[];
    }

    final db = LibraryDatabaseService.openQueuedWriteDatabase(
      databaseFile.path,
    );
    try {
      final settings = _readPlaylistSettings(db);
      db.execute('BEGIN IMMEDIATE');
      try {
        final previous =
            db
                .select(
                  'SELECT ItemId FROM PlaylistItem WHERE State = 1 AND PlaylistId = ? AND ItemId IN (SELECT value FROM json_each(?))',
                  [settings.myFavoritesId, jsonEncode(songIds)],
                )
                .map((row) => row['ItemId'] as int)
                .toSet();
        final changed =
            songIds
                .toSet()
                .where((id) => previous.contains(id) != favorite)
                .toList();
        _setPlaylistSongsState(db, settings.myFavoritesId, changed, favorite);
        db.execute('COMMIT');
        return changed;
      } on Object {
        db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      db.dispose();
    }
  });

  void applySharedFavorites(Database db, List<int> liked, List<int> unliked) {
    final settings = _readPlaylistSettings(db);
    _setPlaylistSongsState(db, settings.myFavoritesId, liked, true);
    _setPlaylistSongsState(db, settings.myFavoritesId, unliked, false);
  }

  Future<void> addSongsToPlaylist(
    File databaseFile,
    int playlistId,
    List<int> songIds,
  ) => LibrarySnapshotService.runWrite(databaseFile.path, () {
    if (!databaseFile.existsSync()) {
      return;
    }

    final db = LibraryDatabaseService.openQueuedWriteDatabase(
      databaseFile.path,
    );
    try {
      db.execute('BEGIN IMMEDIATE');
      try {
        _setPlaylistSongsState(db, playlistId, songIds, true);
        db.execute('COMMIT');
      } on Object {
        db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      db.dispose();
    }
  });

  Future<void> removeSongsFromPlaylist(
    File databaseFile,
    int playlistId,
    List<int> songIds,
  ) => LibrarySnapshotService.runWrite(databaseFile.path, () {
    if (!databaseFile.existsSync()) {
      return;
    }

    final db = LibraryDatabaseService.openQueuedWriteDatabase(
      databaseFile.path,
    );
    try {
      db.execute('BEGIN IMMEDIATE');
      try {
        _setPlaylistSongsState(db, playlistId, songIds, false);
        db.execute('COMMIT');
      } on Object {
        db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      db.dispose();
    }
  });

  Future<void> reorderPlaylistSongs(
    File databaseFile,
    int playlistId,
    List<int> songIds, [
    PlaylistSortCriterion? sortCriterion,
  ]) => LibrarySnapshotService.runWrite(databaseFile.path, () {
    if (!databaseFile.existsSync()) {
      return;
    }

    final db = LibraryDatabaseService.openQueuedWriteDatabase(
      databaseFile.path,
    );
    try {
      final nextSongIds = _uniqueSongIds(songIds);
      final currentSongIds = _readPlaylistSongIds(db, playlistId);
      final currentSongIdSet = currentSongIds.toSet();
      if (currentSongIdSet.length <= 1) {
        return;
      }

      if (currentSongIdSet.length != nextSongIds.length ||
          nextSongIds.any((songId) => !currentSongIdSet.contains(songId))) {
        throw StateError(
          'Playlist reorder request is out of sync with the current playlist.',
        );
      }

      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute('UPDATE PlaylistItem SET State = ? WHERE PlaylistId = ?', [
          _inactiveState,
          playlistId,
        ]);
        _insertPlaylistSongsInOrder(db, playlistId, nextSongIds);
        if (sortCriterion != null) {
          db.execute('UPDATE Playlist SET Criterion = ? WHERE Id = ?', [
            _toStoredPlaylistSortCriterion(sortCriterion),
            playlistId,
          ]);
        }
        db.execute('COMMIT');
      } on Object {
        db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      db.dispose();
    }
  });

  _PlaylistSettings _readPlaylistSettings(Database db) {
    final rows = db.select('''
      SELECT
        MyFavorites AS myFavorites,
        NowPlaying AS nowPlaying
      FROM Settings
      ORDER BY Id
      LIMIT 1
    ''');
    return _PlaylistSettings(
      myFavoritesId: rows.isEmpty ? 0 : rows.first['myFavorites'] as int,
      nowPlayingId: rows.isEmpty ? 0 : rows.first['nowPlaying'] as int,
    );
  }

  String _validatePlaylistName(
    Database db,
    String name, {
    int? currentPlaylistId,
  }) {
    final nextName = name.trim();
    if (nextName.isEmpty) {
      throw ArgumentError('Playlist name cannot be empty.');
    }

    final rows = db.select(
      '''
      SELECT Id
      FROM Playlist
      WHERE Name = ?
        AND State = ?
        AND Type <> $_playlistTypeHistory
      LIMIT 1
    ''',
      [nextName, _activeState],
    );
    if (rows.isNotEmpty && rows.first['Id'] != currentPlaylistId) {
      throw PlaylistNameConflict(nextName);
    }

    return nextName;
  }

  void _setPlaylistSongsState(
    Database db,
    int playlistId,
    List<int> songIds,
    bool isActive,
  ) {
    final uniqueIds = _uniqueSongIds(songIds);
    if (uniqueIds.isEmpty) {
      return;
    }

    final placeholders = List.filled(uniqueIds.length, '?').join(', ');
    if (isActive) {
      db.execute(
        '''
        UPDATE PlaylistItem
        SET State = ?
        WHERE PlaylistId = ?
          AND ItemId IN ($placeholders)
      ''',
        [_inactiveState, playlistId, ...uniqueIds],
      );
      db.execute(
        '''
        UPDATE PlaylistItem
        SET State = ?
        WHERE Id IN (
          SELECT MAX(Id)
          FROM PlaylistItem
          WHERE PlaylistId = ?
            AND ItemId IN ($placeholders)
          GROUP BY ItemId
        )
      ''',
        [_activeState, playlistId, ...uniqueIds],
      );
      db.execute(
        '''
        INSERT INTO PlaylistItem (PlaylistId, ItemId, State)
        SELECT ?, Music.Id, ?
        FROM Music
        WHERE Music.Id IN ($placeholders)
          AND Music.State = ?
          AND NOT EXISTS (
            SELECT 1
            FROM PlaylistItem
            WHERE PlaylistItem.PlaylistId = ?
              AND PlaylistItem.ItemId = Music.Id
          )
      ''',
        [playlistId, _activeState, ...uniqueIds, _activeState, playlistId],
      );
      return;
    }

    db.execute(
      '''
      UPDATE PlaylistItem
      SET State = ?
      WHERE PlaylistId = ?
        AND ItemId IN ($placeholders)
    ''',
      [_inactiveState, playlistId, ...uniqueIds],
    );
  }

  void _insertPlaylistSongsInOrder(
    Database db,
    int playlistId,
    List<int> songIds,
  ) {
    final rows = List.filled(songIds.length, '(?, ?)').join(', ');
    db.execute(
      '''
      WITH OrderedSongs(SongId, Position) AS (
        VALUES $rows
      )
      INSERT INTO PlaylistItem (PlaylistId, ItemId, State)
      SELECT ?, OrderedSongs.SongId, ?
      FROM OrderedSongs
      JOIN Music
        ON Music.Id = OrderedSongs.SongId
       AND Music.State = ?
      ORDER BY OrderedSongs.Position
    ''',
      [
        ...songIds.indexed.expand((entry) => [entry.$2, entry.$1]),
        playlistId,
        _activeState,
        _activeState,
      ],
    );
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
}

class _PlaylistSettings {
  const _PlaylistSettings({
    required this.myFavoritesId,
    required this.nowPlayingId,
  });

  final int myFavoritesId;
  final int nowPlayingId;
}

List<int> _uniqueSongIds(List<int> songIds) {
  return songIds.map((songId) => songId).toSet().toList();
}
