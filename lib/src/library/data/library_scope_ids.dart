part of 'library_repository.dart';

extension LibraryScopeIds on LibraryRepository {
  Future<List<int>> resolveLocalSongIds(
    LibraryDataQuery query, {
    bool sortQueue = false,
  }) async {
    final file = await _resolveDatabaseFile();
    if (query.kind == LibraryQueryKind.lyrics)
      return _lyricsSearchService.searchSongIds(
        file,
        query.text,
        folderPath: query.folder ?? '',
        order: query.relevance ? null : query.order,
      );
    final queueFile = _resolveNowPlayingFile(file);
    await LibrarySnapshotService.waitForPendingOperations();
    return Isolate.run(() {
      final db = LibrarySnapshotService.openReadDatabase(file.path);
      try {
        db.execute('BEGIN');
        final List<int>? ids;
        List<int>? queue;
        if (query.kind == LibraryQueryKind.queue) {
          queue =
              query.useSongIds || query.songIds.isNotEmpty
                  ? query.songIds
                  : LibraryRepository._playbackHistoryService
                      .readNowPlaying(
                        db,
                        queueFile,
                        LibraryRepository._readService
                            .readLibrarySettings(db)
                            .nowPlayingId,
                      )
                      .songIds;
          if (query.text.isEmpty && !sortQueue) {
            db.execute('COMMIT');
            return queue;
          }
          ids = queue;
        } else if (query.kind == LibraryQueryKind.playlists &&
            query.playlistId != null) {
          ids =
              db
                  .select(
                    'SELECT ItemId FROM PlaylistItem WHERE State = 1 AND PlaylistId = ? ORDER BY Id',
                    [query.playlistId],
                  )
                  .map((row) => row['ItemId'] as int)
                  .toList();
        } else {
          ids =
              (isNasMusicSource(query.source) && query.useSongIds) ||
                      query.songIds.isNotEmpty
                  ? query.songIds
                  : null;
        }
        final selected = LibraryRepository._readService.readSongIds(
          db,
          songIds: ids,
          usePlaylistOrder: query.usePlaylistOrder,
          preserveOccurrences: sortQueue,
          includeInactive: sortQueue,
          source: query.kind == LibraryQueryKind.queue ? null : query.source,
          album:
              query.kind == LibraryQueryKind.album &&
                      query.albumNames.isEmpty &&
                      query.unknownAlbumArtistGroups.isEmpty
                  ? query.album
                  : null,
          albumNames: query.albumNames,
          unknownAlbumArtistGroups: query.unknownAlbumArtistGroups,
          directFolders: query.directFolders,
          recursiveFolders: query.recursiveFolders,
          artistNames: query.artists,
          folder: query.folder,
          text: query.text,
          favoritesOnly: query.kind == LibraryQueryKind.favorites,
          order: query.order,
          descending: query.descending,
          libraryIndex: query.libraryIndex,
          relevance: query.relevance,
          substringSearch: query.substringSearch,
          unknownArtist: query.unknownArtist,
          unknownAlbum: query.unknownAlbum,
        );
        db.execute('COMMIT');
        if (queue == null || sortQueue) return selected;
        final available = selected.toSet();
        return queue.where(available.contains).toList();
      } finally {
        db.dispose();
      }
    });
  }
}
