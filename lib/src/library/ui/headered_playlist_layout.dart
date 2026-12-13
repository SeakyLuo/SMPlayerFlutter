part of 'headered_playlist_control.dart';

extension _HeaderedPlaylistControlLayout on _HeaderedPlaylistControlState {
  Widget _buildBody(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final trailingInset = DuoWorkspaceInset.of(context);
    final compact = MediaQuery.sizeOf(context).width <= 720;
    final collapseDistance = compact ? 136.0 : 210.0;
    final collapseProgress = (_scrollTop / collapseDistance).clamp(0.0, 1.0);
    final page = _page;
    final anchor = (_effectiveQuery, page?.anchorRevision ?? 0);
    if (_lastAnchor != anchor && page != null) {
      _lastAnchor = anchor;
      if (page.anchorShift != 0)
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scrollController.hasClients) {
            final rowHeight = PlaylistControlItemMetrics.rowHeight(
              MediaQuery.sizeOf(context).width,
            );
            _scrollController.jumpTo(
              (_scrollController.offset + page.anchorShift * rowHeight).clamp(
                0,
                _scrollController.position.maxScrollExtent,
              ),
            );
          }
        });
    }
    final songs = page?.songs ?? widget.songs;
    final songsById = {for (final song in songs) song.id: song};
    final visibleSongs = _visibleSongs(songsById);
    final queueSongIds = visibleSongs.map((song) => song.id).toList();
    final activeSortCriterion =
        _selectedSortCriterion ??
        widget.sortCriterion ??
        inferSortCriterion(widget.songs);
    final headerSongs = widget.headerSongs ?? widget.songs;
    final headerArtworkUrls = _currentHeaderArtworkUrls();
    final windowDragCallbacks = ref.watch(smPlayerWindowDragProvider);
    final hideMultiSelectCommandBarAfterOperation =
        ref.watch(
          libraryContentDataProvider.select(
            (value) =>
                value.valueOrNull?.hideMultiSelectCommandBarAfterOperation,
          ),
        ) ??
        true;
    final playlists = _effectivePlaylists(
      ref.watch(currentLibraryPlaylistsProvider),
    );
    final customPlaylists =
        playlists
            .where(
              (playlist) =>
                  !playlist.isBuiltIn &&
                  canEditPlaylist(playlist) &&
                  playlistBelongsToSource(
                    playlist,
                    activeMusicShareAccess!.selectedSource,
                  ),
            )
            .map(
              (playlist) => MultiSelectCommandBarPlaylist(
                id: playlist.id,
                name: playlist.name,
                songIds: playlist.songIds,
              ),
            )
            .toList();
    final nowPlayingSongIds =
        ref.read(nowPlayingQueueOverrideProvider) ??
        ref.read(libraryContentDataProvider).valueOrNull!.nowPlaying.songIds;
    final currentSavedPlaylist =
        widget.type == HeaderedPlaylistType.playlist
            ? playlists.firstWhere(
              (playlist) => playlist.id == widget.playlistId,
            )
            : null;
    final currentPlaylistName =
        widget.type == HeaderedPlaylistType.favorites
            ? i18n.t('common.myFavorites')
            : widget.type == HeaderedPlaylistType.playlist
            ? currentSavedPlaylist!.name
            : widget.title;

    final colors = HeaderedPlaylistThemeColors.of(context);
    _syncAppBarPortal(
      compact: compact,
      visibleSongs: visibleSongs,
      queueSongIds: queueSongIds,
      activeSortCriterion: activeSortCriterion,
      i18n: i18n,
      coverColor: _headerCoverColor,
      collapseProgress: collapseProgress,
    );

    return DecoratedBox(
      decoration: BoxDecoration(color: colors.pageSurface),
      child: Stack(
        children: [
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(scrollbars: false),
            child: CustomScrollView(
              key: const ValueKey('HeaderedPlaylist.ScrollView'),
              physics:
                  widget.allowPullToRefresh
                      ? const AlwaysScrollableScrollPhysics()
                      : null,
              controller: _scrollController,
              slivers: [
                if (compact)
                  SliverToBoxAdapter(
                    child: _HeaderHero(
                      type: widget.type,
                      title: widget.title,
                      info: _headerInfo(i18n, headerSongs),
                      artworkUrls: headerArtworkUrls,
                      coverTransition: widget.coverTransition,
                      coverColor: _headerCoverColor,
                      collapseProgress: 0,
                      windowDragCallbacks: windowDragCallbacks,
                      commandBar: _buildCommandBar(
                        context,
                        i18n,
                        visibleSongs,
                        queueSongIds,
                        activeSortCriterion,
                        customPlaylists,
                      ),
                    ),
                  )
                else
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _HeaderHeroSliverDelegate(
                      topInset: MediaQuery.paddingOf(context).top,
                      type: widget.type,
                      title: widget.title,
                      info: _headerInfo(i18n, headerSongs),
                      artworkUrls: headerArtworkUrls,
                      coverTransition: widget.coverTransition,
                      coverColor: _headerCoverColor,
                      windowDragCallbacks: windowDragCallbacks,
                      commandBar: _buildCommandBar(
                        context,
                        i18n,
                        visibleSongs,
                        queueSongIds,
                        activeSortCriterion,
                        customPlaylists,
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: EdgeInsets.only(right: trailingInset),
                  sliver: _HeaderedPlaylistListSliver(
                    showAlbum: widget.showAlbum,
                    totalCount: page?.totalSongCount,
                    entryBuilder:
                        page == null
                            ? null
                            : (index) {
                              final song = page.songRows[index];
                              if (song == null ||
                                  shouldPrefetchLibraryWindow(
                                    index,
                                    _effectiveQuery!.limit!,
                                    page.totalSongCount,
                                    page.songRows.containsKey,
                                  )) {
                                _requestWindow(index);
                              }
                              if (song == null) {
                                return null;
                              }
                              return _playlistControlEntryFor(
                                context: context,
                                i18n: i18n,
                                song: song,
                                queueSongIds: queueSongIds,
                                nowPlayingSongIds: nowPlayingSongIds,
                                index: index,
                                customPlaylists: customPlaylists,
                                currentPlaylistName: currentPlaylistName,
                                currentSavedPlaylist: currentSavedPlaylist,
                              );
                            },
                    bottomPadding:
                        _selection.multiSelect
                            ? multiSelectCommandBarScrollSpacer
                            : 56,
                    entries: [
                      for (
                        var index = 0;
                        index < visibleSongs.length;
                        index += 1
                      )
                        _playlistControlEntryFor(
                          context: context,
                          i18n: i18n,
                          song: visibleSongs[index],
                          queueSongIds: queueSongIds,
                          nowPlayingSongIds: nowPlayingSongIds,
                          index: index,
                          customPlaylists: customPlaylists,
                          currentPlaylistName: currentPlaylistName,
                          currentSavedPlaylist: currentSavedPlaylist,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _HeaderedPlaylistScrollbar(
            controller: _scrollController,
            collapseProgress: collapseProgress,
            bottomOffset: ref.watch(headeredPlaylistScrollbarBottomProvider),
          ),
          Padding(
            padding: EdgeInsets.only(right: trailingInset),
            child: MultiSelectCommandBar(
              visible: _selection.multiSelect,
              bottomInset: multiSelectCommandBarShellBottomInset,
              selectedCount: _effectiveSelectedSongIds(queueSongIds).length,
              playlists: customPlaylists,
              addToSongIds: _effectiveSelectedSongIds(queueSongIds),
              nowPlayingSongIds: nowPlayingSongIds,
              includeNowPlayingInAddTo: true,
              includeFavoritesInAddTo:
                  widget.type != HeaderedPlaylistType.favorites,
              currentPlaylistName: currentPlaylistName,
              excludePlaylistName: currentSavedPlaylist?.name,
              onAddToNowPlaying: () async {
                await _addSongsToNowPlaying(
                  _effectiveSelectedSongIds(queueSongIds),
                );
                _hideSelectionAfterOperation(
                  hideMultiSelectCommandBarAfterOperation,
                );
              },
              onToggleFavorite:
                  widget.type == HeaderedPlaylistType.favorites
                      ? null
                      : () {
                        final songIds = _effectiveSelectedSongIds(queueSongIds);
                        unawaited(
                          setSongsFavoriteWithUndo(
                            context: context,
                            ref: ref,
                            i18n: i18n,
                            songIds: songIds,
                            favorite: true,
                          ),
                        );
                        _hideSelectionAfterOperation(
                          hideMultiSelectCommandBarAfterOperation,
                        );
                      },
              onCreatePlaylist: () {
                unawaited(
                  _createPlaylistFromSongs(
                    i18n,
                    _effectiveSelectedSongIds(queueSongIds),
                  ),
                );
                _hideSelectionAfterOperation(
                  hideMultiSelectCommandBarAfterOperation,
                );
              },
              removeLabel:
                  widget.type == HeaderedPlaylistType.favorites
                      ? i18n.t('context.removeFavorite')
                      : i18n.t('playlists.removeSelected'),
              onPlay: () {
                final selectedSongIds = _effectiveSelectedSongIds(queueSongIds);
                widget.onPlayTrack(selectedSongIds.first, selectedSongIds);
                _hideSelectionAfterOperation(
                  hideMultiSelectCommandBarAfterOperation,
                );
              },
              onAddToPlaylist: (playlistId) async {
                final selectedSongIds = _effectiveSelectedSongIds(queueSongIds);
                await addSongsToPlaylistWithUndo(
                  context: context,
                  ref: ref,
                  i18n: i18n,
                  playlistId: playlistId,
                  songIds: selectedSongIds,
                );
                _hideSelectionAfterOperation(
                  hideMultiSelectCommandBarAfterOperation,
                );
              },
              onRemove:
                  widget.removable
                      ? () {
                        final selectedSongIds = _effectiveSelectedSongIds(
                          queueSongIds,
                        );
                        unawaited(
                          _removeSongsFromCurrentPlaylist(selectedSongIds),
                        );
                        _updateState(() {
                          _selection.clearSelection();
                        });
                      }
                      : null,
              onSelectAll: () => _selectScope(queueSongIds, reverse: false),
              onReverseSelection:
                  () => _selectScope(queueSongIds, reverse: true),
              onClearSelection: () {
                _updateState(() {
                  _selection.clearSelection();
                });
              },
              onCancel: () {
                _updateState(() {
                  _selection.cancel();
                });
              },
            ),
          ),
          if (_musicDialog case final dialog?)
            MusicDialog(
              onPlaySong: (songId) => playMusicDialogSong(ref, songId),
              song: dialog.song,
              initialMode: dialog.mode,
              currentTrackId: widget.selectedTrackId,
              isPlaying: widget.isPlaying,
              onPlay: widget.onTogglePlayPause,
              onReveal: _revealPath,
              onSaved: () {
                notifyLyricsSaved(ref, dialog.song.id);
              },
              onClose: () {
                _updateState(() {
                  _musicDialog = null;
                });
              },
            ),
        ],
      ),
    );
  }

  PlaylistControlEntry _playlistControlEntryFor({
    required BuildContext context,
    required SmPlayerI18n i18n,
    required LibrarySong song,
    required List<int> queueSongIds,
    required List<int> nowPlayingSongIds,
    required int index,
    required List<MultiSelectCommandBarPlaylist> customPlaylists,
    required String currentPlaylistName,
    required LibraryPlaylist? currentSavedPlaylist,
  }) {
    final current = song.id == widget.selectedTrackId;
    return PlaylistControlEntry(
      key:
          _effectiveQuery?.kind == LibraryQueryKind.queue
              ? ValueKey('HeaderedPlaylist.Row.${song.id}.$index')
              : ValueKey('HeaderedPlaylist.Row.${song.id}'),
      song: song,
      current: current,
      playing: current && widget.isPlaying,
      selected: _selection.isSelected(song.id),
      selectionMode: _selection.multiSelect,
      showAlbum: widget.showAlbum,
      variant: PlaylistControlItemVariant.headeredPlaylist,
      showCompactPrimaryActions: widget.type != HeaderedPlaylistType.favorites,
      playNextLabel: i18n.t('context.playNext'),
      removeLabel:
          widget.type == HeaderedPlaylistType.favorites
              ? i18n.t('context.removeFavorite')
              : i18n.t('context.removeFromList'),
      addToPlaylistLabel: i18n.t('context.addToPlaylist'),
      favoriteLabel: i18n.t('common.favorite'),
      moreLabel: i18n.t('player.more'),
      showFavoriteAction: widget.type != HeaderedPlaylistType.favorites,
      keepFavoriteActionInCompact: true,
      favoriteLoading:
          widget.type == HeaderedPlaylistType.favorites &&
          _pendingFavoriteSongIds.contains(song.id),
      favoriteSwipeEnabled: widget.type != HeaderedPlaylistType.favorites,
      onActivateRow: () {
        unawaited(_playFromList(song, queueSongIds));
      },
      onPlayTrack: () {
        _playSong(song, queueSongIds);
      },
      onTogglePlayPause:
          widget.onTogglePlayPause ??
          () {
            _playSong(song, queueSongIds);
          },
      onToggleSelection: () {
        _updateState(() {
          _selection.toggle(song.id);
        });
      },
      onToggleFavoriteClick:
          widget.onToggleFavorite == null
              ? null
              : () {
                _toggleSongFavoriteWithUndo(song);
              },
      onAddToPlaylistClick: (buttonContext) {
        final item = buildAddToPlaylistMenuFlyoutItem(
          i18n: i18n,
          songIds: [song.id],
          playlists: customPlaylists,
          currentPlaylistName: currentPlaylistName,
          excludePlaylistName: currentSavedPlaylist?.name,
          includeNowPlaying: shouldShowNowPlayingAddToTarget(
            songIds: [song.id],
            nowPlayingSongIds: nowPlayingSongIds,
            isNowPlayingContext:
                currentPlaylistName == i18n.t('common.nowPlaying'),
          ),
          includeFavorites: widget.type != HeaderedPlaylistType.favorites,
          favoritesDisabled: song.favorite,
          favoritesSelected: song.favorite,
          onAddToNowPlaying: () async {
            await _addSongsToNowPlaying([song.id]);
          },
          onToggleFavorite:
              widget.onToggleFavorite == null
                  ? null
                  : () {
                    unawaited(
                      setSongsFavoriteWithUndo(
                        context: context,
                        ref: ref,
                        i18n: i18n,
                        songIds: [song.id],
                        favorite: true,
                      ),
                    );
                  },
          onCreatePlaylist: () {
            unawaited(_createPlaylistFromSongs(i18n, [song.id]));
          },
          onAddToPlaylist: (playlistId) async {
            await addSongsToPlaylistWithUndo(
              context: context,
              ref: ref,
              i18n: i18n,
              playlistId: playlistId,
              songIds: [song.id],
            );
          },
        );
        if (item != null) {
          return showMenuFlyout(
            buttonContext,
            items: const [],
            loadItems: () => loadAddToMenuItems(buttonContext, item),
          );
        }
      },
      onRemoveFromListClick:
          widget.removable
              ? () {
                unawaited(_removeSongsFromCurrentPlaylist([song.id]));
              }
              : null,
      onPlayNextClick: () {
        _playNextSong(song);
      },
      onOpenContextMenu: (position) {
        return _showSongMenu(
          context,
          i18n,
          position,
          song,
          index,
          queueSongIds,
        );
      },
      onSeeArtist: widget.onArtistClick,
      onSeeAlbum:
          widget.onAlbumClick == null
              ? null
              : () {
                widget.onAlbumClick!(song_display.displayAlbum(song, i18n));
              },
    );
  }
}
