part of 'playlists_page.dart';

// ignore_for_file: invalid_use_of_protected_member

extension _PlaylistsPagePlaybackActions on _PlaylistsPageState {
  void _playTrack(
    LibraryContentData snapshot,
    SmPlayerI18n i18n,
    int trackId,
    List<int> queueSongIds,
  ) {
    replaceNowPlayingQueueAndPlayIndex(
      ref: ref,
      snapshot: snapshot,
      i18n: i18n,
      songIds: queueSongIds,
      queueIndex: queueSongIds.indexOf(trackId),
    );
  }

  void _playNext(LibraryContentData snapshot, int songId) {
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
