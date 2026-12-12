part of 'recent_page.dart';

// ignore_for_file: invalid_use_of_protected_member

extension _RecentPagePlaybackActions on _RecentPageState {
  void _openRecentBrowse(RecentBrowseView view) {
    final target = view.entry.itemId;
    switch (view.entry.type) {
      case RecentBrowseType.song:
        setState(() {
          _musicDialog = (song: view.song!, mode: SongDialogMode.properties);
        });
        return;
      case RecentBrowseType.artist:
        context.go(
          Uri(
            path: '/artists',
            queryParameters: {'artist': target, 'origin': 'recentBrowse'},
          ).toString(),
        );
        return;
      case RecentBrowseType.album:
        context.go(
          Uri(
            path: '/albums',
            queryParameters: {'album': target, 'origin': 'recentBrowse'},
          ).toString(),
        );
        return;
      case RecentBrowseType.playlist:
        context.go('/playlists/$target?origin=recentBrowse');
        return;
    }
  }

  void _playSong(LibrarySong song, List<int> queueSongIds, [int? queueIndex]) {
    final snapshot = ref.read(recentPageDataProvider).value!;
    unawaited(
      replaceNowPlayingQueueAndPlayIndexFromSongs(
        ref: ref,
        songs: snapshot.songs,
        persistedSongIds: snapshot.nowPlaying.songIds,
        i18n: context.smPlayerI18n,
        songIds: queueSongIds,
        queueIndex: queueIndex ?? queueSongIds.indexOf(song.id),
        showQueueUpdatedNotification: false,
      ),
    );
  }

  void _playSongIds(List<int> songIds) {
    if (songIds.isEmpty) {
      return;
    }

    final snapshot = ref.read(recentPageDataProvider).value!;
    replaceNowPlayingQueueAndPlayIndexFromSongs(
      ref: ref,
      songs: snapshot.songs,
      persistedSongIds: snapshot.nowPlaying.songIds,
      i18n: context.smPlayerI18n,
      songIds: songIds,
      queueIndex: 0,
    );
  }

  void _playShuffledSongIds(List<int> songIds) {
    _playSongIds(songIds.toList()..shuffle());
  }

  void _recordRecentCollectionPlayed(Future<void> Function() record) {
    unawaited(_recordRecentCollectionPlayedAsync(record));
  }

  Future<void> _recordRecentCollectionPlayedAsync(
    Future<void> Function() record,
  ) async {
    await record();
  }

  String _routeForSearchHistory(SearchHistoryEntry entry) {
    final query = Uri.encodeQueryComponent(entry.query);
    return switch (entry.type) {
      SearchHistoryType.sidebar => '/search?query=$query',
      SearchHistoryType.artists => '/artists?artist=$query',
      SearchHistoryType.albums => '/albums?album=$query',
      SearchHistoryType.songs => '/songs?search=$query',
      SearchHistoryType.playlists => '/playlists?search=$query',
      SearchHistoryType.folders => '/search?type=folders',
    };
  }

  void _playNext(int songId) {
    final snapshot = ref.read(recentPageDataProvider).value!;
    playSongNextWithUndo(
      context: context,
      ref: ref,
      i18n: context.smPlayerI18n,
      persistedSongIds: snapshot.nowPlaying.songIds,
      songId: songId,
      songTitle: snapshot.songs.firstWhere((song) => song.id == songId).title,
    );
  }
}
