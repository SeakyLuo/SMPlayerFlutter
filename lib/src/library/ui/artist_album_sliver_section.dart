part of 'artists_page.dart';

class _ArtistAlbumSliverSection extends ConsumerStatefulWidget {
  const _ArtistAlbumSliverSection({
    super.key,
    required this.album,
    required this.artistName,
    required this.responsive,
    required this.multiSelect,
    required this.selectedSongIds,
    required this.i18n,
    required this.queueSongIds,
    required this.selectedTrackId,
    required this.isPlaying,
    required this.onPlaySongs,
    required this.onOpenAlbumMenu,
    required this.onPlayTrack,
    required this.onPlaySong,
    required this.onTogglePlayPause,
    required this.onPlayNext,
    required this.onToggleFavorite,
    required this.onOpenSongAddToMenu,
    required this.onToggleSongSelection,
    required this.onOpenSongContextMenu,
  });

  final String artistName;
  final AlbumGroup album;
  final bool responsive;
  final bool multiSelect;
  final Set<int> selectedSongIds;
  final SmPlayerI18n i18n;
  final List<int> queueSongIds;
  final int? selectedTrackId;
  final bool isPlaying;
  final VoidCallback onPlaySongs;
  final ValueChanged<Offset> onOpenAlbumMenu;
  final void Function(int songId, List<int> queueSongIds) onPlayTrack;
  final ValueChanged<int> onPlaySong;
  final VoidCallback onTogglePlayPause;
  final ValueChanged<int> onPlayNext;
  final void Function(int songId, bool favorite) onToggleFavorite;
  final FutureOr<void> Function(BuildContext context, LibrarySong song)
  onOpenSongAddToMenu;
  final ValueChanged<int> onToggleSongSelection;
  final FutureOr<void> Function(Offset position, LibrarySong song)
  onOpenSongContextMenu;

  @override
  ConsumerState<_ArtistAlbumSliverSection> createState() =>
      _ArtistAlbumSliverState();
}

class _ArtistAlbumSliverState extends ConsumerState<_ArtistAlbumSliverSection> {
  final _attempted = <int>{};
  LibraryDataQuery get _query => LibraryDataQuery(
    LibraryQueryKind.album,
    album: widget.album.sourceName ?? widget.album.name,
    artists: [widget.artistName],
    unknownAlbumArtistGroups: [
      if (widget.album.unknownArtistGroup case final group?) group,
    ],
    limit: 200,
  );
  get album => widget.album;
  get responsive => widget.responsive;
  get multiSelect => widget.multiSelect;
  get selectedSongIds => widget.selectedSongIds;
  get i18n => widget.i18n;
  get queueSongIds => widget.queueSongIds;
  get selectedTrackId => widget.selectedTrackId;
  get isPlaying => widget.isPlaying;
  get onPlaySongs => widget.onPlaySongs;
  get onOpenAlbumMenu => widget.onOpenAlbumMenu;
  get onPlayTrack => widget.onPlayTrack;
  get onPlaySong => widget.onPlaySong;
  get onTogglePlayPause => widget.onTogglePlayPause;
  get onPlayNext => widget.onPlayNext;
  get onToggleFavorite => widget.onToggleFavorite;
  get onOpenSongAddToMenu => widget.onOpenSongAddToMenu;
  get onToggleSongSelection => widget.onToggleSongSelection;
  get onOpenSongContextMenu => widget.onOpenSongContextMenu;
  @override
  Widget build(BuildContext context) {
    final pageQuery = _query;
    final value = ref.watch(browsingLibraryPageProvider(pageQuery));
    listenLibraryPageFailure(ref, pageQuery);
    final page = value.valueOrNull;
    final songs = page?.songs ?? const <LibrarySong>[];
    final headerAlbum = AlbumGroup(
      name: album.name,
      sourceName: album.sourceName,
      unknownArtistGroup: album.unknownArtistGroup,
      artistLabel: album.artistLabel,
      songs: songs,
      duration: album.duration,
      summarySongCount: album.songCount,
      artworkPath: album.artworkPath,
    );
    final brightness = Theme.of(context).brightness;
    final compact = MediaQuery.sizeOf(context).width <= 720;
    final songRowColors = _ArtistsColors.artistSongRowColors(brightness);
    final sectionRadius = compact ? 8.0 : 10.0;
    const horizontalPadding = _artistDetailAlbumInset;
    final bottomPadding = compact ? 12.0 : 22.0;
    final songRowTrailingPadding = compact ? 22.0 : 28.0;
    final sectionColor = _ArtistsColors.albumSection(brightness);
    final sectionBorder = _ArtistsColors.panelBorder(brightness);
    final songListBorder = _ArtistsColors.artistSongListBorder(brightness);
    final sectionShadow = BoxShadow(
      color: _ArtistsColors.albumShadow(brightness),
      offset: Offset(0, 16),
      blurRadius: 38,
    );

    return SliverPadding(
      key: ValueKey('Artists.AlbumSection.Padding.${album.name}'),
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        0,
        horizontalPadding,
        bottomPadding,
      ),
      sliver: DecoratedSliver(
        key: ValueKey('Artists.AlbumSection.Shadow.${album.name}'),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(sectionRadius),
          boxShadow: [sectionShadow],
        ),
        sliver: SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: DecoratedBox(
                key: ValueKey('Artists.AlbumSection.${album.name}'),
                decoration: BoxDecoration(
                  color: sectionColor,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(sectionRadius),
                  ),
                  border: Border(
                    top: BorderSide(color: sectionBorder),
                    left: BorderSide(color: sectionBorder),
                    right: BorderSide(color: sectionBorder),
                  ),
                ),
                child: ClipRRect(
                  key: ValueKey('Artists.AlbumSection.Clip.${album.name}'),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(sectionRadius),
                  ),
                  clipBehavior: Clip.hardEdge,
                  child: _ArtistAlbumHeader(
                    album: headerAlbum,
                    responsive: responsive,
                    i18n: i18n,
                    onPlaySongs: onPlaySongs,
                    onOpenAlbumMenu: onOpenAlbumMenu,
                  ),
                ),
              ),
            ),
            PlaylistControlSliver(
              entries: const [],
              totalCount: album.songCount,
              entryBuilder: (index) {
                final song = page?.songRows[index];
                if (page != null &&
                    (song == null ||
                        shouldPrefetchLibraryWindow(
                          index,
                          pageQuery.limit!,
                          page.totalSongCount,
                          page.songRows.containsKey,
                        ))) {
                  final offset =
                      (index + libraryWindowPrefetchRows) ~/ pageQuery.limit!;
                  if (_attempted.add(offset)) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (!mounted || pageQuery != _query) return;
                      unawaited(
                        runMusicShareAction(context, () async {
                          final query = pageQuery.withPage(
                            source:
                                ref
                                    .read(selectedLibraryDataSourceProvider)
                                    .source
                                    .deviceId,
                          );
                          await ref
                              .read(libraryPagedQueryProvider(query).notifier)
                              .loadWindow(index);
                          _attempted.remove(offset);
                        }),
                      );
                    });
                  }
                }
                if (song == null) return null;
                return _albumSongEntry(
                  context: context,
                  song: song,
                  queueSongIds: queueSongIds,
                  songRowTrailingPadding: songRowTrailingPadding,
                  songRowColors: songRowColors,
                );
              },
              itemShellBuilder: (context, index, child) {
                final first = index == 0;
                final last = index == album.songCount - 1;
                return _ArtistAlbumSongRowShell(
                  key:
                      first
                          ? ValueKey('Artists.SongList.${album.name}')
                          : last
                          ? ValueKey('Artists.SongList.Last.${album.name}')
                          : null,
                  sectionColor: sectionColor,
                  sectionBorder: sectionBorder,
                  songListBorder: songListBorder,
                  first: first,
                  last: last,
                  radius: sectionRadius,
                  child: child,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  PlaylistControlEntry _albumSongEntry({
    required BuildContext context,
    required LibrarySong song,
    required List<int> queueSongIds,
    required double songRowTrailingPadding,
    required PlaylistControlItemColors? songRowColors,
  }) {
    return PlaylistControlEntry(
      key: ValueKey('artist-song-${song.id}'),
      song: song,
      current: song.id == selectedTrackId,
      playing: song.id == selectedTrackId && isPlaying,
      selected: selectedSongIds.contains(song.id),
      selectionMode: multiSelect,
      showAlbum: false,
      variant: PlaylistControlItemVariant.compact,
      colors: songRowColors,
      showCompactPrimaryActions: true,
      compactTrailingPadding: songRowTrailingPadding,
      keepFavoriteActionInCompact: true,
      keepAddToActionInCompact: true,
      playNextLabel: i18n.t('context.playNext'),
      addToPlaylistLabel: i18n.t('context.addToPlaylist'),
      favoriteLabel: i18n.t('common.favorite'),
      moreLabel: i18n.t('player.more'),
      onActivateRow: () {
        onPlayTrack(song.id, queueSongIds);
      },
      onPlayTrack: () {
        onPlaySong(song.id);
      },
      onTogglePlayPause: onTogglePlayPause,
      onToggleSelection: () {
        onToggleSongSelection(song.id);
      },
      onToggleFavoriteClick: () {
        onToggleFavorite(song.id, !song.favorite);
      },
      onAddToPlaylistClick: (buttonContext) {
        return onOpenSongAddToMenu(buttonContext, song);
      },
      onPlayNextClick: () {
        onPlayNext(song.id);
      },
      onOpenContextMenu: (position) {
        return onOpenSongContextMenu(position, song);
      },
      onSeeArtist: (artistName) {
        context.go('/artists?artist=${Uri.encodeQueryComponent(artistName)}');
      },
      onSeeAlbum: () {
        context.go(
          albumDetailLocation(
            displayAlbum(song, i18n),
            unknownArtistGroup: album.unknownArtistGroup,
          ),
        );
      },
    );
  }
}
