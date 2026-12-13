part of 'shell_page.dart';

extension _SmPlayerShellMiniModeActions on _SmPlayerShellPageState {
  Future<void> _toggleMiniModePanel(
    MiniModePanel panel,
    WidgetRef ref,
    SmPlayerI18n i18n,
  ) async {
    if (_resizingMiniModePanel) return;
    var nextPanel = _miniModePanel == panel ? null : panel;
    do {
      _resizingMiniModePanel = true;
      final playerSize =
          _miniModePanelLayout?.playerSize ?? _miniModeCompactSize;
      setState(() {
        _miniModeSizeDuringResize = playerSize;
        _miniModePanel = null;
      });
      await WidgetsBinding.instance.endOfFrame;
      final layout = await _desktopFeatureService.setMiniModePanel(nextPanel);
      await WidgetsBinding.instance.endOfFrame;
      _resizingMiniModePanel = false;
      if (!mounted || !_isMiniMode) {
        await _desktopFeatureService.exitMiniMode();
        return;
      }
      setState(() {
        _miniModePanel = layout == null ? null : nextPanel;
        _miniModePanelLayout = layout;
        _miniModeSizeDuringResize = null;
      });
      if (_miniModePanel != MiniModePanel.more) return;

      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _miniModePanel != MiniModePanel.more) return;
      final anchor = _miniModeMenuAnchor.currentContext!;
      final box = anchor.findRenderObject() as RenderBox;
      await _showMiniModeMoreMenu(
        anchor,
        ref,
        i18n,
        box.localToGlobal(const Offset(8, 8)),
      );
      nextPanel = null;
    } while (mounted && _miniModePanel == MiniModePanel.more);
  }

  Widget _layoutMiniMode(Widget player, WidgetRef ref, SmPlayerI18n i18n) {
    final layout = _miniModePanelLayout;
    final panel = _miniModePanel;
    final sizeDuringResize = _miniModeSizeDuringResize;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (layout == null && sizeDuringResize == null) {
          _miniModeCompactSize = constraints.biggest;
        }
        final horizontal = layout?.axis == Axis.horizontal;
        final playerWidth =
            sizeDuringResize?.width ??
            (horizontal ? layout!.playerSize.width : constraints.maxWidth);
        final playerHeight =
            sizeDuringResize == null
                ? layout == null || horizontal
                    ? constraints.maxHeight
                    : min(layout.playerSize.height, constraints.maxHeight * 0.8)
                : min(sizeDuringResize.height, constraints.maxHeight);
        void closePanel() => _toggleMiniModePanel(_miniModePanel!, ref, i18n);
        return Stack(
          children: [
            Positioned(
              left: layout?.panelLeft == true ? null : 0,
              right: layout?.panelLeft == true ? 0 : null,
              top: 0,
              width: playerWidth,
              height: playerHeight,
              child: player,
            ),
            if (layout != null && panel != null)
              Positioned(
                left: horizontal && !layout.panelLeft ? playerWidth : 0,
                right: horizontal && layout.panelLeft ? playerWidth : 0,
                top: horizontal ? 0 : playerHeight,
                bottom: 0,
                child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  child: switch (panel) {
                    MiniModePanel.lyrics => _buildMiniModeLyrics(
                      i18n,
                      closePanel,
                    ),
                    MiniModePanel.queue => ImmersiveModePage.queueSheet(
                      onClose: closePanel,
                      onLeaveImmersiveMode: _exitMiniMode,
                      onOpenQueueDetails: _openMacMenuLocation,
                    ),
                    MiniModePanel.more => SizedBox.expand(
                      key: _miniModeMenuAnchor,
                    ),
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildMiniModeLyrics(SmPlayerI18n i18n, VoidCallback onClose) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  i18n.t('context.seeLyrics'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: i18n.t('common.close'),
                onPressed: onClose,
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
        ),
        Expanded(
          child: Consumer(
            builder: (context, ref, _) {
              final state = ref.watch(
                mediaControlControllerProvider.select(
                  (controller) => controller.state,
                ),
              );
              final snapshot =
                  ref.watch(libraryContentDataProvider).valueOrNull;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ImmersiveModeLyrics(
                  song: _resolvePlayerSong(state, snapshot),
                  progressSeconds: state.progressSeconds,
                  durationSeconds: state.durationSeconds,
                  isPlaying: state.isPlaying,
                  i18n: i18n,
                  onSeekAndPlay: _mediaControlController.onSeekAndPlay,
                  refreshRevision: _playerLyricsRefreshRevision,
                  lyricsRequestMode:
                      _settingsController.snapshot.playerLyricsSource,
                  compact: false,
                  midCompact: true,
                  anchorOffset: null,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _showMiniModeMoreMenu(
    BuildContext anchor,
    WidgetRef ref,
    SmPlayerI18n i18n,
    Offset position, {
    bool useNativeMenu = false,
  }) async {
    final items = _shellPlayerMenuItems(
      anchor,
      ref,
      i18n,
      includeFavorites: useNativeMenu,
    );
    await presentPlayerMoreMenu(
      anchor,
      items,
      position: position,
      useNativeMiniModeMenu: useNativeMenu,
      showDesktopLyrics: items.any((item) => item.key == 'view'),
    );
  }

  List<MenuFlyoutItem> _shellPlayerMenuItems(
    BuildContext anchor,
    WidgetRef ref,
    SmPlayerI18n i18n, {
    required bool includeFavorites,
  }) {
    final controller = _mediaControlController;
    final state = controller.state;
    final snapshot = ref.read(libraryContentDataProvider).valueOrNull;
    final song = _resolvePlayerSong(state, snapshot);
    final queueIds =
        snapshot == null ? const <int>[] : _playbackSongIds(snapshot);
    final songsById = {
      for (final song in snapshot?.songs ?? const <LibrarySong>[])
        song.id: song,
    };
    final queueSongs = [
      for (final id in queueIds)
        if (songsById[id] case final queuedSong?) queuedSong,
    ];
    final playlists = ref.read(currentLibraryPlaylistsProvider);
    final repository = ref.read(libraryRepositoryProvider);
    final modeItems = buildPlaybackModeMenuFlyoutItems(
      i18n: i18n,
      mode: state.mode,
      onToggleShuffle: _toggleShufflePlayback,
      onToggleRepeat: controller.onToggleRepeat,
      onToggleRepeatOne: controller.onToggleRepeatOne,
    );
    final modeItem = modeItems.firstWhere((item) => item.checked);

    void playSongs(List<int> ids) {
      if (ids.isEmpty) return;
      replaceNowPlayingQueueAndPlayIndex(
        ref: ref,
        snapshot: snapshot!,
        i18n: i18n,
        songIds: ids,
        queueIndex: 0,
        mediaController: controller,
      );
    }

    void navigate(String location) {
      _openMacMenuLocation(location);
    }

    void showSongDialog(LibrarySong song, SongDialogMode mode) {
      _showMenuWorkspace();
      _playerDialogNotifier.value = (song: song, mode: mode);
    }

    return buildPlayerMoreMenuItems(
      musicSourceItem: buildMusicSourceMenuItem(anchor),
      i18n: i18n,
      isMuted: state.isMuted,
      volumeValue: state.volume,
      playbackModeItem: MenuFlyoutItem(
        key: 'player-playback-mode',
        text: '${i18n.t('player.playbackMode')}: ${modeItem.text}',
        icon: modeItem.icon,
        usePlaylistIcon: modeItem.usePlaylistIcon,
        submenu: modeItems,
      ),
      desktopLyricsEnabled: _settingsController.snapshot.desktopLyricsEnabled,
      onToggleDesktopLyrics: _toggleDesktopLyricsFromPlatform,
      onQuickPlay: () => _quickPlayLibrary(ref),
      alwaysShowQuickPlay: true,
      randomPlayDisabled:
          queueIds.isEmpty &&
          (ref.read(librarySongCountProvider).valueOrNull ?? 0) == 0,
      loadRandomPlaySubmenu:
          snapshot == null
              ? null
              : (context) => loadSourceShuffleMenu(
                context,
                i18n,
                playSongs,
                quickPlayDefaultLimit,
              ),
      randomPlaySubmenu:
          snapshot == null
              ? null
              : buildQueueShuffleMenuFlyoutItems(
                i18n: i18n,
                songs: queueSongs,
                onPlaySongs: playSongs,
              ),
      onVolumeChange: controller.onVolumeChange,
      onToggleMute: controller.onToggleMute,
      onToggleFavorite:
          song == null
              ? controller.onToggleFavorite
              : () => _togglePlayerFavorite(ref, song),
      isWindowFullScreen: false,
      isCompact: true,
      includeFavoritesInAddTo: includeFavorites,
      showFavoriteWhenUnavailable: true,
      currentSong: song,
      nowPlayingSongIds: queueIds,
      playlists: playlists,
      loadPreferenceLevel:
          song == null
              ? null
              : () => repository.getPreferenceLevel('song', '${song.id}'),
      onUndoPreference:
          song == null
              ? null
              : () => repository.removePreferenceItem('song', '${song.id}'),
      onSetPreference:
          song == null
              ? null
              : (level) => repository.addPreferenceItem(
                'song',
                '${song.id}',
                song.title,
                level,
              ),
      onAddToNowPlaying:
          song == null ? null : () => _addPlayerSongToNowPlaying(ref, song),
      onCreatePlaylist:
          song == null
              ? null
              : (name) {
                createPlaylistWithSongs(
                  context: context,
                  ref: ref,
                  i18n: i18n,
                  playlists: playlists,
                  defaultName: name,
                  songIds: [song.id],
                );
              },
      onAddToPlaylist:
          song == null ? null : (id) => _addPlayerSongToPlaylist(ref, song, id),
      onPlayArtist:
          song == null || snapshot == null
              ? null
              : () {
                unawaited(
                  playSourceGroup(
                    context: context,
                    ref: ref,
                    song: song,
                    artist: true,
                    onPlaySongs: playSongs,
                  ),
                );
              },
      onPlayAlbum:
          song == null || snapshot == null
              ? null
              : () {
                unawaited(
                  playSourceGroup(
                    context: context,
                    ref: ref,
                    song: song,
                    artist: false,
                    onPlaySongs: playSongs,
                  ),
                );
              },
      onSeeArtist:
          song == null
              ? null
              : () {
                final artist = resolvePlayerArtistRouteName(song, i18n);
                navigate('/artists?artist=${Uri.encodeQueryComponent(artist)}');
              },
      onSeeAlbum:
          song == null
              ? null
              : () {
                final album =
                    song.album.isEmpty
                        ? i18n.t('common.albumUnknown')
                        : song.album;
                navigate('/albums?album=${Uri.encodeQueryComponent(album)}');
              },
      onSeeMusicInfo:
          song == null
              ? null
              : () => showSongDialog(song, SongDialogMode.properties),
      onSeeLyrics:
          song == null
              ? null
              : () => showSongDialog(song, SongDialogMode.lyrics),
      onSeeAlbumArt:
          song == null
              ? null
              : () => showSongDialog(song, SongDialogMode.albumArt),
      onLocateLocal:
          song == null
              ? null
              : () => locateSongInLocal(context, song.id, onNavigate: navigate),
      onSeeLocal: song == null ? null : () => _revealPath(song.path),
    );
  }
}
