part of 'shell_page.dart';

class _MacMusicMenuBridge {
  _MacMusicMenuBridge(this.shell);

  final _SmPlayerShellPageState shell;
  static const channel = MethodChannel('smplayer_flutter/main_menu');
  final _items = <String, MenuFlyoutItem>{};
  String? _locale;
  ({bool up, bool down})? _volumeAvailability;

  void attach() => channel.setMethodCallHandler(_handle);
  void dispose() => channel.setMethodCallHandler(null);

  void sync(SmPlayerI18n i18n, MediaControlState state) {
    if (i18n.messages.isEmpty) return;
    if (_locale != i18n.locale) {
      _locale = i18n.locale;
      unawaited(
        channel.invokeMethod<void>('configure', {
          'library': i18n.t('library.title'),
          'recent': i18n.t('common.recent'),
          'song': i18n.t('common.songs'),
          'playback': i18n.t('sidebar.playback'),
          'display': i18n.t('context.view'),
          'settings': i18n.t('common.settings'),
          'help': i18n.t('common.help'),
          'releaseNotes': i18n.t('settings.releaseNotes'),
          'privacyPolicy': i18n.t('settings.privacyPolicy'),
          'systemLog': i18n.t('settings.systemLog'),
          'feedback': i18n.t('settings.feedback'),
          'viaEmail': i18n.t('settings.viaEmail'),
          'viaWebBrowser': i18n.t('settings.viaWebBrowser'),
          'loading': i18n.t('nowPlaying.loading'),
          'empty': i18n.t('recent.empty'),
          'volumeUp': i18n.t('player.increaseVolume'),
          'volumeDown': i18n.t('player.decreaseVolume'),
          'volumeMax': i18n.t('player.setMaximumVolume'),
          'volumeMin': i18n.t('player.setMinimumVolume'),
          'enterFullScreen': i18n.t('player.enterFullScreen'),
          'exitFullScreen': i18n.t('nowPlaying.exitFullScreenItem'),
          'playback/toggle': i18n.t('player.play'),
          'playback/stop': i18n.t('player.stop'),
          'playback/next': i18n.t('player.next'),
          'playback/previous': i18n.t('player.previous'),
          'playback/quick-play': i18n.t('nowPlaying.quickPlay'),
          'playback/current': i18n.t('nowPlaying.locateCurrent'),
          'playback/back': i18n.t('sidebar.back'),
          'display/display-options': i18n.t('settings.display'),
          'display/search': i18n.t('common.search'),
          'display/%2Fnow-playing': i18n.t('common.nowPlaying'),
          'display/desktopLyrics': i18n.t('player.desktopLyrics'),
        }),
      );
    }
    final availability = (
      up: state.volume < 100 || state.isMuted,
      down: state.volume > 0,
    );
    if (_volumeAvailability == availability) return;
    _volumeAvailability = availability;
    unawaited(
      channel.invokeMethod<void>('setVolumeAvailability', {
        'up': availability.up,
        'down': availability.down,
      }),
    );
  }

  Future<Object?> _handle(MethodCall call) async {
    final path = call.arguments as String;
    if (call.method == 'openHelpItem') {
      switch (path) {
        case 'releaseNotes':
          shell._showMenuWorkspace();
          await shell._openReleaseNotes();
        case 'systemLog':
          await revealSystemLogs();
        case 'privacyPolicy':
          await openPrivacyPolicy();
        case 'viaEmail':
          await sendFeedbackEmail(shell.context.smPlayerI18n);
        case 'viaWebBrowser':
          await openFeedbackInBrowser();
        default:
          throw MissingPluginException(path);
      }
      return null;
    }
    if (call.method == 'activateVolume') {
      final controller = shell._mediaControlController;
      const step = 5;
      final volume = controller.state.volume;
      final next = switch (path) {
        'volumeUp' => volume + step,
        'volumeDown' => volume - step,
        'volumeMax' => 100,
        'volumeMin' => 0,
        _ => throw MissingPluginException(path),
      };
      controller.onVolumeChange(next);
      return null;
    }
    final context = shell.context;
    if (call.method == 'activate' || call.method == 'activateShortcut') {
      await runMusicShareAction(context, () async {
        final item =
            call.method == 'activateShortcut'
                ? await _shortcutItem(path)
                : _items[path];
        if (!context.mounted || item == null || item.disabled) return;
        if (item.onPressedWithContext case final callback?) {
          await callback(context);
        } else {
          await item.onPressed?.call();
        }
      });
      return null;
    }
    var items = <MenuFlyoutItem>[];
    await runMusicShareAction(context, () async {
      if (_items[path] case final parent?) {
        items = await parent.loadSubmenu!(context);
      } else {
        items = await shell._topMenuItems(path);
      }
    });
    if (!context.mounted) return null;
    _items.removeWhere((key, _) => key.startsWith('$path/'));
    return _encode(path, items);
  }

  Future<MenuFlyoutItem?> _shortcutItem(String path) async {
    final separator = path.indexOf('/');
    final root = path.substring(0, separator);
    final key = Uri.decodeComponent(path.substring(separator + 1));
    final items = await shell._topMenuItems(root);
    return items.where((item) => item.key == key).firstOrNull;
  }

  List<Map<String, Object>> _encode(String parent, List<MenuFlyoutItem> items) {
    return [
      for (final item in items)
        if (item.separator)
          {'separator': true}
        else
          () {
            final path = '$parent/${Uri.encodeComponent(item.key)}';
            _items[path] = item;
            return <String, Object>{
              'path': path,
              'label': item.text,
              'enabled': !item.disabled,
              'checked': item.checked,
              if (item.loadSubmenu != null)
                'lazy': true
              else if (item.submenu.isNotEmpty)
                'children': _encode(path, item.submenu),
            };
          }(),
    ];
  }
}

extension _ShellMacMenus on _SmPlayerShellPageState {
  void _focusMacMenuSearch() {
    _showMenuWorkspace();
    final mode = SmPlayerShellMetrics.navigationModeForWidth(
      MediaQuery.sizeOf(context).width,
    );
    final minimal = mode == SmPlayerNavigationMode.minimal;
    if (minimal ? !_isMinimalNavigationOpen : !_isNavigationPaneOpen) {
      _toggleNavigationPane();
    }
    setState(() => _navigationSearchFocusEpoch += 1);
  }

  void _showMenuWorkspace() {
    if (_isMiniMode) _exitMiniMode();
    if (_isImmersiveModeOverlayVisible) _exitImmersiveMode();
  }

  void _openMacMenuLocation(String location) {
    _showMenuWorkspace();
    _navigateTo(location);
  }

  Future<List<MenuFlyoutItem>> _topMenuItems(String root) async {
    final i18n = context.smPlayerI18n;
    MenuFlyoutItem route(String key, String location) => MenuFlyoutItem(
      key: location,
      text: i18n.t(key),
      onPressed: () => _openMacMenuLocation(location),
    );
    if (root == 'recent') {
      final data = await ref.read(recentPageDataProvider.future);
      if (!mounted) return [];
      return _macRecentItems(data, i18n);
    }
    if (root == 'library') {
      final source = buildMusicSourceMenuItem(context, alwaysShow: true)!;
      return [
        source,
        const MenuFlyoutItem.separator(key: 'navigation'),
        route('library.allSongs', '/songs'),
        route('common.artists', '/artists'),
        route('common.albums', '/albums'),
        route('common.local', '/local'),
        route('common.myFavorites', '/favorites'),
        MenuFlyoutItem(
          key: 'playlists',
          text: i18n.t('common.playlists'),
          loadSubmenu: (_) async {
            final source = ref.read(selectedLibraryDataSourceProvider);
            final page = await source.query(
              LibraryDataQuery(
                LibraryQueryKind.playlistIndex,
                source: source.source.deviceId,
              ),
            );
            return [
              route('search.viewAll', '/playlists'),
              for (final p in page.playlists
                  .where((p) => !p.isBuiltIn)
                  .take(10))
                MenuFlyoutItem(
                  key: 'playlist-${p.id}',
                  text: p.name,
                  onPressed: () => _openMacMenuLocation('/playlists/${p.id}'),
                ),
            ];
          },
        ),
      ];
    }
    if (root == 'display') {
      return [
        MenuFlyoutItem(
          key: 'display-options',
          text: i18n.t('settings.display'),
          onPressed: () => _openMacMenuLocation('/settings#display'),
        ),
        MenuFlyoutItem(
          key: 'search',
          text: i18n.t('common.search'),
          onPressed: _focusMacMenuSearch,
        ),
        const MenuFlyoutItem.separator(key: 'playback-display'),
        route('common.nowPlaying', '/now-playing'),
        MenuFlyoutItem(
          key: 'desktopLyrics',
          text: i18n.t('player.desktopLyrics'),
          checked: _settingsController.snapshot.desktopLyricsEnabled,
          onPressed: _toggleDesktopLyricsFromPlatform,
        ),
        MenuFlyoutItem(
          key: 'mini',
          text: i18n.t(_isMiniMode ? 'player.exitMiniMode' : 'player.miniMode'),
          onPressed: _isMiniMode ? _exitMiniMode : _enterMiniMode,
        ),
      ];
    }
    if (root == 'settings') {
      final aiEnabled =
          aiAgentRemoteController.pendingEnabled ??
          _settingsController.snapshot.aiAgentEnabled;
      return [
        route('common.settings', '/settings'),
        const MenuFlyoutItem.separator(key: 'settings-sections'),
        MenuFlyoutItem(
          key: 'account',
          text: i18n.t('account.title'),
          onPressedWithContext: (context) {
            _showMenuWorkspace();
            return showSmPlayerAccountDialog(context);
          },
        ),
        MenuFlyoutItem(
          key: 'ai-control',
          text: i18n.t('settings.aiAgentEnabled'),
          checked: aiEnabled,
          onPressedWithContext: (context) async {
            try {
              await aiAgentRemoteController.setEnabled(
                !(aiAgentRemoteController.pendingEnabled ??
                    _settingsController.snapshot.aiAgentEnabled),
              );
            } catch (error, stack) {
              SystemLog.error('AI control setting update failed', error, stack);
              if (context.mounted) {
                await showAppNotification(
                  context: context,
                  message: i18n.t('settings.aiAgentUpdateFailed'),
                );
              }
            }
          },
        ),
        route('share.title', '/settings#remote-playback'),
        const MenuFlyoutItem.separator(key: 'settings-data'),
        for (final action in SettingsDataAction.values)
          MenuFlyoutItem(
            key: action.name,
            text: i18n.t('settings.${action.name}'),
            onPressed: () {
              _openMacMenuLocation('/settings');
              _settingsController.pendingDataAction.value = action;
            },
          ),
      ];
    }
    final more = _shellPlayerMenuItems(
      context,
      ref,
      i18n,
      includeFavorites: true,
    );
    final controller = _mediaControlController;
    final state = controller.state;
    final hasSong = state.track.id != null;
    if (root == 'song') {
      final song = _resolvePlayerSong(
        state,
        ref.read(libraryContentDataProvider).valueOrNull,
      );
      return [
        if (song != null && song.source.deviceId == 'local')
          MenuFlyoutItem(
            key: 'share',
            text: i18n.t('player.shareSong'),
            onPressed:
                () => _MacMusicMenuBridge.channel.invokeMethod<void>(
                  'share',
                  song.path,
                ),
          ),
        if (song != null && song.source.deviceId != 'local')
          ...buildRemoteFileMenuItems(
            i18n,
            song.path,
            song.title,
          ).where((item) => item.key == 'remote-download-song'),
        for (final item in more)
          if (item.key == 'view')
            ...item.submenu
          else if ({
            'add-to',
            'preference',
            'player-favorite',
          }.contains(item.key))
            item,
      ];
    }
    final eq = ref.read(equalizerProvider);
    MenuFlyoutItem action(
      String key,
      String label,
      VoidCallback invoke, {
      bool disabled = false,
    }) => MenuFlyoutItem(
      key: key,
      text: i18n.t(label),
      disabled: disabled,
      onPressed: invoke,
    );
    return [
      action(
        'toggle',
        state.isPlaying ? 'player.pause' : 'player.play',
        _togglePlayerTransport,
      ),
      action('stop', 'player.stop', controller.onStop, disabled: !hasSong),
      action(
        'next',
        'player.next',
        _playNextFromCurrentQueue,
        disabled: !hasSong,
      ),
      action(
        'previous',
        'player.previous',
        _playPreviousFromCurrentQueue,
        disabled: !hasSong,
      ),
      const MenuFlyoutItem.separator(key: 'modes'),
      for (final item in more)
        if ({
          'quick-play',
          'random-play',
          'player-playback-mode',
        }.contains(item.key))
          item,
      MenuFlyoutItem(
        key: 'equalizer',
        text: i18n.t('eq.title'),
        submenu: [
          MenuFlyoutItem(
            key: 'open',
            text: '${i18n.t('common.open')}…',
            disabled: eq.dialogOpen,
            onPressedWithContext: (context) async {
              if (_isMiniMode) _exitMiniMode();
              await showEqualizer(context);
            },
          ),
          if (eq.loaded) ...[
            const MenuFlyoutItem.separator(key: 'presets'),
            ...equalizerPresetItems(eq, i18n, includeOff: true),
          ],
        ],
      ),
      const MenuFlyoutItem.separator(key: 'volume-actions'),
      action(
        'mute',
        state.isMuted ? 'player.unmute' : 'player.mute',
        controller.onToggleMute,
      ),
      const MenuFlyoutItem.separator(key: 'navigation'),
      action('current', 'nowPlaying.locateCurrent', () {
        if (_isMiniMode) _exitMiniMode();
        _enterImmersiveMode();
      }, disabled: !hasSong),
      action(
        'back',
        'sidebar.back',
        _goBack,
        disabled: !widget.canGoBack && _navigationHistory.length < 2,
      ),
    ];
  }

  List<MenuFlyoutItem> _macRecentItems(RecentPageData data, SmPlayerI18n i18n) {
    const limit = 10;
    MenuFlyoutItem group(String key, Iterable<MenuFlyoutItem> items) {
      final children = items.take(limit).toList();
      return MenuFlyoutItem(
        key: key,
        text: i18n.t(key),
        disabled: children.isEmpty,
        submenu: children,
      );
    }

    MenuFlyoutItem link(String title, String path) => MenuFlyoutItem(
      key: path,
      text: title,
      onPressed: () => _openMacMenuLocation(path),
    );
    MenuFlyoutItem track(LibrarySong song) => MenuFlyoutItem(
      key: 'track-${song.id}',
      text: song.title,
      onPressed: () => _playRecentSongFromPlatform(song.id),
    );
    final share = ref.read(musicShareProvider);
    final songs = data.songs.where(share.includes).toList();
    final added =
        songs.toList()..sort(
          (a, b) => recent
              .dateValue(b.dateAdded)
              .compareTo(recent.dateValue(a.dateAdded)),
        );
    final played = ref.read(recentSongsProvider).where(share.includes);
    final catalog =
        {
          for (final s in [
            ...data.recentQueueSongs,
            ...data.recentBrowseSongs,
            ...played,
            ...songs,
          ])
            if (share.includes(s)) s.id: s,
        }.values.toList();
    final collections = ref.read(recentPlayedCollectionsProvider).valueOrNull;
    final playlists = applyLibraryPlaylistOverridesToPlaylists(
      data.playlists,
      ref.read(libraryPlaylistOverridesProvider),
      ref.read(libraryDeletedPlaylistIdsProvider),
      ref.read(libraryPlaylistOrderProvider),
    );
    final queues = recent.buildRecentNowPlayingViews(
      data.recentNowPlaying,
      catalog,
    );
    final browses = recent.buildRecentBrowseViews(
      ref.read(recentBrowsesProvider).valueOrNull ?? data.recentBrowses,
      catalog,
      playlists,
      i18n,
    );
    return [
      link(i18n.t('search.viewAll'), '/recent'),
      const MenuFlyoutItem.separator(key: 'history'),
      group('recent.added', added.map(track)),
      group('recent.played', [
        group('common.songs', played.map(track)),
        group(
          'recent.artists',
          recent
              .buildRecentArtistViews(
                catalog,
                collections?.artists ?? data.recentArtists,
                i18n,
              )
              .map(
                (a) => link(
                  a.name,
                  Uri(
                    path: '/artists',
                    queryParameters: {'artist': a.name},
                  ).toString(),
                ),
              ),
        ),
        group(
          'recent.albums',
          recent
              .buildRecentAlbumViews(
                catalog,
                collections?.albums ?? data.recentAlbums,
                i18n,
              )
              .map(
                (a) => link(
                  a.name,
                  Uri(
                    path: '/albums',
                    queryParameters: {'album': a.name},
                  ).toString(),
                ),
              ),
        ),
        group(
          'recent.playlists',
          recent
              .buildRecentPlaylistViews(
                playlists,
                catalog,
                collections?.playlists ?? data.recentPlaylists,
              )
              .map((p) => link(p.playlist.name, '/playlists/${p.playlist.id}')),
        ),
        group(
          'common.nowPlaying',
          queues.map(
            (q) => link(
              q.songIds.length == 1
                  ? q.songs.first.title
                  : i18n.t('recent.nowPlayingQueueTitle', {
                    'title': q.songs.first.title,
                    'count': q.songIds.length,
                  }),
              '/recent/now-playing/${q.id}',
            ),
          ),
        ),
      ]),
      group(
        'recent.browsed',
        browses.map((v) {
          final id = v.entry.itemId;
          return switch (v.entry.type) {
            RecentBrowseType.song => MenuFlyoutItem(
              key: 'browse-${v.entry.id}',
              text: v.title,
              onPressed: () {
                _showMenuWorkspace();
                _playerDialogNotifier.value = (
                  song: v.song!,
                  mode: SongDialogMode.properties,
                );
              },
            ),
            RecentBrowseType.artist => link(
              v.title,
              Uri(
                path: '/artists',
                queryParameters: {'artist': id, 'origin': 'recentBrowse'},
              ).toString(),
            ),
            RecentBrowseType.album => link(
              v.title,
              Uri(
                path: '/albums',
                queryParameters: {'album': id, 'origin': 'recentBrowse'},
              ).toString(),
            ),
            RecentBrowseType.playlist => link(
              v.title,
              '/playlists/$id?origin=recentBrowse',
            ),
          };
        }),
      ),
      group(
        'recent.searches',
        (ref.read(recentSearchesProvider).valueOrNull ?? data.recentSearches)
            .map((s) => link(s.query, recent.routeForRecentSearch(s))),
      ),
    ];
  }
}
