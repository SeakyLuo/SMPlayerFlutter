import 'local_demand_song.dart';
import '../../playback/playlist_control.dart';
import 'local_page_quick_jump.dart';
import 'dart:async';
import '../../app/shell_models.dart';
import '../../app/smplayer_auto_hide_scrollbar.dart';
import 'library_song_placeholder.dart';
import 'multi_select_command_bar.dart';

import 'package:flutter/material.dart';

import '../../i18n/app_i18n.dart';
import '../data/library_models.dart';
import '../data/library_queries.dart'
    show libraryDirectoryWindowSize, shouldPrefetchLibraryWindow;
import 'local_folder_model.dart';
import 'grid_view_folder.dart';
import 'local_page_model.dart';
import 'tree_view.dart';

class LocalContentView extends StatelessWidget {
  const LocalContentView({
    super.key,
    required this.childFolders,
    required this.songSliverKey,
    required this.currentSongs,
    required this.nodes,
    required this.songsById,
    required this.selectedFolderPaths,
    required this.selectedSongIds,
    required this.selectedTrackId,
    required this.isPlaying,
    required this.multiSelect,
    required this.isCompactLayout,
    required this.showLocalSectionHeaders,
    required this.foldersExpanded,
    required this.songsExpanded,
    required this.songQuickJumpBasisName,
    required this.songQuickJumpMap,
    required this.sortMode,
    required this.currentSortMode,
    required this.queueSongIds,
    required this.folderQueueSongIds,
    required this.compactTreeRows,
    required this.compactQueueSongIds,
    required this.i18n,
    required this.onToggleFoldersExpanded,
    required this.onToggleSongsExpanded,
    required this.onToggleTreeFolderExpanded,
    required this.onPlayFolder,
    required this.onAddFolder,
    required this.onRefreshFolder,
    required this.onSearchFolder,
    required this.onRevealFolder,
    required this.onOpenFolder,
    required this.onOpenFolderMenu,
    required this.onToggleFolderSelection,
    required this.onMoveLocalItemsToFolder,
    required this.onPlayTrack,
    required this.onPlaySong,
    required this.onTogglePlayPause,
    required this.onToggleSongSelection,
    required this.onPlayNext,
    required this.onToggleFavorite,
    required this.onAddSong,
    required this.onOpenSongMenu,
    required this.onJumpToSongKey,
    this.scrollController,
    this.locatedSongId,
    this.songRows = const {},
    this.totalSongs = 0,
    required this.onAccessSong,
    required this.onAccessFolderSong,
  });

  final GlobalKey songSliverKey;
  final List<FolderNode> childFolders;
  final Map<int, LibrarySong> songRows;
  final int totalSongs;
  final ValueChanged<int> onAccessSong;
  final void Function(String, int) onAccessFolderSong;

  void _requestSongWindow(int index, LibrarySong? song) {
    if (song == null) {
      onAccessSong(index);
      return;
    }
    if (shouldPrefetchLibraryWindow(
      index,
      libraryDirectoryWindowSize,
      totalSongs,
      songRows.containsKey,
    )) {
      onAccessSong(
        (index ~/ libraryDirectoryWindowSize + 1) * libraryDirectoryWindowSize,
      );
    }
  }

  final List<LibrarySong> currentSongs;
  final Map<String, FolderNode> nodes;
  final Map<int, LibrarySong> songsById;
  final Set<String> selectedFolderPaths;
  final Set<int> selectedSongIds;
  final int? selectedTrackId;
  final bool isPlaying;
  final bool multiSelect;
  final bool isCompactLayout;
  final bool showLocalSectionHeaders;
  final bool foldersExpanded;
  final bool songsExpanded;
  final String songQuickJumpBasisName;
  final Map<String, int> songQuickJumpMap;
  final LocalSortMode sortMode;
  final LocalSortMode currentSortMode;
  final List<int> queueSongIds;
  final List<int> folderQueueSongIds;
  final List<LocalCompactTreeRow> compactTreeRows;
  final List<int> compactQueueSongIds;
  final SmPlayerI18n i18n;
  final VoidCallback onToggleFoldersExpanded;
  final VoidCallback onToggleSongsExpanded;
  final ValueChanged<String> onToggleTreeFolderExpanded;
  final ValueChanged<FolderNode> onPlayFolder;
  final FutureOr<void> Function(FolderNode folder, Offset position) onAddFolder;
  final ValueChanged<FolderNode> onRefreshFolder;
  final ValueChanged<FolderNode> onSearchFolder;
  final ValueChanged<FolderNode> onRevealFolder;
  final ValueChanged<String> onOpenFolder;
  final FutureOr<void> Function(FolderNode folder, Offset position)
  onOpenFolderMenu;
  final ValueChanged<String> onToggleFolderSelection;
  final void Function({
    required List<int> songIds,
    required List<String> folderPaths,
    required String targetFolderPath,
  })
  onMoveLocalItemsToFolder;
  final void Function(int trackId, List<int> queueSongIds) onPlayTrack;
  final ValueChanged<int> onPlaySong;
  final VoidCallback onTogglePlayPause;
  final ValueChanged<int> onToggleSongSelection;
  final ValueChanged<int> onPlayNext;
  final void Function(int songId, bool favorite) onToggleFavorite;
  final FutureOr<void> Function(LibrarySong song, Offset position) onAddSong;
  final FutureOr<void> Function(LibrarySong song, Offset position)
  onOpenSongMenu;
  final ValueChanged<String> onJumpToSongKey;
  final ScrollController? scrollController;
  final int? locatedSongId;

  @override
  Widget build(BuildContext context) {
    final folderContent =
        isCompactLayout
            ? LocalTreeView(
              rows: compactTreeRows,
              nodes: nodes,
              songsById: songsById,
              selectedFolderPaths: selectedFolderPaths,
              selectedSongIds: selectedSongIds,
              selectedTrackId: selectedTrackId,
              isPlaying: isPlaying,
              multiSelect: multiSelect,
              queueSongIds: compactQueueSongIds,
              i18n: i18n,
              onToggleTreeFolderExpanded: onToggleTreeFolderExpanded,
              onPlayFolder: onPlayFolder,
              onAddFolder: onAddFolder,
              onRefreshFolder: onRefreshFolder,
              onSearchFolder: onSearchFolder,
              onRevealFolder: onRevealFolder,
              onOpenFolder: onOpenFolder,
              onOpenFolderMenu: onOpenFolderMenu,
              onToggleFolderSelection: onToggleFolderSelection,
              onMoveLocalItemsToFolder: onMoveLocalItemsToFolder,
              onPlayTrack: onPlayTrack,
              onPlaySong: onPlaySong,
              onTogglePlayPause: onTogglePlayPause,
              onToggleSongSelection: onToggleSongSelection,
              onPlayNext: onPlayNext,
              onToggleFavorite: onToggleFavorite,
              onAddSong: onAddSong,
              onOpenSongMenu: onOpenSongMenu,
            )
            : LocalGridViewFolder(
              childFolders: childFolders,
              nodes: nodes,
              songsById: songsById,
              selectedFolderPaths: selectedFolderPaths,
              multiSelect: multiSelect,
              isCompactLayout: isCompactLayout,
              i18n: i18n,
              onPlayFolder: onPlayFolder,
              onAddFolder: onAddFolder,
              onRefreshFolder: onRefreshFolder,
              onSearchFolder: onSearchFolder,
              onRevealFolder: onRevealFolder,
              onOpenFolder: onOpenFolder,
              onOpenFolderMenu: onOpenFolderMenu,
              onToggleFolderSelection: onToggleFolderSelection,
              onMoveLocalItemsToFolder: onMoveLocalItemsToFolder,
            );
    Widget songContent(LibrarySong song, int index) => LocalDemandSong(
      song: song,
      compact: isCompactLayout,
      selectedIds: selectedSongIds,
      trackId: selectedTrackId,
      playing: isPlaying,
      multiSelect: multiSelect,
      located: song.id == locatedSongId,
      last: index == totalSongs - 1,
      sortMode: sortMode,
      currentSortMode: currentSortMode,
      i18n: i18n,
      onPlay: () => onPlayTrack(song.id, folderQueueSongIds),
      onPlayButton: () => onPlaySong(song.id),
      onTogglePlayPause: onTogglePlayPause,
      onSelect: () => onToggleSongSelection(song.id),
      onPlayNext: () => onPlayNext(song.id),
      onFavorite: () => onToggleFavorite(song.id, !song.favorite),
      onAdd: (position) => onAddSong(song, position),
      onMenu: (position) => onOpenSongMenu(song, position),
    );

    final scrollView = SmPlayerAutoHideScrollbar(
      controller: scrollController!,
      child: CustomScrollView(
        controller: scrollController,
        slivers: [
          if (childFolders.isNotEmpty && !isCompactLayout)
            SliverToBoxAdapter(child: folderContent),
          if (isCompactLayout && compactTreeRows.isNotEmpty)
            SliverList.builder(
              itemCount: compactTreeRows.length,
              itemBuilder: (context, index) {
                final row = compactTreeRows[index];
                if (row.type == LocalCompactTreeRowType.placeholder) {
                  onAccessFolderSong(row.folder!.path, row.songIndex!);
                  return const LibrarySongPlaceholder();
                }
                // A single tree row keeps the existing folder and song interactions.
                return LocalTreeView(
                  rows: [row],
                  nodes: nodes,
                  songsById: songsById,
                  selectedFolderPaths: selectedFolderPaths,
                  selectedSongIds: selectedSongIds,
                  selectedTrackId: selectedTrackId,
                  isPlaying: isPlaying,
                  multiSelect: multiSelect,
                  queueSongIds: compactQueueSongIds,
                  i18n: i18n,
                  onToggleTreeFolderExpanded: onToggleTreeFolderExpanded,
                  onPlayFolder: onPlayFolder,
                  onAddFolder: onAddFolder,
                  onRefreshFolder: onRefreshFolder,
                  onSearchFolder: onSearchFolder,
                  onRevealFolder: onRevealFolder,
                  onOpenFolder: onOpenFolder,
                  onOpenFolderMenu: onOpenFolderMenu,
                  onToggleFolderSelection: onToggleFolderSelection,
                  onMoveLocalItemsToFolder: onMoveLocalItemsToFolder,
                  onPlayTrack: onPlayTrack,
                  onPlaySong: onPlaySong,
                  onTogglePlayPause: onTogglePlayPause,
                  onToggleSongSelection: onToggleSongSelection,
                  onPlayNext: onPlayNext,
                  onToggleFavorite: onToggleFavorite,
                  onAddSong: onAddSong,
                  onOpenSongMenu: onOpenSongMenu,
                );
              },
            ),
          if (totalSongs > 0)
            const SliverToBoxAdapter(child: SizedBox(height: 18)),
          if (isCompactLayout)
            SliverFixedExtentList.builder(
              key: songSliverKey,
              itemExtent:
                  PlaylistControlItemMetrics.rowHeight(
                    MediaQuery.sizeOf(context).width,
                  ) +
                  1,
              itemCount: totalSongs,
              itemBuilder: (context, index) {
                final song = songRows[index];
                _requestSongWindow(index, song);
                if (song == null) {
                  return const LibrarySongPlaceholder();
                }
                return songContent(song, index);
              },
            )
          else
            SliverGrid.builder(
              key: songSliverKey,
              gridDelegate: const LocalSongGridDelegate(),
              itemCount: totalSongs,
              itemBuilder: (context, index) {
                final song = songRows[index];
                _requestSongWindow(index, song);
                if (song == null) {
                  return const LibrarySongPlaceholder();
                }
                return songContent(song, index);
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 80)),
        ],
      ),
    );
    if (songQuickJumpMap.isEmpty) return scrollView;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(
            bottom:
                multiSelect
                    ? multiSelectCommandBarScrollSpacer
                    : SmPlayerShellMetrics.playerTopRadius + 4,
          ),
          child: LocalSongQuickJump(
            basisName: songQuickJumpBasisName,
            enabledKeys: songQuickJumpMap,
            i18n: i18n,
            visible: true,
            onJump: onJumpToSongKey,
            compact: isCompactLayout,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: scrollView),
      ],
    );
  }
}
