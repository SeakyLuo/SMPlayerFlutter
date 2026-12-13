import 'album_cover_hero.dart';
import 'library_scope_access.dart';
import '../../app/loading_state.dart';
import '../data/library_repository.dart';
import '../../playback/source_group_play.dart';
import '../../playback/media_control_model.dart' show formatDuration;
import '../../remote/music_source_providers.dart';
import 'package:smplayer_flutter/src/remote/music_share_models.dart';
import 'package:smplayer_flutter/src/remote/music_source_selector.dart';
import 'package:smplayer_flutter/src/remote/music_share_access.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smplayer_flutter/src/app/duo_shell_layout.dart';
import 'package:smplayer_flutter/src/app/auto_hide_scrollbar_visibility.dart';
import 'package:smplayer_flutter/src/app/shrink_to_fit_text.dart';
import 'package:smplayer_flutter/src/app/smplayer_vector_icons.dart';
import 'package:smplayer_flutter/src/app/text_icon_button.dart';
import 'package:smplayer_flutter/src/app/undoable_notification.dart';
import 'package:smplayer_flutter/src/app/window_drag_provider.dart';
import 'package:smplayer_flutter/src/app/shell_models.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/data/library_models.dart';
import 'package:smplayer_flutter/src/library/data/library_providers.dart';
import 'package:smplayer_flutter/src/library/ui/command_bar.dart';
import 'package:smplayer_flutter/src/library/ui/menu_flyout.dart';
import 'package:smplayer_flutter/src/library/ui/menu_flyout_helpers.dart';
import 'package:smplayer_flutter/src/library/ui/multi_select_command_bar.dart';
import 'package:smplayer_flutter/src/library/ui/default_album_artwork.dart';
import 'package:smplayer_flutter/src/library/ui/headered_playlist_app_bar_portal.dart';
import 'package:smplayer_flutter/src/library/ui/headered_playlist_model.dart';
import 'package:smplayer_flutter/src/library/ui/headered_playlist_shell_metrics.dart';
import 'package:smplayer_flutter/src/library/ui/library_page_actions.dart';
import 'package:smplayer_flutter/src/library/ui/music_dialog.dart';
import 'package:smplayer_flutter/src/library/ui/page_selection_store.dart';
import 'package:smplayer_flutter/src/library/ui/playlist_artwork.dart';
import 'package:smplayer_flutter/src/library/ui/popup_dialog.dart';
import 'package:smplayer_flutter/src/library/ui/song_artwork.dart';
import 'package:smplayer_flutter/src/library/ui/song_display_helpers.dart'
    as song_display;
import 'package:smplayer_flutter/src/platform/desktop_feature_service.dart';
import 'package:smplayer_flutter/src/playback/playlist_control.dart';

part 'headered_playlist_actions.dart';
part 'headered_playlist_paging.dart';
part 'headered_playlist_artwork.dart';
part 'headered_playlist_command_bar.dart';
part 'headered_playlist_cover.dart';
part 'headered_playlist_hero.dart';
part 'headered_playlist_layout.dart';
part 'headered_playlist_loading.dart';
part 'headered_playlist_list.dart';
part 'headered_playlist_portal.dart';
part 'headered_playlist_song_menu.dart';
part 'headered_playlist_theme.dart';

enum HeaderedPlaylistType { album, playlist, favorites }

const _compactHeaderTopInset =
    SmPlayerShellMetrics.minimalTitlebarHeight + 40.0;

typedef HeaderedPlaylistTrackHandler =
    void Function(int trackId, List<int> queueSongIds);
typedef HeaderedPlaylistSongsHandler =
    FutureOr<void> Function(List<int> songIds);
typedef HeaderedPlaylistSortHandler =
    FutureOr<void> Function(
      List<int> songIds,
      PlaylistSortCriterion sortCriterion,
    );

class HeaderedPlaylistControl extends ConsumerStatefulWidget {
  const HeaderedPlaylistControl({
    super.key,
    required this.type,
    required this.title,
    required this.songs,
    required this.selectedTrackId,
    required this.playlists,
    required this.favoritePlaylistId,
    required this.artworkUrl,
    this.coverTransition,
    required this.onPlayTrack,
    required this.onAddSongToPlaylist,
    this.playlistId,
    this.query,
    this.page,
    this.headerSongs,
    this.allowPullToRefresh = false,
    this.isPlaying = false,
    this.removable = false,
    this.showAlbum = false,
    this.canRename = false,
    this.canDelete = false,
    this.canClear = false,
    this.canEditArtwork = false,
    this.canSetPreferred = false,
    this.sortCriterion,
    this.preferenceType,
    this.preferenceItemId,
    this.routeLocation,
    this.onTogglePlayPause,
    this.onAddSongsToPlaylist,
    this.onRemoveSongs,
    this.onRename,
    this.onDelete,
    this.onClear,
    this.onEditArtwork,
    this.onSetPreferred,
    this.onSortSongs,
    this.onArtistClick,
    this.onAlbumClick,
    this.onToggleFavorite,
    this.onMoveToMusicOrPlay,
    this.onPlayNext,
    this.onRecordPlay,
  });

  final bool allowPullToRefresh;
  final LibraryDataQuery? query;
  final LibraryContentData? page;
  final HeaderedPlaylistType type;
  final int? playlistId;
  final String title;
  final List<LibrarySong>? headerSongs;
  final List<LibrarySong> songs;
  final int? selectedTrackId;
  final bool isPlaying;
  final List<LibraryPlaylist> playlists;
  final int favoritePlaylistId;
  final String artworkUrl;
  final AlbumCoverTransition? coverTransition;
  final bool removable;
  final bool showAlbum;
  final bool canRename;
  final bool canDelete;
  final bool canClear;
  final bool canEditArtwork;
  final bool canSetPreferred;
  final PlaylistSortCriterion? sortCriterion;
  final String? preferenceType;
  final String? preferenceItemId;
  final String? routeLocation;
  final HeaderedPlaylistTrackHandler onPlayTrack;
  final VoidCallback? onTogglePlayPause;
  final void Function(int playlistId, int songId) onAddSongToPlaylist;
  final FutureOr<void> Function(int playlistId, List<int> songIds)?
  onAddSongsToPlaylist;
  final HeaderedPlaylistSongsHandler? onRemoveSongs;
  final ValueChanged<String>? onRename;
  final VoidCallback? onDelete;
  final FutureOr<void> Function()? onClear;
  final VoidCallback? onEditArtwork;
  final FutureOr<void> Function(String level)? onSetPreferred;
  final HeaderedPlaylistSortHandler? onSortSongs;
  final ValueChanged<String>? onArtistClick;
  final ValueChanged<String>? onAlbumClick;
  final void Function(int songId, bool favorite)? onToggleFavorite;
  final ValueChanged<int>? onMoveToMusicOrPlay;
  final ValueChanged<LibrarySong>? onPlayNext;
  final VoidCallback? onRecordPlay;

  @override
  ConsumerState<HeaderedPlaylistControl> createState() =>
      _HeaderedPlaylistControlState();
}

class _HeaderedPlaylistControlState
    extends ConsumerState<HeaderedPlaylistControl> {
  late PageSelectionController<int> _selection;
  final _scrollController = ScrollController(keepScrollOffset: false);
  List<int>? _orderedSongIds;
  LibraryDataQuery? _sortQuery;
  Future<List<int>>? _scopeRead;
  LibraryDataQuery? _scopeQuery;
  final _attemptedWindows = <int>{};
  PlaylistSortCriterion? _selectedSortCriterion;
  MusicDialogEntry? _musicDialog;
  List<String> _resolvedPlaylistArtworkUrls = const [];
  String _playlistArtworkSignature = '';
  var _playlistArtworkGeneration = 0;
  var _headerArtworkColorSignature = '';
  var _headerArtworkColorGeneration = 0;
  var _headerCoverColor = _defaultHeaderArtworkColor;
  var _scrollTop = 0.0;
  (LibraryDataQuery?, int)? _lastAnchor;
  String? _selectionSource;
  var _headerCollapsed = false;
  var _shuffleRunning = false;
  var _savingSort = false;
  final _pendingFavoriteSongIds = <int>{};
  final _appBarPortalOwner = Object();
  String? _appBarPortalSignature;
  late final VoidCallback _clearAppBarPortalOwner;

  @override
  void initState() {
    super.initState();
    _selection = PageSelectionController<int>.stored(
      _selectionStorageKeyFor(widget),
    );
    final appBarPortalNotifier = ref.read(
      headeredPlaylistAppBarPortalProvider.notifier,
    );
    _clearAppBarPortalOwner = () {
      clearHeaderedPlaylistAppBarPortalOwnerAfterDispose(
        appBarPortalNotifier,
        _appBarPortalOwner,
      );
    };
    _scrollController.addListener(_handleScroll);
    _refreshPlaylistArtwork();
    _refreshHeaderArtworkColor(_currentHeaderArtworkUrls());
  }

  @override
  void didUpdateWidget(HeaderedPlaylistControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectionStorageKeyFor(oldWidget) != _selectionStorageKeyFor(widget)) {
      _selection = PageSelectionController<int>.stored(
        _selectionStorageKeyFor(widget),
      );
    }
    if (oldWidget.query != widget.query) {
      _sortQuery = null;
      _selectedSortCriterion = null;
      _attemptedWindows.clear();
      _selection.cancel();
    }
    if (oldWidget.songs != widget.songs && widget.query == null) {
      _orderedSongIds = null;
      _selectedSortCriterion = null;
    }
    if (oldWidget.songs != widget.songs ||
        oldWidget.headerSongs != widget.headerSongs ||
        oldWidget.type != widget.type ||
        oldWidget.artworkUrl != widget.artworkUrl) {
      _refreshPlaylistArtwork();
      _refreshHeaderArtworkColor(_currentHeaderArtworkUrls());
    }
  }

  String _selectionStorageKeyFor(HeaderedPlaylistControl widget) {
    return 'headered-playlist:${widget.preferenceType ?? widget.type.name}:${widget.preferenceItemId ?? widget.title}';
  }

  @override
  void dispose() {
    _clearAppBarPortal();
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final source = ref.watch(selectedLibraryDataSourceProvider).source.deviceId;
    if (_selectionSource != source) {
      _selectionSource = source;
      if (widget.query?.kind != LibraryQueryKind.queue) {
        _sortQuery = null;
        _selectedSortCriterion = null;
      }
      _selection.cancel();
      _attemptedWindows.clear();
    }
    ref.watch(libraryPlaylistOverridesProvider);
    ref.watch(libraryDeletedPlaylistIdsProvider);
    ref.watch(libraryPlaylistOrderProvider);
    final query = _effectiveQuery;
    if (query != null) {
      ref.watch(browsingLibraryPageProvider(query));
      listenLibraryPageFailure(ref, query);
    }
    return _buildBody(context);
  }

  @override
  void reassemble() {
    super.reassemble();
    _playlistArtworkSignature = '';
    _refreshPlaylistArtwork();
  }

  void _updateState(VoidCallback fn) {
    setState(fn);
  }

  List<LibraryPlaylist> _effectivePlaylists(List<LibraryPlaylist> playlists) {
    return applyLibraryPlaylistOverridesToPlaylists(
      {
        for (final playlist in widget.playlists) playlist.id: playlist,
        for (final playlist in playlists) playlist.id: playlist,
      }.values.toList(),
      ref.read(libraryPlaylistOverridesProvider),
      ref.read(libraryDeletedPlaylistIdsProvider),
      ref.read(libraryPlaylistOrderProvider),
    );
  }

  void _handleScroll() {
    _attemptedWindows.clear();
    final nextScrollTop = _scrollController.offset;
    if ((nextScrollTop - _scrollTop).abs() < 0.5) {
      return;
    }
    final compact = MediaQuery.sizeOf(context).width <= 720;
    final collapsedThreshold = compact ? 268.0 : 224.0;
    final expandedThreshold = compact ? 232.0 : 186.0;
    final nextHeaderCollapsed =
        _headerCollapsed
            ? nextScrollTop > expandedThreshold
            : nextScrollTop >= collapsedThreshold;
    _updateState(() {
      _scrollTop = nextScrollTop;
      _headerCollapsed = nextHeaderCollapsed;
    });
  }
}
