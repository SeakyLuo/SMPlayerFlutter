import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import 'library_database_service.dart';
import 'library_hidden_storage_service.dart';
import 'library_models.dart';
import 'library_pending_delete_service.dart';

const _activeState = 1;
const _inactiveState = 0;
const _recentRecordTypeSong = 0;

class LibraryLocalDeleteService {
  const LibraryLocalDeleteService({
    required LibraryHiddenStorageService hiddenStorageService,
    required LibraryPendingDeleteService pendingDeleteService,
  }) : _hiddenStorageService = hiddenStorageService;

  final LibraryHiddenStorageService _hiddenStorageService;

  Future<PendingSongDelete> beginDeleteSongFromDisk(
    File databaseFile,
    File pendingFile,
    int songId,
  ) async {
    final databasePath = databaseFile.path;
    final pendingPath = pendingFile.path;
    return LibraryDatabaseService.runWrite(
      databasePath,
      () =>
          _beginDeleteSongFromDiskInIsolate(databasePath, pendingPath, songId),
    );
  }

  Future<void> undoDeleteSongFromDisk(
    File databaseFile,
    File pendingFile,
    String deleteId,
  ) async {
    final databasePath = databaseFile.path;
    final pendingPath = pendingFile.path;
    await LibraryDatabaseService.runWrite(
      databasePath,
      () =>
          _undoDeleteSongFromDiskInIsolate(databasePath, pendingPath, deleteId),
    );
  }

  Future<PendingLocalItemsDelete> beginDeleteLocalItems(
    File databaseFile,
    File pendingFile,
    List<int> songIds,
    List<String> folderPaths,
  ) async {
    final databasePath = databaseFile.path;
    final pendingPath = pendingFile.path;
    return LibraryDatabaseService.runWrite(
      databasePath,
      () => _beginDeleteLocalItemsInIsolate(
        databasePath,
        pendingPath,
        songIds,
        folderPaths,
      ),
    );
  }

  Future<void> undoDeleteLocalItems(
    File databaseFile,
    File pendingFile,
    String deleteId,
  ) async {
    final databasePath = databaseFile.path;
    final pendingPath = pendingFile.path;
    await LibraryDatabaseService.runWrite(
      databasePath,
      () => _undoDeleteLocalItemsInIsolate(databasePath, pendingPath, deleteId),
    );
  }

  void deleteSongsInsideTransaction(
    Database db,
    List<int> songIds,
    List<String> songPaths,
  ) {
    _deleteSongsInsideTransaction(db, songIds, songPaths);
  }
}

Future<PendingSongDelete> _beginDeleteSongFromDiskInIsolate(
  String databasePath,
  String pendingPath,
  int songId,
) async {
  final service = LibraryLocalDeleteService(
    hiddenStorageService: const LibraryHiddenStorageService(),
    pendingDeleteService: const LibraryPendingDeleteService(),
  );
  final pendingDeleteService = const LibraryPendingDeleteService();
  final databaseFile = File(databasePath);
  final pendingFile = File(pendingPath);
  return service._beginDeleteSongFromDisk(
    databaseFile,
    pendingFile,
    songId,
    pendingDeleteService,
  );
}

Future<void> _undoDeleteSongFromDiskInIsolate(
  String databasePath,
  String pendingPath,
  String deleteId,
) async {
  final service = LibraryLocalDeleteService(
    hiddenStorageService: const LibraryHiddenStorageService(),
    pendingDeleteService: const LibraryPendingDeleteService(),
  );
  final pendingDeleteService = const LibraryPendingDeleteService();
  await service._undoDeleteSongFromDisk(
    File(databasePath),
    File(pendingPath),
    deleteId,
    pendingDeleteService,
  );
}

Future<PendingLocalItemsDelete> _beginDeleteLocalItemsInIsolate(
  String databasePath,
  String pendingPath,
  List<int> songIds,
  List<String> folderPaths,
) async {
  final service = LibraryLocalDeleteService(
    hiddenStorageService: const LibraryHiddenStorageService(),
    pendingDeleteService: const LibraryPendingDeleteService(),
  );
  final pendingDeleteService = const LibraryPendingDeleteService();
  return service._beginDeleteLocalItems(
    File(databasePath),
    File(pendingPath),
    songIds,
    folderPaths,
    pendingDeleteService,
  );
}

Future<void> _undoDeleteLocalItemsInIsolate(
  String databasePath,
  String pendingPath,
  String deleteId,
) async {
  final service = LibraryLocalDeleteService(
    hiddenStorageService: const LibraryHiddenStorageService(),
    pendingDeleteService: const LibraryPendingDeleteService(),
  );
  final pendingDeleteService = const LibraryPendingDeleteService();
  await service._undoDeleteLocalItems(
    File(databasePath),
    File(pendingPath),
    deleteId,
    pendingDeleteService,
  );
}

extension _LibraryLocalDeleteServiceIsolateWork on LibraryLocalDeleteService {
  Future<PendingSongDelete> _beginDeleteSongFromDisk(
    File databaseFile,
    File pendingFile,
    int songId,
    LibraryPendingDeleteService pendingDeleteService,
  ) async {
    final db = LibraryDatabaseService.openQueuedWriteDatabase(
      databaseFile.path,
    );
    try {
      final songPath = _readActiveSongPath(db, songId);
      final record = PendingSongDeleteRecord(
        id: 'delete-${DateTime.now().microsecondsSinceEpoch}-$songId',
        songId: songId,
        songPath: songPath,
        musicArtistIds: _readActiveRowIds(db, 'MusicArtist', 'MusicId', songId),
        playlistItemIds: _readActiveRowIds(
          db,
          'PlaylistItem',
          'ItemId',
          songId,
        ),
        recentRecordIds: _readActiveRecentSongRowIds(db, songId),
        hiddenStorageItemIds: _readActiveHiddenFileRowIds(db, songPath),
      );
      await pendingDeleteService.prependRecord(pendingFile, record);

      db.execute('BEGIN IMMEDIATE');
      try {
        _deleteSongsInsideTransaction(db, [songId], [songPath]);
        db.execute('COMMIT');
      } on Object {
        db.execute('ROLLBACK');
        await pendingDeleteService.removeRecord(pendingFile, record.id);
        rethrow;
      }
      return PendingSongDelete(id: record.id, songId: songId);
    } finally {
      db.dispose();
    }
  }

  Future<void> _undoDeleteSongFromDisk(
    File databaseFile,
    File pendingFile,
    String deleteId,
    LibraryPendingDeleteService pendingDeleteService,
  ) async {
    final records = await pendingDeleteService.readRecords(pendingFile);
    final record = pendingDeleteService.findSongDeleteRecord(records, deleteId);
    final db = LibraryDatabaseService.openQueuedWriteDatabase(
      databaseFile.path,
    );
    try {
      db.execute('BEGIN IMMEDIATE');
      try {
        _restoreDeletedSongInsideTransaction(db, record);
        db.execute('COMMIT');
      } on Object {
        db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      db.dispose();
    }
    await pendingDeleteService.removeRecord(pendingFile, deleteId);
  }

  Future<PendingLocalItemsDelete> _beginDeleteLocalItems(
    File databaseFile,
    File pendingFile,
    List<int> songIds,
    List<String> folderPaths,
    LibraryPendingDeleteService pendingDeleteService,
  ) async {
    if (songIds.isEmpty && folderPaths.isEmpty) {
      return const PendingLocalItemsDelete(
        id: '',
        songIds: [],
        folderPaths: [],
      );
    }

    final db = LibraryDatabaseService.openQueuedWriteDatabase(
      databaseFile.path,
    );
    try {
      final songRows = _readActiveSongsForLocalItems(db, songIds, folderPaths);
      final effectiveSongIds = songRows.map((row) => row.id).toList();
      final targetPaths = [
        ...songRows
            .map((row) => row.path)
            .where(
              (songPath) =>
                  !folderPaths.any(
                    (folderPath) => _isPathInsideFolder(songPath, folderPath),
                  ),
            ),
        ...folderPaths,
      ];
      final record = PendingLocalItemsDeleteRecord(
        id: 'delete-local-${DateTime.now().microsecondsSinceEpoch}',
        songIds: effectiveSongIds,
        folderPaths: folderPaths.toList(),
        targetPaths: targetPaths,
        musicIds: effectiveSongIds,
        musicArtistIds: _readActiveRowsForSongIds(
          db,
          'MusicArtist',
          'MusicId',
          effectiveSongIds,
        ),
        playlistItemIds: _readActiveRowsForSongIds(
          db,
          'PlaylistItem',
          'ItemId',
          effectiveSongIds,
        ),
        recentRecordIds: _readActiveRecentSongRowsForSongIds(
          db,
          effectiveSongIds,
        ),
        hiddenStorageItemIds: [
          ..._readActiveHiddenFileRowsForPaths(
            db,
            songRows.map((row) => row.path).toList(),
          ),
          ..._readActiveHiddenFolderRowsForPaths(db, folderPaths),
        ],
        folderIds: _readActiveFolderRowIdsForPaths(db, folderPaths),
        fileIds: _readActiveFileRowIdsForPaths(
          db,
          songRows.map((row) => row.path).toList(),
          folderPaths,
        ),
      );
      await pendingDeleteService.prependRecord(pendingFile, record);

      db.execute('BEGIN IMMEDIATE');
      try {
        if (songRows.isNotEmpty) {
          _deleteSongsInsideTransaction(
            db,
            effectiveSongIds,
            songRows.map((row) => row.path).toList(),
          );
        }
        _hiddenStorageService.updateFolderPathStateInsideTransaction(
          db,
          folderPaths,
          _inactiveState,
        );
        db.execute('COMMIT');
      } on Object {
        db.execute('ROLLBACK');
        await pendingDeleteService.removeRecord(pendingFile, record.id);
        rethrow;
      }

      return PendingLocalItemsDelete(
        id: record.id,
        songIds: record.songIds,
        folderPaths: record.folderPaths,
      );
    } finally {
      db.dispose();
    }
  }

  Future<void> _undoDeleteLocalItems(
    File databaseFile,
    File pendingFile,
    String deleteId,
    LibraryPendingDeleteService pendingDeleteService,
  ) async {
    final records = await pendingDeleteService.readRecords(pendingFile);
    final record = pendingDeleteService.findLocalItemsDeleteRecord(
      records,
      deleteId,
    );
    final db = LibraryDatabaseService.openQueuedWriteDatabase(
      databaseFile.path,
    );
    try {
      db.execute('BEGIN IMMEDIATE');
      try {
        _restoreDeletedLocalItemsInsideTransaction(db, record);
        db.execute('COMMIT');
      } on Object {
        db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      db.dispose();
    }
    await pendingDeleteService.removeRecord(pendingFile, deleteId);
  }

  void _deleteSongsInsideTransaction(
    Database db,
    List<int> songIds,
    List<String> songPaths,
  ) {
    final songPlaceholders = List.filled(songIds.length, '?').join(', ');
    db.execute(
      '''
      UPDATE Music
      SET State = ?
      WHERE Id IN ($songPlaceholders)
    ''',
      [_inactiveState, ...songIds],
    );
    db.execute(
      '''
      UPDATE MusicArtist
      SET State = ?
      WHERE MusicId IN ($songPlaceholders)
    ''',
      [_inactiveState, ...songIds],
    );
    db.execute(
      '''
      UPDATE PlaylistItem
      SET State = ?
      WHERE ItemId IN ($songPlaceholders)
    ''',
      [_inactiveState, ...songIds],
    );
    db.execute(
      '''
      UPDATE RecentRecord
      SET State = ?
      WHERE Type = $_recentRecordTypeSong
        AND ItemId IN ($songPlaceholders)
    ''',
      [_inactiveState, ...songIds.map((songId) => songId.toString())],
    );

    final pathPlaceholders = List.filled(songPaths.length, '?').join(', ');
    db.execute(
      '''
      UPDATE File
      SET State = ?
      WHERE Path IN ($pathPlaceholders)
    ''',
      [_inactiveState, ...songPaths],
    );
    db.execute(
      '''
      UPDATE HiddenStorageItem
      SET State = ?
      WHERE Type = 'file'
        AND Path IN ($pathPlaceholders)
    ''',
      [_inactiveState, ...songPaths],
    );
  }

  String _readActiveSongPath(Database db, int songId) {
    final rows = db.select(
      '''
      SELECT Path AS path
      FROM Music
      WHERE Id = ?
        AND State = ?
      LIMIT 1
    ''',
      [songId, _activeState],
    );
    return rows.first['path'] as String;
  }

  List<({int id, String path})> _readActiveSongsForLocalItems(
    Database db,
    List<int> songIds,
    List<String> folderPaths,
  ) {
    final clauses = <String>[];
    final args = <Object?>[];
    if (songIds.isNotEmpty) {
      clauses.add('Id IN (${List.filled(songIds.length, '?').join(', ')})');
      args.addAll(songIds);
    }
    for (final folderPath in folderPaths) {
      clauses.add('(Path LIKE ? OR Path LIKE ?)');
      args
        ..add('$folderPath/%')
        ..add('$folderPath\\%');
    }

    final rows = db.select(
      '''
      SELECT Id AS id, Path AS path
      FROM Music
      WHERE State = ?
        AND (${clauses.join(' OR ')})
    ''',
      [_activeState, ...args],
    );
    return [
      for (final row in rows)
        (id: row['id'] as int, path: row['path'] as String),
    ];
  }

  void _restoreDeletedSongInsideTransaction(
    Database db,
    PendingSongDeleteRecord record,
  ) {
    db.execute('UPDATE Music SET State = ? WHERE Id = ?', [
      _activeState,
      record.songId,
    ]);
    db.execute('UPDATE File SET State = ? WHERE Path = ?', [
      _activeState,
      record.songPath,
    ]);
    _restoreRowsById(db, 'MusicArtist', record.musicArtistIds);
    _restoreRowsById(db, 'PlaylistItem', record.playlistItemIds);
    _restoreRowsById(db, 'RecentRecord', record.recentRecordIds);
    _restoreRowsById(db, 'HiddenStorageItem', record.hiddenStorageItemIds);
  }

  void _restoreDeletedLocalItemsInsideTransaction(
    Database db,
    PendingLocalItemsDeleteRecord record,
  ) {
    _restoreRowsById(db, 'Music', record.musicIds);
    _restoreRowsById(db, 'MusicArtist', record.musicArtistIds);
    _restoreRowsById(db, 'PlaylistItem', record.playlistItemIds);
    _restoreRowsById(db, 'RecentRecord', record.recentRecordIds);
    _restoreRowsById(db, 'HiddenStorageItem', record.hiddenStorageItemIds);
    _restoreRowsById(db, 'Folder', record.folderIds);
    _restoreRowsById(db, 'File', record.fileIds);
  }

  void _restoreRowsById(Database db, String table, List<int> rowIds) {
    if (rowIds.isEmpty) {
      return;
    }

    final placeholders = List.filled(rowIds.length, '?').join(', ');
    db.execute(
      '''
      UPDATE $table
      SET State = ?
      WHERE Id IN ($placeholders)
    ''',
      [_activeState, ...rowIds],
    );
  }

  List<int> _readActiveRowIds(
    Database db,
    String table,
    String column,
    int value,
  ) {
    return db
        .select(
          '''
          SELECT Id AS id
          FROM $table
          WHERE $column = ?
            AND State = ?
        ''',
          [value, _activeState],
        )
        .map((row) => row['id'] as int)
        .toList();
  }

  List<int> _readActiveRecentSongRowIds(Database db, int songId) {
    return db
        .select(
          '''
          SELECT Id AS id
          FROM RecentRecord
          WHERE Type = $_recentRecordTypeSong
            AND ItemId = ?
            AND State = ?
        ''',
          [songId.toString(), _activeState],
        )
        .map((row) => row['id'] as int)
        .toList();
  }

  List<int> _readActiveHiddenFileRowIds(Database db, String songPath) {
    return db
        .select(
          '''
          SELECT Id AS id
          FROM HiddenStorageItem
          WHERE Type = 'file'
            AND Path = ?
            AND State = ?
        ''',
          [songPath, _activeState],
        )
        .map((row) => row['id'] as int)
        .toList();
  }

  List<int> _readActiveRowsForSongIds(
    Database db,
    String table,
    String column,
    List<int> songIds,
  ) {
    if (songIds.isEmpty) {
      return const [];
    }

    final placeholders = List.filled(songIds.length, '?').join(', ');
    return db
        .select(
          '''
          SELECT Id AS id
          FROM $table
          WHERE $column IN ($placeholders)
            AND State = ?
        ''',
          [...songIds, _activeState],
        )
        .map((row) => row['id'] as int)
        .toList();
  }

  List<int> _readActiveRecentSongRowsForSongIds(
    Database db,
    List<int> songIds,
  ) {
    if (songIds.isEmpty) {
      return const [];
    }

    final placeholders = List.filled(songIds.length, '?').join(', ');
    return db
        .select(
          '''
          SELECT Id AS id
          FROM RecentRecord
          WHERE Type = $_recentRecordTypeSong
            AND ItemId IN ($placeholders)
            AND State = ?
        ''',
          [...songIds.map((songId) => songId.toString()), _activeState],
        )
        .map((row) => row['id'] as int)
        .toList();
  }

  List<int> _readActiveHiddenFileRowsForPaths(
    Database db,
    List<String> songPaths,
  ) {
    if (songPaths.isEmpty) {
      return const [];
    }

    final placeholders = List.filled(songPaths.length, '?').join(', ');
    return db
        .select(
          '''
          SELECT Id AS id
          FROM HiddenStorageItem
          WHERE Type = 'file'
            AND Path IN ($placeholders)
            AND State = ?
        ''',
          [...songPaths, _activeState],
        )
        .map((row) => row['id'] as int)
        .toList();
  }

  List<int> _readActiveHiddenFolderRowsForPaths(
    Database db,
    List<String> folderPaths,
  ) {
    if (folderPaths.isEmpty) {
      return const [];
    }

    final placeholders = List.filled(folderPaths.length, '?').join(', ');
    return db
        .select(
          '''
          SELECT Id AS id
          FROM HiddenStorageItem
          WHERE Type = 'folder'
            AND Path IN ($placeholders)
            AND State = ?
        ''',
          [...folderPaths, _activeState],
        )
        .map((row) => row['id'] as int)
        .toList();
  }

  List<int> _readActiveFolderRowIdsForPaths(
    Database db,
    List<String> folderPaths,
  ) {
    if (folderPaths.isEmpty) {
      return const [];
    }

    final clauses = folderPaths
        .map((_) => '(Path = ? OR Path LIKE ? OR Path LIKE ?)')
        .join(' OR ');
    return db
        .select(
          '''
          SELECT Id AS id
          FROM Folder
          WHERE State = ?
            AND ($clauses)
        ''',
          [
            _activeState,
            for (final folderPath in folderPaths) ...[
              folderPath,
              '$folderPath/%',
              '$folderPath\\%',
            ],
          ],
        )
        .map((row) => row['id'] as int)
        .toList();
  }

  List<int> _readActiveFileRowIdsForPaths(
    Database db,
    List<String> songPaths,
    List<String> folderPaths,
  ) {
    final clauses = <String>[];
    final args = <Object?>[];
    if (songPaths.isNotEmpty) {
      clauses.add('Path IN (${List.filled(songPaths.length, '?').join(', ')})');
      args.addAll(songPaths);
    }
    for (final folderPath in folderPaths) {
      clauses.add('(Path LIKE ? OR Path LIKE ?)');
      args
        ..add('$folderPath/%')
        ..add('$folderPath\\%');
    }
    if (clauses.isEmpty) {
      return const [];
    }

    return db
        .select(
          '''
          SELECT Id AS id
          FROM File
          WHERE State = ?
            AND (${clauses.join(' OR ')})
        ''',
          [_activeState, ...args],
        )
        .map((row) => row['id'] as int)
        .toList();
  }
}

bool _isPathInsideFolder(String itemPath, String folderPath) {
  return itemPath.startsWith('$folderPath/') ||
      itemPath.startsWith('$folderPath\\');
}
