import 'package:smplayer_flutter/src/app/hold_menu_drag.dart';
import 'package:smplayer_flutter/src/app/touch_actions.dart';
import 'package:flutter/material.dart';

import 'package:smplayer_flutter/src/library/data/library_models.dart';

import 'playlist_control_item.dart';
import '../library/ui/library_song_placeholder.dart';

export 'playlist_control_item.dart';

class PlaylistControlEntry {
  const PlaylistControlEntry({
    required this.key,
    required this.song,
    required this.current,
    required this.playing,
    required this.selected,
    required this.selectionMode,
    required this.onPlayTrack,
    required this.onTogglePlayPause,
    required this.onToggleSelection,
    required this.onOpenContextMenu,
    this.onActivateRow,
    this.logicalIndex,
    this.showAlbum = false,
    this.variant = PlaylistControlItemVariant.standard,
    this.colors,
    this.showCompactPrimaryActions = false,
    this.collapseCompactPrimaryActions = false,
    this.overlayCompactActions = false,
    this.compactDurationWidth,
    this.compactTrailingPadding,
    this.showFavoriteAction = true,
    this.keepFavoriteActionInCompact = false,
    this.keepAddToActionInCompact = false,
    this.favoriteLoading = false,
    this.favoriteSwipeEnabled = true,
    this.playNextLabel,
    this.removeLabel,
    this.addToPlaylistLabel,
    this.favoriteLabel,
    this.moreLabel,
    this.onToggleFavoriteClick,
    this.onAddToPlaylistClick,
    this.onPlayNextClick,
    this.onRemoveFromListClick,
    this.onSeeArtist,
    this.onSeeAlbum,
  });

  final Key key;
  final LibrarySong song;
  final int? logicalIndex;
  final bool current;
  final bool playing;
  final bool selected;
  final bool selectionMode;
  final bool showAlbum;
  final PlaylistControlItemVariant variant;
  final PlaylistControlItemColors? colors;
  final bool showCompactPrimaryActions;
  final bool collapseCompactPrimaryActions;
  final bool overlayCompactActions;
  final double? compactDurationWidth;
  final double? compactTrailingPadding;
  final bool showFavoriteAction;
  final bool keepFavoriteActionInCompact;
  final bool keepAddToActionInCompact;
  final bool favoriteLoading;
  final bool favoriteSwipeEnabled;
  final String? playNextLabel;
  final String? removeLabel;
  final String? addToPlaylistLabel;
  final String? favoriteLabel;
  final String? moreLabel;
  final VoidCallback onPlayTrack;
  final VoidCallback? onActivateRow;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onToggleSelection;
  final VoidCallback? onToggleFavoriteClick;
  final PlaylistControlMenuHandler? onAddToPlaylistClick;
  final VoidCallback? onPlayNextClick;
  final VoidCallback? onRemoveFromListClick;
  final PlaylistControlContextMenuHandler onOpenContextMenu;
  final ValueChanged<String>? onSeeArtist;
  final VoidCallback? onSeeAlbum;
}

class PlaylistControl extends StatelessWidget {
  const PlaylistControl({
    super.key,
    required this.entries,
    this.totalCount,
    this.entryBuilder,
    this.padding = EdgeInsets.zero,
    this.itemShellBuilder,
  }) : scrollController = null,
       onReorder = null;

  const PlaylistControl.sliver({
    super.key,
    required this.entries,
    this.totalCount,
    this.entryBuilder,
    this.itemShellBuilder,
  }) : padding = EdgeInsets.zero,
       scrollController = null,
       onReorder = null;

  const PlaylistControl.reorderable({
    super.key,
    required this.entries,
    this.totalCount,
    this.entryBuilder,
    required this.scrollController,
    required this.onReorder,
    this.padding = EdgeInsets.zero,
    this.itemShellBuilder,
  });

  final List<PlaylistControlEntry> entries;
  final int? totalCount;
  final PlaylistControlEntry? Function(int index)? entryBuilder;
  final EdgeInsets padding;
  final ScrollController? scrollController;
  final ReorderCallback? onReorder;
  final Widget Function(BuildContext context, int index, Widget child)?
  itemShellBuilder;

  @override
  Widget build(BuildContext context) {
    if (onReorder != null) {
      return ReorderableListView.builder(
        scrollController: scrollController,
        padding: padding,
        buildDefaultDragHandles: false,
        itemCount: totalCount ?? entries.length,
        onReorderItem: onReorder!,
        itemBuilder: (context, index) {
          final entry =
              entryBuilder == null ? entries[index] : entryBuilder!(index);
          if (entry == null) {
            return LibrarySongPlaceholder(key: ValueKey(index));
          }
          if (mobileControls(context)) {
            return HoldMenuReorderListener(
              onMenu: entry.onOpenContextMenu,
              key: entry.key,
              index: index,
              enabled: !entry.selectionMode,
              child: _buildEntry(context, index, entry),
            );
          }
          return ReorderableDragStartListener(
            key: entry.key,
            index: index,
            child: _buildEntry(context, index, entry),
          );
        },
      );
    }

    return ListView.builder(
      controller: scrollController,
      padding: padding,
      itemCount: totalCount ?? entries.length,
      itemBuilder: (context, index) {
        return _buildAt(context, index);
      },
    );
  }

  Widget buildSliver(BuildContext context) {
    return SliverList.builder(
      itemCount: totalCount ?? entries.length,
      itemBuilder: (context, index) {
        return _buildAt(context, index);
      },
    );
  }

  Widget _buildAt(BuildContext context, int index) {
    final entry = entryBuilder == null ? entries[index] : entryBuilder!(index);
    if (entry == null) return const LibrarySongPlaceholder();
    return _buildEntry(context, index, entry);
  }

  Widget _buildEntry(
    BuildContext context,
    int index,
    PlaylistControlEntry entry,
  ) {
    final item = PlaylistControlItem(
      key: entry.key,
      longPressMenuEnabled: onReorder == null,
      song: entry.song,
      current: entry.current,
      playing: entry.playing,
      selected: entry.selected,
      selectionMode: entry.selectionMode,
      showAlbum: entry.showAlbum,
      variant: entry.variant,
      colors: entry.colors,
      showCompactPrimaryActions: entry.showCompactPrimaryActions,
      collapseCompactPrimaryActions: entry.collapseCompactPrimaryActions,
      overlayCompactActions: entry.overlayCompactActions,
      compactDurationWidth: entry.compactDurationWidth,
      compactTrailingPadding: entry.compactTrailingPadding,
      showFavoriteAction: entry.showFavoriteAction,
      keepFavoriteActionInCompact: entry.keepFavoriteActionInCompact,
      keepAddToActionInCompact: entry.keepAddToActionInCompact,
      favoriteLoading: entry.favoriteLoading,
      swipeEnabled: true,
      favoriteSwipeEnabled: entry.favoriteSwipeEnabled,
      playNextLabel: entry.playNextLabel,
      removeLabel: entry.removeLabel,
      addToPlaylistLabel: entry.addToPlaylistLabel,
      favoriteLabel: entry.favoriteLabel,
      moreLabel: entry.moreLabel,
      onPlayTrack: entry.onPlayTrack,
      onActivateRow: entry.onActivateRow,
      onTogglePlayPause: entry.onTogglePlayPause,
      onToggleSelection: entry.onToggleSelection,
      onToggleFavoriteClick: entry.onToggleFavoriteClick,
      onAddToPlaylistClick: entry.onAddToPlaylistClick,
      onPlayNextClick: entry.onPlayNextClick,
      onRemoveFromListClick: entry.onRemoveFromListClick,
      onOpenContextMenu: entry.onOpenContextMenu,
      onSeeArtist: entry.onSeeArtist,
      onSeeAlbum: entry.onSeeAlbum,
    );
    return itemShellBuilder?.call(context, index, item) ?? item;
  }
}

class PlaylistControlSliver extends StatelessWidget {
  const PlaylistControlSliver({
    super.key,
    required this.entries,
    this.totalCount,
    this.entryBuilder,
    this.itemShellBuilder,
  });

  final List<PlaylistControlEntry> entries;
  final int? totalCount;
  final PlaylistControlEntry? Function(int index)? entryBuilder;
  final Widget Function(BuildContext context, int index, Widget child)?
  itemShellBuilder;

  @override
  Widget build(BuildContext context) {
    return PlaylistControl.sliver(
      entries: entries,
      totalCount: totalCount,
      entryBuilder: entryBuilder,
      itemShellBuilder: itemShellBuilder,
    ).buildSliver(context);
  }
}
