part of 'library_playlist_service.dart';

PlaylistSortCriterion _fromStoredPlaylistSortCriterion(int value) {
  switch (value) {
    case 1:
      return PlaylistSortCriterion.artist;
    case 2:
      return PlaylistSortCriterion.album;
    case 3:
      return PlaylistSortCriterion.duration;
    case 4:
      return PlaylistSortCriterion.playCount;
    case 5:
      return PlaylistSortCriterion.dateAdded;
    default:
      return PlaylistSortCriterion.title;
  }
}

int _toStoredPlaylistSortCriterion(PlaylistSortCriterion value) {
  switch (value) {
    case PlaylistSortCriterion.artist:
      return 1;
    case PlaylistSortCriterion.album:
      return 2;
    case PlaylistSortCriterion.duration:
      return 3;
    case PlaylistSortCriterion.playCount:
      return 4;
    case PlaylistSortCriterion.dateAdded:
      return 5;
    case PlaylistSortCriterion.title:
      return 0;
  }
}
