import 'package:smplayer_flutter/src/app/touch_actions.dart';
import 'library_scope_access.dart';
import 'library_query_failure.dart';
import 'package:smplayer_flutter/src/library/ui/library_load_failure.dart';
import 'package:smplayer_flutter/src/remote/music_share_access.dart';
import '../../remote/music_source_providers.dart';
import 'dart:async';
import '../../app/smplayer_auto_hide_scrollbar.dart';
import '../../playback/playlist_control_item.dart';
import 'dart:math';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_interaction_colors.dart';
import '../../app/auto_hide_scrollbar_visibility.dart';
import '../../app/duo_shell_layout.dart';
import '../../app/loading_state.dart';
import '../../app/smplayer_vector_icons.dart';
import '../../app/undoable_notification.dart';
import '../../app/uniform_multi_select_icon.dart';
import '../../app/workspace_app_bar_portal.dart';
import '../../i18n/app_i18n.dart';
import '../../playback/media_control_provider.dart';
import '../../playback/playback_queue_actions.dart';
import '../../playback/playing_wave.dart';
import '../data/library_models.dart';
import '../data/library_time_codec.dart';
import '../data/library_providers.dart';
import 'artwork_floating_action_button.dart';
import 'artists_page_model.dart' show getSongArtists;
import 'command_bar.dart';
import 'menu_flyout.dart';
import 'menu_flyout_helpers.dart';
import 'headered_playlist_model.dart' show getNextPlaylistName;
import 'library_page_actions.dart';
import 'library_quick_jump_panel.dart';
import 'music_dialog.dart';
import 'multi_select_command_bar.dart';
import 'page_selection_store.dart';
import 'quick_jump_tooltip.dart';
import 'quick_jump_rail_column.dart';
import 'song_display_helpers.dart' as song_display;
import '../data/library_text.dart';
import 'song_artwork.dart';
import '../../platform/desktop_feature_service.dart';

part 'music_library_layout.dart';
part 'music_library_loading.dart';
part 'music_library_actions.dart';
part 'music_library_table.dart';
part 'music_library_table_rows.dart';
part 'music_library_row_overlays.dart';
part 'music_library_rows.dart';
part 'music_library_sort_bar.dart';
part 'music_library_quick_jump.dart';
part 'music_library_helpers.dart';

const _wideVirtualRowHeight = 58.0;
const _compactVirtualRowHeight = 76.0;
const _minColumnWidth = 86.0;

enum _LibraryColumn {
  artwork,
  title,
  artist,
  album,
  duration,
  favorite,
  playCount,
  dateAdded,
}

const _defaultColumnWidths = {
  _LibraryColumn.artwork: 66.0,
  _LibraryColumn.title: 280.0,
  _LibraryColumn.artist: 200.0,
  _LibraryColumn.album: 240.0,
  _LibraryColumn.duration: 110.0,
  _LibraryColumn.favorite: 96.0,
  _LibraryColumn.playCount: 120.0,
  _LibraryColumn.dateAdded: 170.0,
};

class MusicLibraryPage extends ConsumerStatefulWidget {
  const MusicLibraryPage({super.key, this.searchQuery = ''});

  final String searchQuery;

  @override
  ConsumerState<MusicLibraryPage> createState() => _MusicLibraryPageState();
}

class _MusicLibraryPageState extends ConsumerState<MusicLibraryPage> {
  LibraryDataQuery get _pageQuery => LibraryDataQuery(
    LibraryQueryKind.songs,
    limit: 200,
    text: widget.searchQuery,
    substringSearch: true,
    libraryIndex:
        ref.read(smPlayerI18nProvider).valueOrNull?.libraryIndex ??
        LibraryIndex.standard,
    order: _sortCriterion,
    descending: _sortDirection == MusicLibrarySortDirection.descending,
  );

  var _sortCriterion = MusicLibrarySortCriterion.title;
  var _snapshotSortCriterion = MusicLibrarySortCriterion.title;
  var _sortDirection = MusicLibrarySortDirection.ascending;
  var _quickJumpPanelOpen = false;
  String? _quickJumpPinnedKey;
  var _scrollOffset = 0.0;
  var _compactLayout = false;
  final _columnWidths = {..._defaultColumnWidths};
  final _scrollController = ScrollController();
  final _selection = PageSelectionController<int>.stored('music-library');
  final _appBarPortalOwner = Object();
  String? _appBarPortalSignature;
  late final StateController<WorkspaceAppBarPortalEntry?> _appBarPortalNotifier;
  MusicDialogEntry? _musicDialog;
  LibraryDataQuery? _accessedPageQuery;
  (LibraryDataQuery, int)? _lastAnchor;
  Future<List<int>>? _scopeRead;
  LibraryDataQuery? _scopeReadQuery;

  @override
  void initState() {
    super.initState();
    _appBarPortalNotifier = ref.read(workspaceAppBarPortalProvider.notifier);
    _scrollController.addListener(_handleScroll);
  }

  @override
  void didUpdateWidget(covariant MusicLibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchQuery != oldWidget.searchQuery) {
      _selection.clearSelection();
    }
  }

  @override
  void dispose() {
    _clearAppBarPortalOwner();
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    super.dispose();
  }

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
    bool showActions = true,
    bool showQuickJump = false,
    required bool quickJumpActive,
    String? quickJumpLabel,
    required bool multiSelect,
    required String multiSelectLabel,
    required String exitMultiSelectTooltip,
  }) {
    final signature =
        '$showPortal:$routePath:$title:$showActions:$showQuickJump:$quickJumpActive:$quickJumpLabel:$multiSelect';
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
        title: title,
        content:
            !showActions && !showQuickJump
                ? const SizedBox.shrink()
                : CommandBar(
                  style: CommandBarStyleVariant.appBar,
                  dynamicOverflow: false,
                  children: [
                    if (showActions)
                      CommandBarButton(
                        key: const ValueKey('MusicLibrary.MultiSelectToggle'),
                        iconWidget: Builder(
                          builder: (context) {
                            final theme = IconTheme.of(context);
                            return UniformMultiSelectIcon(
                              size: theme.size!,
                              color: theme.color!,
                              strokeWidth: 1.2,
                            );
                          },
                        ),
                        label: multiSelectLabel,
                        showLabel: false,
                        active: multiSelect,
                        activeMatchesHover: true,
                        tooltip:
                            multiSelect
                                ? exitMultiSelectTooltip
                                : multiSelectLabel,
                        canOverflow: false,
                        minWidth: 40,
                        maxWidth: 40,
                        horizontalPadding: 0,
                        onPressed: () {
                          setState(() {
                            _quickJumpPanelOpen = false;
                            _selection.toggleMultiSelect();
                          });
                        },
                      ),
                    if (showQuickJump)
                      CommandBarButton(
                        key: const ValueKey('MusicLibrary.QuickJumpToggle'),
                        disabled: !showActions,
                        label: quickJumpLabel ?? LibraryQuickJumpIcon.label,
                        iconWidget:
                            quickJumpLabel == null
                                ? const LibraryQuickJumpIcon()
                                : null,
                        showLabel: quickJumpLabel != null,
                        active: quickJumpActive,
                        canOverflow: false,
                        minWidth: 40,
                        maxWidth: quickJumpLabel == null ? 40 : null,
                        horizontalPadding: quickJumpLabel == null ? 0 : 8,
                        onPressed: () {
                          setState(() {
                            _quickJumpPanelOpen = !_quickJumpPanelOpen;
                          });
                        },
                      ),
                  ],
                ),
      );
    });
  }

  void _updateLibraryState(VoidCallback action) => setState(action);

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(right: DuoWorkspaceInset.of(context)),
    child: _buildLibraryPage(context),
  );
}
