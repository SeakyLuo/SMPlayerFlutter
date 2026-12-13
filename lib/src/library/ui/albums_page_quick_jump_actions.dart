part of 'albums_page.dart';

extension _AlbumsPageQuickJumpActions on _AlbumsPageState {
  Widget _buildAlbumQuickJumpToggle(
    SmPlayerI18n i18n, {
    bool disabled = false,
  }) {
    final standard = i18n.libraryIndex == LibraryIndex.standard;
    return CommandBarButton(
      key: const ValueKey('Albums.QuickJumpToggle'),
      disabled: disabled,
      label: standard ? LibraryQuickJumpIcon.label : i18n.t('quickJump.index'),
      iconWidget: standard ? const LibraryQuickJumpIcon() : null,
      showLabel: !standard,
      active: _albumQuickJumpPanelOpen,
      canOverflow: false,
      minWidth: 40,
      maxWidth: standard ? 40 : null,
      horizontalPadding: standard ? 0 : 8,
      onPressed: () {
        _updateState(() {
          _albumQuickJumpPanelOpen = !_albumQuickJumpPanelOpen;
        });
      },
    );
  }

  void _closeAlbumQuickJump() {
    _updateState(() {
      _albumQuickJumpPanelOpen = false;
    });
  }

  void _dismissAlbumQuickJumpAfterLayout() {
    if (_albumQuickJumpPanelOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _closeAlbumQuickJump();
      });
    }
  }

  void _jumpToAlbumKey(String key, double offset) {
    final position = _albumGridScrollController.position;
    _updateState(() {
      _albumQuickJumpTargetKey = key;
      _albumQuickJumpPanelOpen = false;
      _albumQuickJumpJumping = true;
    });
    position.jumpTo(min(offset, position.maxScrollExtent));
    _albumQuickJumpJumping = false;
  }

  void _scrollAlbumsToTop() {
    if (!_albumGridScrollController.hasClients) {
      return;
    }

    _updateState(() {
      _albumScrollTop = 0;
      _albumQuickJumpTargetKey = null;
      _albumQuickJumpJumping = false;
    });
    _albumGridScrollController.jumpTo(0);
  }

  void _handleAlbumGridScroll() {
    final nextScrollTop = _albumGridScrollController.offset;
    if (nextScrollTop == _albumScrollTop) {
      return;
    }

    final offsets = _albumSectionOffsetMap;
    final previousKey =
        offsets.isEmpty ? null : _getActiveAlbumQuickJumpKey(offsets);
    _albumScrollTop = nextScrollTop;
    if (!_albumQuickJumpJumping) {
      _albumQuickJumpTargetKey = null;
    }
    if (offsets.isNotEmpty &&
        previousKey != _getActiveAlbumQuickJumpKey(offsets)) {
      _updateState(() {});
    }
  }

  String _getActiveAlbumQuickJumpKey(Map<String, double> sectionOffsets) {
    if (sectionOffsets.containsKey(_albumQuickJumpTargetKey)) {
      return _albumQuickJumpTargetKey!;
    }

    var activeKey = sectionOffsets.keys.first;
    for (final section in sectionOffsets.entries) {
      if (section.value > _albumScrollTop) break;
      activeKey = section.key;
    }
    return activeKey;
  }

  void _showProcessing() {
    _processingTimer?.cancel();
    _updateState(() {
      _processing = true;
    });
    _processingTimer = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) {
        return;
      }
      _updateState(() {
        _processing = false;
      });
    });
  }

  String _allAlbumsTitle(
    LibraryContentData snapshot,
    List<AlbumView> albums,
    SmPlayerI18n i18n,
  ) {
    return snapshot.showCount
        ? i18n.t('library.allAlbumsWithCount', {'count': albums.length})
        : i18n.t('library.allAlbums');
  }
}
