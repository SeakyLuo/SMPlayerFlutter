part of 'library_local_move_service.dart';

typedef _LocalMoveChanges =
    ({
      List<LocalSongMove> songs,
      List<LocalFolderMove> folders,
      List<_LocalFileMove> files,
      List<String> inactiveFolders,
    });

Future<LocalItemsMoveResult> _runLocalMoveTask(
  _LocalMoveTask task,
  LocalMoveConflictResolver? resolveConflict,
) async {
  final port = ReceivePort();
  task.replyChannel = port.sendPort;
  task.canResolveConflict = resolveConflict != null;
  final subscription = port.listen((message) async {
    if (message case (
      final _LocalMoveChanges changes,
      final SendPort replyPort,
    )) {
      try {
        replyPort.send(
          await LibraryDatabaseService.runWrite(
            task.databasePath,
            _LocalMoveCommit(task.databasePath, changes).call,
          ),
        );
      } catch (error, stackTrace) {
        replyPort.send((error, stackTrace));
      }
      return;
    }
    final (sourcePath, targetPath, replyPort) =
        message as (String, String, SendPort);
    try {
      replyPort.send(await resolveConflict!(sourcePath, targetPath));
    } catch (error, stackTrace) {
      replyPort.send((error, stackTrace));
    }
  });
  try {
    return await Isolate.run(task.call);
  } finally {
    await subscription.cancel();
    port.close();
  }
}

class _LocalMoveTask {
  _LocalMoveTask(
    this.databasePath,
    this.songIds,
    this.folderPaths,
    this.targetFolderPath,
  );

  final String databasePath;
  final List<int> songIds;
  final List<String> folderPaths;
  final String targetFolderPath;
  late final SendPort replyChannel;
  late final bool canResolveConflict;

  Future<LocalItemsMoveResult> call() {
    return const LibraryLocalMoveService()._moveLocalItemsToFolderInBackground(
      File(databasePath),
      songIds,
      folderPaths,
      targetFolderPath,
      resolveConflict: canResolveConflict ? _resolveConflict : null,
      commit: _commit,
    );
  }

  Future<LocalItemsMoveResult> _commit(_LocalMoveChanges changes) async {
    final reply = ReceivePort();
    try {
      replyChannel.send((changes, reply.sendPort));
      final response = await reply.first;
      if (response is LocalItemsMoveResult) return response;
      final (error, stackTrace) = response as (Object, StackTrace);
      Error.throwWithStackTrace(error, stackTrace);
    } finally {
      reply.close();
    }
  }

  Future<LocalMoveConflictResolution> _resolveConflict(
    String sourcePath,
    String targetPath,
  ) async {
    final replyPort = ReceivePort();
    try {
      replyChannel.send((sourcePath, targetPath, replyPort.sendPort));
      final response = await replyPort.first;
      if (response is LocalMoveConflictResolution) return response;
      final (error, stackTrace) = response as (Object, StackTrace);
      Error.throwWithStackTrace(error, stackTrace);
    } finally {
      replyPort.close();
    }
  }
}

class _LocalMoveCommit {
  const _LocalMoveCommit(this.databasePath, this.changes);

  final String databasePath;
  final _LocalMoveChanges changes;

  LocalItemsMoveResult call() =>
      const LibraryLocalMoveService()._commitMove(databasePath, changes);
}

class _UndoLocalMoveTask {
  const _UndoLocalMoveTask(this.databasePath, this.result);

  final String databasePath;
  final LocalItemsMoveResult result;

  Future<void> call() => const LibraryLocalMoveService()
      ._undoMoveLocalItemsInBackground(File(databasePath), result);
}
