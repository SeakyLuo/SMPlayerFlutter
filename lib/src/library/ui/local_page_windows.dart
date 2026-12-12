part of 'local_page.dart';

extension _LocalPageWindows on _LocalPageState {
  MusicLibrarySortCriterion get _directoryOrder => switch (_sortMode) {
    LocalSortMode.artist => MusicLibrarySortCriterion.artist,
    LocalSortMode.album => MusicLibrarySortCriterion.album,
    _ => MusicLibrarySortCriterion.title,
  };

  void _accessFolderSong(String path, int index) {
    final query = _windowQuery!;
    final offset =
        index ~/ libraryDirectoryWindowSize * libraryDirectoryWindowSize;
    _pendingWindow = (query, path, offset);
    if (_windowsScheduled) return;
    _windowsScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPendingWindow());
  }

  Future<void> _loadPendingWindow() async {
    while (_pendingWindow != null) {
      final (query, path, offset) = _pendingWindow!;
      _pendingWindow = null;
      if (!mounted || query != _windowQuery) break;
      await ref
          .read(libraryDirectoryWindowsProvider(query).notifier)
          .loadWindow(path, offset);
    }
    _windowsScheduled = false;
  }

  Future<void> _selectDirectoryScope(
    FolderNode current,
    List<String> folders,
    Map<String, FolderNode> nodes, {
    required bool reverse,
  }) => runMusicShareAction(context, showLoading: _remote, () async {
    final source = ref.read(selectedLibraryDataSourceProvider);
    final search = widget.searchQuery;
    final direct = [
      current.path,
      for (final relative in _treeExpandedFolderPaths) nodes[relative]!.path,
    ];
    final ids = await source.resolveSongIds(
      LibraryDataQuery(
        LibraryQueryKind.songs,
        directFolders: direct,
        text: widget.searchQuery,
      ),
    );
    if (!mounted ||
        !_multiSelect ||
        source.source.deviceId != _source ||
        current.relativePath != widget.currentRelativePath ||
        search != widget.searchQuery)
      return;
    _updateLocalPageState(() {
      final selectedFolders =
          reverse
              ? folders
                  .where((path) => !_selectedFolderPaths.contains(path))
                  .toList()
              : folders;
      final selectedSongs =
          reverse
              ? ids.where((id) => !_selectedSongIds.contains(id)).toList()
              : ids;
      _selectedFolderPaths
        ..clear()
        ..addAll(selectedFolders);
      _selectedSongIds
        ..clear()
        ..addAll(selectedSongs);
    });
  });

  Future<void> _playDirectorySong(
    LibrarySong song,
    LibraryContentData snapshot,
  ) {
    final revision = ++_directoryPlayRevision;
    final query = _windowQuery!;
    final source = ref.read(selectedLibraryDataSourceProvider);
    final remote = _remote;
    return runMusicShareAction(context, showLoading: remote, () async {
      final folder =
          remote ? snapshot.songFolderPaths[song.id]! : p.dirname(song.path);
      final ids = await source.resolveSongIds(
        LibraryDataQuery(
          LibraryQueryKind.songs,
          directFolders: [folder],
          text: widget.searchQuery,
          substringSearch: true,
          order: _directoryOrder,
          libraryIndex: query.libraryIndex,
          descending: _sortMode == LocalSortMode.reverse,
        ),
      );
      if (!mounted ||
          revision != _directoryPlayRevision ||
          query != _windowQuery) {
        return;
      }
      final index = ids.indexOf(song.id);
      if (index == -1) {
        _showMessage(context.smPlayerI18n.t('local.cannotLocateSong'));
        return;
      }
      _playTrack(song.id, ids, queueIndex: index);
    });
  }

  Future<List<int>> _folderScopeIds(FolderNode node, {bool recursive = true}) =>
      ref
          .read(selectedLibraryDataSourceProvider)
          .resolveSongIds(
            LibraryDataQuery(
              LibraryQueryKind.songs,
              folder: recursive ? node.path : null,
              directFolders: recursive ? const [] : [node.path],
              text: widget.searchQuery,
              substringSearch: true,
              order: _directoryOrder,
              libraryIndex: _windowQuery!.libraryIndex,
              descending: _sortMode == LocalSortMode.reverse,
            ),
          );
}
