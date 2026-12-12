part of 'library_repository.dart';

mixin _LibraryRepositorySharedFiles {
  Future<File> _resolveDatabaseFile();
  Future<void> _migrateQueuePaths(File databaseFile);
  LibraryLyricsSearchService get _lyricsSearchService;
  void _invalidateLyricsCache(Iterable<int> songIds);

  Future<SongFileRelocation> renameLocalSongFile(
    LibrarySong song,
    String name,
  ) {
    if (!isValidSongFileBaseName(name)) {
      throw const MusicShareException('share.invalidFileName');
    }
    final folder = p.dirname(song.path);
    return relocateSharedSong(
      song,
      p.join(folder, '$name${p.extension(song.path)}'),
      null,
      folder,
    );
  }

  Future<SongFileRelocation> relocateSharedSong(
    LibrarySong song,
    String target,
    int? folderId,
    String root,
  ) async {
    final file = await _resolveDatabaseFile();
    await _migrateQueuePaths(file);
    final result = await const LibraryFileRelocationService().relocate(
      file,
      song.id,
      song.path,
      target,
      folderId,
      root,
    );
    _refreshAfterSongRelocation(file, result);
    return result;
  }

  void _refreshAfterSongRelocation(File file, SongFileRelocation result) {
    _invalidateLyricsCache([result.songId]);
    _lyricsSearchService.refreshSongIdsInBackground(file, [result.songId]);
  }

  Future<void> undoSharedSongRelocation(SongFileRelocation result) async {
    final file = await _resolveDatabaseFile();
    await _migrateQueuePaths(file);
    await const LibraryFileRelocationService().undo(file, result);
    _refreshAfterSongRelocation(file, result);
  }
}
