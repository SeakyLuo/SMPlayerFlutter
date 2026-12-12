part of 'local_page.dart';

extension _LocalPagePlaybackActions on _LocalPageState {
  Future<void> _playShuffled(FolderNode folder, {bool recursive = true}) async {
    if (_shuffleRunning) return;
    final revision = ++_directoryPlayRevision;
    _updateLocalPageState(() => _shuffleRunning = true);
    try {
      await runMusicShareAction(context, () async {
        final ids = await _folderScopeIds(folder, recursive: recursive);
        if (mounted && revision == _directoryPlayRevision) {
          _playShuffledSongIds(ids);
        }
      });
    } finally {
      if (mounted) _updateLocalPageState(() => _shuffleRunning = false);
    }
  }

  void _playShuffledFromToolbar(
    BuildContext buttonContext,
    FolderNode currentNode,
    List<int> queueSongIds,
    bool hasSubfolderSongs,
    SmPlayerI18n i18n,
  ) {
    if (currentNode.directCount > 0 && hasSubfolderSongs) {
      showMenuFlyout(
        buttonContext,
        items: _localShuffleMenuItems(currentNode, queueSongIds, i18n),
      );
      return;
    }

    unawaited(_playShuffled(currentNode));
  }

  List<MenuFlyoutItem> _localShuffleMenuItems(
    FolderNode currentNode,
    List<int> queueSongIds,
    SmPlayerI18n i18n,
  ) {
    return [
      MenuFlyoutItem(
        key: 'toolbar-shuffle-current',
        text: i18n.t('local.scopeCurrent'),
        useShuffleIcon: true,
        onPressed: () => _playShuffled(currentNode, recursive: false),
      ),
      MenuFlyoutItem(
        key: 'toolbar-shuffle-subtree',
        text: i18n.t('local.scopeSubtree'),
        icon: FluentIcons.folder_20_regular,
        onPressed: () => _playShuffled(currentNode),
      ),
    ];
  }

  void _playShuffledSongIds(List<int> sourceSongIds) {
    final songIds = shuffleSongIds(sourceSongIds);
    if (songIds.isEmpty) {
      final i18n = ref.read(smPlayerI18nProvider).valueOrNull!;
      _showMessage(i18n.t('local.noMusicUnderCurrentFolder'));
      return;
    }

    _playTrack(songIds.first, songIds, queueIndex: 0);
  }

  void _playTrack(int trackId, List<int> queueSongIds, {int? queueIndex}) {
    final snapshot = ref.read(libraryContentDataProvider).value!;
    replaceNowPlayingQueueAndPlayIndex(
      ref: ref,
      snapshot: snapshot,
      i18n: context.smPlayerI18n,
      songIds: queueSongIds,
      queueIndex: queueIndex ?? queueSongIds.indexOf(trackId),
    );
    _updateLocalPageState(() {
      _selectedSongIds
        ..clear()
        ..add(trackId);
      if (!_multiSelect) {
        _selectedFolderPaths.clear();
      }
    });
  }

  void _playSongImmediately(int songId) {
    _directoryPlayRevision += 1;
    insertOrPlayNowPlayingSong(
      ref: ref,
      snapshot: ref.read(libraryContentDataProvider).value!,
      i18n: context.smPlayerI18n,
      songId: songId,
    );
  }

  void _playNext(int songId) {
    final snapshot = ref.read(libraryContentDataProvider).value!;
    playSongNextWithUndo(
      context: context,
      ref: ref,
      i18n: context.smPlayerI18n,
      persistedSongIds: snapshot.nowPlaying.songIds,
      songId: songId,
      songTitle: snapshot.songs.firstWhere((song) => song.id == songId).title,
    );
  }

  void _showMessage(String message, {bool autoDismiss = true}) {
    showAppNotification(
      context: context,
      message: message,
      autoDismiss: autoDismiss,
    );
  }
}
