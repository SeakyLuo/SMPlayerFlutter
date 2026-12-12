part of 'library_repository.dart';

mixin _LibraryRepositorySongEditing on _LibraryDataSources {
  Future<List<LibrarySong>> getLibrarySongs({required List<int> songIds});
  void _invalidateLyricsCache(Iterable<int> songIds);
  Future<SongFileRelocation> renameLocalSongFile(LibrarySong song, String name);
  Future<void> undoSharedSongRelocation(SongFileRelocation result);

  Future<SongPropertiesSnapshot> getSongProperties(int songId) async {
    final song = (await getLibrarySongs(songIds: [songId])).single;
    return dataSource(song.source).getProperty(song);
  }

  Future<SongFileRelocation?> updateSongProperties(
    int songId,
    SongPropertiesUpdate? update, {
    String? fileName,
  }) async {
    final song = (await getLibrarySongs(songIds: [songId])).single;
    final relocation =
        fileName != null && p.basenameWithoutExtension(song.path) != fileName
            ? await renameLocalSongFile(song, fileName)
            : null;
    try {
      if (update != null) {
        await dataSource(song.source).updateProperty(
          relocation == null
              ? song
              : song.copyWith(path: relocation.paths.first.$2),
          update,
        );
      }
    } catch (_) {
      if (relocation != null) await undoSharedSongRelocation(relocation);
      rethrow;
    }
    if (relocation != null) activeMusicShareAccess?.localDataChanged('library');
    return relocation;
  }

  Future<void> updateSongPlayCount(int songId, int playCount) async {
    final song = (await getLibrarySongs(songIds: [songId])).single;
    await dataSource(song.source).updatePlayCount(song, playCount);
  }

  Future<void> saveSongLyrics(int songId, String rawLyrics) async {
    final song = (await getLibrarySongs(songIds: [songId])).single;
    await dataSource(song.source).saveLyrics(song, rawLyrics);
    _invalidateLyricsCache([songId]);
  }

  Future<void> saveSongArtwork(int songId, String sourcePath) =>
      _writeSongArtwork(songId, sourcePath);
  Future<void> deleteSongArtwork(int songId) => _writeSongArtwork(songId, null);
  Future<void> _writeSongArtwork(int songId, String? sourcePath) async {
    final song = (await getLibrarySongs(songIds: [songId])).single;
    await dataSource(
      song.source,
    ).writeArtwork({song.id: song.path}, sourcePath);
  }
}
