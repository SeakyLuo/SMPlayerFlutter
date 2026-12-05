part of 'library_repository.dart';

typedef _StartupSettings =
    ({
      bool shouldCheck,
      settings.SettingsSnapshot? snapshot,
      List<String> attempts,
    });

Future<_StartupSettings> _readStartupSettings(String path) async {
  const delays = [Duration(milliseconds: 200), Duration(milliseconds: 600)];
  final attempts = <String>[];
  for (var retry = 0; ; retry++) {
    final timer = Stopwatch()..start();
    final attempt = retry + 1;
    var stage = 'openConnection';
    try {
      final db = LibraryDatabaseService.openQueuedWriteDatabase(path);
      try {
        stage = 'readSchemaVersion';
        var shouldCheck = false;
        LibraryRepository._database.initializeLibrarySchema(
          db,
          beforeMigration: (version) {
            stage = 'probeSchema';
            shouldCheck =
                version < LibraryDatabaseService.schemaVersion &&
                _hasLegacyStartupArtistSplitCandidates(db);
            stage = 'initializeSchema';
          },
        );
        stage = 'cleanPlaylistItems';
        LibraryRepository._playlistService.cleanupInvalidPlaylistItems(db);
        stage = 'cleanPlaybackHistory';
        LibraryRepository._playbackHistoryService.cleanupInvalidRecentPlayed(
          db,
        );
        stage = 'cleanLastPlaylist';
        LibraryRepository._playlistService.cleanupInvalidLastPlaylist(db);
        stage = 'readSettings';
        final rows = db.select(
          'SELECT * FROM Settings ORDER BY Id DESC LIMIT 1',
        );
        final snapshot =
            rows.isEmpty
                ? null
                : LibraryRepository._settingsService.settingsSnapshotFromRow(
                  rows.single,
                );
        if (retry > 0) {
          attempts.add(
            'Library startup recovered: attempt=$attempt; '
            'elapsedMs=${timer.elapsedMilliseconds}',
          );
        }
        return (
          shouldCheck: shouldCheck,
          snapshot: snapshot,
          attempts: attempts,
        );
      } finally {
        db.dispose();
      }
    } on SqliteException catch (error, stackTrace) {
      // Retry only the initial connection and probe, before any mutations.
      if ((stage != 'openConnection' &&
              stage != 'readSchemaVersion' &&
              stage != 'probeSchema') ||
          error.extendedResultCode != SqlExtendedError.SQLITE_IOERR_TRUNCATE ||
          retry == delays.length) {
        throw _StartupSqliteFailure(
          error,
          stackTrace,
          stage,
          attempt,
          attempts,
        );
      }
      final delay = delays[retry];
      attempts.add(
        'Retrying library startup: attempt=$attempt; stage=$stage; '
        'extendedCode=${error.extendedResultCode}; '
        'elapsedMs=${timer.elapsedMilliseconds}; nextDelayMs=${delay.inMilliseconds}',
      );
      await Future<void>.delayed(delay);
    }
  }
}

bool _hasLegacyStartupArtistSplitCandidates(Database db) {
  final tables = db.select(
    "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('Music', 'MusicArtist')",
  );
  return tables.length == 1 &&
      tables.single['name'] == 'Music' &&
      db.select('SELECT 1 FROM Music LIMIT 1').isNotEmpty;
}

// Log in the caller isolate, where desktop log path resolution is available.
void _logStartupDatabaseAttempts(List<String> attempts) {
  for (final attempt in attempts) {
    SystemLog.warning(attempt);
  }
}

class _StartupSqliteFailure implements Exception {
  const _StartupSqliteFailure(
    this.error,
    this.stackTrace,
    this.stage,
    this.attempt,
    this.attempts,
  );

  final SqliteException error;
  final StackTrace stackTrace;
  final String stage;
  final int attempt;
  final List<String> attempts;

  Future<void> log(String path, int elapsedMs) async {
    var details = '';
    if (error.extendedResultCode == SqlExtendedError.SQLITE_IOERR_TRUNCATE) {
      final files = await Future.wait([
        for (final suffix in ['', '-wal', '-shm', '-journal'])
          File('$path$suffix').stat(),
      ]);
      details =
          '; file sizes: database=${files[0].size}, wal=${files[1].size}, '
          'shm=${files[2].size}, journal=${files[3].size}';
    }
    SystemLog.error(
      'Library startup failed: attempt=$attempt; stage=$stage; '
      'extendedCode=${error.extendedResultCode}; elapsedMs=$elapsedMs$details',
      error,
      stackTrace,
    );
  }
}
