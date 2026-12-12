part of 'local_page.dart';

extension _LocalPageCommandBar on _LocalPageState {
  Widget _buildDirectoryCommandBar(
    BuildContext context,
    SmPlayerI18n i18n,
    FolderNode currentNode,
    LibraryContentData snapshot,
    Map<String, FolderNode> nodes,
    Map<int, LibrarySong> songsById,
    List<MultiSelectCommandBarPlaylist> playlists,
    bool isCompactLayout,
    bool contentUnavailable,
    bool contentLoading,
    int folderCount,
    int songCount,
    List<int> visibleSongIds,
    bool hasSubfolderSongs,
  ) {
    final isSubfolder = currentNode.relativePath.isNotEmpty;
    final canEdit = !contentUnavailable && _canWriteDirectory;
    final canManageFolder = isSubfolder && canEdit;
    final source = _source;
    final parentPath = getParentPath(currentNode.relativePath);
    final canMoveFolder =
        canManageFolder &&
        nodes.keys.any(
          (path) =>
              path != parentPath &&
              path != currentNode.relativePath &&
              !path.startsWith('${currentNode.relativePath}/'),
        );
    return CommandBar(
      contentSizing: CommandBarContentSizing.intrinsic,
      overflowReserve: isCompactLayout ? 44 : 0,
      overflowLabel: i18n.t('player.more'),
      overflowItems: [
        if (isSubfolder && !contentUnavailable && currentNode.songCount > 0)
          buildDeferredAddToMenu(
            i18n,
            () => _loadFolderAddToMenu(
              currentNode,
              songsById,
              playlists,
              snapshot,
              i18n,
            ),
          ),
        if (canMoveFolder)
          MenuFlyoutItem(
            key: 'move-folder',
            text: i18n.t('context.moveToFolder'),
            icon: FluentIcons.folder_20_regular,
            loadSubmenu:
                (_) async => buildLocalMoveToFolderMenuItems(
                  nodes: nodes,
                  songsById: songsById,
                  songIds: const [],
                  folderPaths: [currentNode.path],
                  i18n: i18n,
                  onMoveToFolder: (targetFolder) {
                    _moveLocalItemsToFolder(
                      songIds: const [],
                      folderPaths: [currentNode.path],
                      targetFolderPath: targetFolder.path,
                      onMoved: () {
                        if (_source == source &&
                            widget.currentRelativePath ==
                                currentNode.relativePath) {
                          _openFolder(parentPath);
                        }
                      },
                    );
                  },
                ),
          ),
        if (canManageFolder) _buildFolderPreferenceMenuItem(i18n, currentNode),
        if (!_remote &&
            !kIsWeb &&
            (switch (defaultTargetPlatform) {
              TargetPlatform.macOS ||
              TargetPlatform.windows ||
              TargetPlatform.linux => true,
              _ => false,
            }))
          MenuFlyoutItem(
            key: 'show-in-file-manager',
            text: i18n.revealInFileManagerLabel('context.reveal'),
            pendingText: i18n.t('context.openingLocal'),
            icon: FluentIcons.folder_open_20_regular,
            disabled: contentUnavailable,
            onPressed: () => _revealFolder(currentNode),
          ),
        MenuFlyoutItem(
          key: 'hidden-folders',
          text: i18n.t('local.viewHiddenFolders'),
          icon: FluentIcons.folder_prohibited_20_regular,
          onPressed: () => context.push<void>('/hidden-folders'),
        ),
        const MenuFlyoutItem.separator(key: 'folder-management'),
        if (canManageFolder) ...[
          MenuFlyoutItem(
            key: 'delete-folder',
            text: i18n.t('local.deleteFolder'),
            icon: FluentIcons.delete_20_regular,
            onPressed: () => _requestDeleteFolder(currentNode, i18n),
          ),
          MenuFlyoutItem(
            key: 'rename-folder',
            text: i18n.t('local.renameFolder'),
            icon: FluentIcons.rename_20_regular,
            onPressed:
                () => _renameFolder(
                  folder: currentNode,
                  nodes: nodes,
                  rootPath: snapshot.rootPath,
                  i18n: i18n,
                ),
          ),
        ],
        MenuFlyoutItem(
          key: 'sort',
          text: i18n.t('common.sort'),
          icon: FluentIcons.arrow_sort_20_regular,
          disabled: !canEdit,
          submenu: _localSortMenuItems(currentNode, i18n),
        ),
        MenuFlyoutItem(
          key: 'search-directory',
          text: i18n.t('local.searchDirectory'),
          icon: FluentIcons.search_20_regular,
          disabled: contentUnavailable,
          onPressed: () => _searchDirectory(currentNode, i18n),
        ),
        if (canManageFolder)
          MenuFlyoutItem(
            key: 'hide-folder',
            text: i18n.t('local.hideFolder'),
            icon: FluentIcons.eye_off_20_regular,
            onPressed: () => _hideFolder(currentNode),
          ),
      ],
      content:
          contentUnavailable && !contentLoading
              ? const SizedBox.shrink()
              : LocalDirectoryCount(
                loading: contentLoading,
                folders: folderCount,
                songs: songCount,
              ),
      children: [
        CommandBarButton(
          iconWidget: const ShuffleIcon(),
          useShuffleIcon: true,
          label: i18n.t('nowPlaying.randomPlay'),
          loading: _shuffleRunning,
          disabled: _shuffleRunning,
          overflowSubmenu:
              !contentUnavailable &&
                      visibleSongIds.isNotEmpty &&
                      hasSubfolderSongs
                  ? _localShuffleMenuItems(currentNode, visibleSongIds, i18n)
                  : const [],
          onPressedWithContext:
              contentUnavailable
                  ? null
                  : (buttonContext) => _playShuffledFromToolbar(
                    buttonContext,
                    currentNode,
                    visibleSongIds,
                    hasSubfolderSongs,
                    i18n,
                  ),
        ),
        CommandBarButton(
          icon: FluentIcons.arrow_sync_24_regular,
          label:
              isCompactLayout
                  ? i18n.t('local.updateFolderShort')
                  : i18n.t('local.updateFolder'),
          loading: _refreshFolderRunning,
          loadingProgress: _refreshButtonProgressNotifier,
          canOverflow: !_refreshFolderRunning,
          onPressed:
              contentUnavailable || !_canWriteDirectory
                  ? null
                  : () =>
                      _refreshFolderRunning
                          ? _showRefreshFolderTask()
                          : _refreshFolder(currentNode, i18n),
        ),
        CommandBarButton(
          icon: FluentIcons.add_24_regular,
          label: i18n.t('local.newFolder'),
          onPressed:
              contentUnavailable || !_canWriteDirectory
                  ? null
                  : () => _createFolder(
                    parent: currentNode,
                    nodes: nodes,
                    rootPath: snapshot.rootPath,
                    i18n: i18n,
                  ),
        ),
        CommandBarButton(
          icon: FluentIcons.multiselect_ltr_24_regular,
          label: i18n.t('albums.multiSelect'),
          active: _multiSelect,
          activeMatchesHover: true,
          tooltip:
              _multiSelect ? i18n.t('common.exitMultiSelectTooltip') : null,
          onPressed: contentUnavailable ? null : _toggleMultiSelect,
        ),
      ],
    );
  }
}
