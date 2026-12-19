part of 'library_repository.dart';

extension LibrarySongReferences on LibraryRepository {
  Future<Map<int, String>> songReferences(
    List<int> ids, {
    bool includeInactive = false,
  }) async {
    final file = await _resolveDatabaseFile();
    await LibrarySnapshotService.waitForPendingOperations();
    return Isolate.run(() {
      final db = LibrarySnapshotService.openReadDatabase(file.path);
      try {
        return {
          for (final row in db.select(
            'SELECT Id, Path FROM Music WHERE ${includeInactive ? 'State >= 0' : 'State = 1'} AND Id IN (SELECT value FROM json_each(?))',
            [jsonEncode(ids)],
          ))
            row['Id'] as int: row['Path'] as String,
        };
      } finally {
        db.dispose();
      }
    });
  }

  Future<List<LibrarySong>> resolveSongDetails(
    List<int> ids, {
    Map<int, String>? references,
    bool refresh = true,
  }) async {
    final paths =
        references ?? await songReferences(ids, includeInactive: true);
    await loadRemoteSongDetails(paths, refresh: refresh);
    final file = await _resolveDatabaseFile();
    return const LibrarySnapshotService().readSongs(file.path, songIds: ids);
  }

  Future<bool> loadRemoteSongDetails(
    Map<int, String> paths, {
    required bool refresh,
  }) async {
    final groups = <String, Map<int, String>>{};
    for (final entry in paths.entries) {
      if (!isRemoteMusicPath(entry.value)) continue;
      final access = activeMusicShareAccess!;
      if (!access.isOnline(entry.value)) continue;
      final device = Uri.parse(entry.value).host;
      groups.putIfAbsent(device, () => {})[entry.key] = entry.value;
    }
    if (groups.isEmpty) return false;
    final access = activeMusicShareAccess!;
    final changes = await Future.wait(
      groups.entries.map(
        (entry) =>
            access.songRequests(entry.key).load(entry.value, (missing) async {
              await access.queryLibraryData(
                entry.key,
                LibraryDataQuery(
                  LibraryQueryKind.songs,
                  source: entry.key,
                  songIds: missing,
                ),
                references: entry.value,
              );
            }, refresh: refresh),
      ),
    );
    return changes.contains(true);
  }

  Future<List<int>> searchQueue(Map<int, String> paths, String text) async {
    final local = <int>[];
    final remote = <String, List<int>>{};
    for (final entry in paths.entries) {
      final source = LibrarySource.fromPath(entry.value);
      if (source is RemoteLibrarySource &&
          !isNasMusicSource(source.deviceId) &&
          !activeMusicShareAccess!
              .songRequests(source.deviceId)
              .contains(entry.key, entry.value)) {
        remote.putIfAbsent(source.deviceId, () => []).add(entry.key);
      } else {
        local.add(entry.key);
      }
    }
    final matches = await Future.wait([
      if (local.isNotEmpty)
        resolveLocalSongIds(
          LibraryDataQuery(
            LibraryQueryKind.queue,
            songIds: local,
            text: text,
            substringSearch: true,
          ),
        ),
      for (final entry in remote.entries)
        activeMusicShareAccess!.resolveSongIds(
          entry.key,
          LibraryDataQuery(
            LibraryQueryKind.songs,
            source: entry.key,
            songIds: entry.value,
            text: text,
            substringSearch: true,
          ),
          references: paths,
        ),
    ]);
    return matches.expand((ids) => ids).toList();
  }

  Future<void> applyRemoteSongFavorites(
    String device,
    List<int> hostIds,
    bool favorite,
  ) async {
    final file = await _resolveDatabaseFile();
    final paths = jsonEncode(
      hostIds.map((id) => remoteMusicPath(device, id)).toList(),
    );
    await LibrarySnapshotService.runWrite(file.path, () {
      final db = LibraryDatabaseService.openQueuedWriteDatabase(file.path);
      try {
        db.execute('BEGIN IMMEDIATE');
        final ids =
            db
                .select(
                  'SELECT Id FROM Music WHERE Path IN (SELECT value FROM json_each(?))',
                  [paths],
                )
                .map((row) => row['Id'] as int)
                .toList();
        LibraryRepository._playlistService.applySharedFavorites(
          db,
          favorite ? ids : const [],
          favorite ? const [] : ids,
        );
        db.execute('COMMIT');
      } finally {
        db.dispose();
      }
    });
  }

  Future<Map<int, int>> readNasCatalogReferences(String device) async {
    final file = await _resolveDatabaseFile();
    await LibrarySnapshotService.waitForPendingOperations();
    return Isolate.run(() {
      final db = LibrarySnapshotService.openReadDatabase(file.path);
      try {
        return {
          for (final row in db.select(
            'SELECT Id, Path FROM Music WHERE State = 1 AND Path LIKE ?',
            ['$remoteMusicScheme://$device/%'],
          ))
            int.parse(Uri.parse(row['Path'] as String).pathSegments.single):
                row['Id'] as int,
        };
      } finally {
        db.dispose();
      }
    });
  }

  Future<List<int>> cacheRemoteSongReferences(
    String device,
    List<int> hostIds,
  ) async {
    final file = await _resolveDatabaseFile();
    final paths = hostIds.map((id) => remoteMusicPath(device, id)).toList();
    return LibrarySnapshotService.runWrite(file.path, () {
      final db = LibraryDatabaseService.openQueuedWriteDatabase(file.path);
      try {
        db.execute('BEGIN IMMEDIATE');
        db.execute(
          '''INSERT INTO Music(Path,State)
          SELECT value,1 FROM json_each(?) WHERE 1
          ON CONFLICT(Path) DO UPDATE SET State=1
          WHERE Music.State<>1''',
          [jsonEncode(paths)],
        );
        final ids = {
          for (final row in db.select(
            'SELECT Id, Path FROM Music WHERE Path IN (SELECT value FROM json_each(?))',
            [jsonEncode(paths)],
          ))
            row['Path'] as String: row['Id'] as int,
        };
        db.execute('COMMIT');
        return [for (final path in paths) ids[path]!];
      } finally {
        db.dispose();
      }
    });
  }
}
