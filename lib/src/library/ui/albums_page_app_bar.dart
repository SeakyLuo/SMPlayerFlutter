part of 'albums_page.dart';

extension _AlbumsPageAppBar on _AlbumsPageState {
  void _clearAppBarPortalOwner() {
    clearWorkspaceAppBarPortalOwnerAfterDispose(
      _appBarPortalNotifier,
      _appBarPortalOwner,
    );
  }

  void _syncAppBarPortal({
    required bool showPortal,
    required String routePath,
    required String title,
    required SmPlayerI18n i18n,
    required List<String> searchSuggestions,
    required List<SearchHistoryEntry> searchHistoryEntries,
    required bool showQuickJump,
    bool quickJumpDisabled = false,
  }) {
    final signature =
        '$showPortal:$routePath:$title:$_appBarSearchOpen:$_searchDraft:$_searchQuery:$_sortCriterion:$_searchFocused:$showQuickJump:$quickJumpDisabled:$_albumQuickJumpPanelOpen:${searchSuggestions.length}:${searchHistoryEntries.length}';
    if (_appBarPortalSignature == signature) {
      return;
    }
    _appBarPortalSignature = signature;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final notifier = ref.read(workspaceAppBarPortalProvider.notifier);
      if (!showPortal) {
        if (notifier.state?.owner == _appBarPortalOwner) {
          notifier.state = null;
        }
        return;
      }
      notifier.state = WorkspaceAppBarPortalEntry(
        owner: _appBarPortalOwner,
        routePath: routePath,
        routeLocation: routePath,
        title: title,
        content: _buildAlbumsAppBarActions(
          i18n,
          searchSuggestions: searchSuggestions,
          searchHistoryEntries: searchHistoryEntries,
          showQuickJump: showQuickJump,
          quickJumpDisabled: quickJumpDisabled,
        ),
        replacesTitle: _appBarSearchOpen,
      );
    });
  }

  Widget _buildAlbumsAppBarActions(
    SmPlayerI18n i18n, {
    required List<String> searchSuggestions,
    required List<SearchHistoryEntry> searchHistoryEntries,
    required bool showQuickJump,
    required bool quickJumpDisabled,
  }) {
    return _AlbumsAppBarActions(
      searchOpen: _appBarSearchOpen,
      quickJump:
          showQuickJump
              ? _buildAlbumQuickJumpToggle(i18n, disabled: quickJumpDisabled)
              : null,
      searchDraft: _searchDraft,
      searchHasText: _searchDraft.isNotEmpty || _searchQuery.isNotEmpty,
      sortCriterion: _sortCriterion,
      i18n: i18n,
      searchFocused: _searchFocused,
      searchSuggestions: searchSuggestions,
      searchHistoryEntries: searchHistoryEntries,
      onOpenSearch: () {
        setState(() {
          _albumQuickJumpPanelOpen = false;
          _appBarSearchOpen = true;
          _searchFocused = true;
        });
      },
      onCloseSearch: () {
        setState(() {
          _appBarSearchOpen = false;
          _searchFocused = false;
        });
      },
      onSearchChanged: (value) {
        setState(() {
          _searchDraft = value;
        });
      },
      onSearchFocusChanged: _changeSearchFocus,
      onSearchSubmitted: () {
        _submitSearch(closeAppBar: true);
      },
      onClearSearch: _clearSearch,
      onSelectSearchSuggestion: _selectSearchQuery,
      onRemoveRecentSearch: _removeRecentSearch,
      onClearRecentSearches: _clearRecentSearches,
      onChangeAlbumSort: _changeAlbumSort,
    );
  }
}
