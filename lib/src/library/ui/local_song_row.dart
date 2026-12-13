part of 'grid_view_music.dart';

class CompactLocalSongRow extends StatelessWidget {
  const CompactLocalSongRow({
    super.key,
    required this.song,
    required this.selected,
    required this.current,
    required this.playing,
    required this.selectionMode,
    required this.i18n,
    required this.onPlay,
    required this.onPlayButton,
    required this.onTogglePlayPause,
    required this.onToggleSelection,
    required this.onPlayNext,
    required this.onToggleFavorite,
    required this.onAddSong,
    required this.onOpenMenu,
  });

  final LibrarySong song;
  final bool selected;
  final bool current;
  final bool playing;
  final bool selectionMode;
  final SmPlayerI18n i18n;
  final VoidCallback onPlay;
  final VoidCallback onPlayButton;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onToggleSelection;
  final VoidCallback onPlayNext;
  final VoidCallback onToggleFavorite;
  final FutureOr<void> Function(Offset) onAddSong;
  final FutureOr<void> Function(Offset) onOpenMenu;

  @override
  Widget build(BuildContext context) {
    return PlaylistControlItem(
      song: song,
      current: current,
      playing: playing,
      selected: selected,
      selectionMode: selectionMode,
      longPressMenuEnabled: false,
      showAlbum: true,
      variant: PlaylistControlItemVariant.compact,
      showCompactPrimaryActions: true,
      collapseCompactPrimaryActions: true,
      keepFavoriteActionInCompact: true,
      keepAddToActionInCompact: true,
      playNextLabel: i18n.t('context.playNext'),
      addToPlaylistLabel: i18n.t('context.addToPlaylist'),
      favoriteLabel:
          song.favorite
              ? i18n.t('context.removeFavorite')
              : i18n.t('context.addFavorite'),
      moreLabel: i18n.t('player.more'),
      onActivateRow: onPlay,
      onPlayTrack: onPlayButton,
      onTogglePlayPause: onTogglePlayPause,
      onToggleSelection: onToggleSelection,
      onPlayNextClick: onPlayNext,
      onToggleFavoriteClick: onToggleFavorite,
      onAddToPlaylistClick:
          (buttonContext) => invokeAtButtonBottom(buttonContext, onAddSong),
      onSeeArtist: (artist) {
        context.go('/artists?artist=${Uri.encodeQueryComponent(artist)}');
      },
      onSeeAlbum: () {
        context.go(
          '/albums?album=${Uri.encodeQueryComponent(displayAlbum(song, i18n))}',
        );
      },
      onOpenContextMenu: onOpenMenu,
    );
  }
}
