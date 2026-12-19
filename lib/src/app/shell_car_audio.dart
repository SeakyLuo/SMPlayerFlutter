part of 'shell_page.dart';

class _CarAudioBridge {
  _CarAudioBridge(this.shell);

  final _SmPlayerShellPageState shell;
  static const _channel = MethodChannel('smplayer_flutter/car_audio');
  MediaControlController get _player => shell._mediaControlController;
  WidgetRef get _ref => shell.ref;

  Timer? _refresh;
  Record? _lastState;
  int _revision = 0;
  List<int> _playlist = const [];
  List<LibrarySong> _songs = const [];
  int _start = 0;
  int _end = 0;

  void attach() {
    _channel.setMethodCallHandler(_handle);
    _player.addListener(_sync);
    _ref.listenManual(nowPlayingQueueOverrideProvider, (_, _) => _changed());
    _ref.listenManual(libraryContentDataProvider, (_, data) {
      if (data.hasValue) _changed();
    });
    _ref.listenManual(selectedLibraryDataSourceProvider, (_, _) {
      _revision++;
      unawaited(_channel.invokeMethod<void>('sourceChanged'));
      _changed();
    });
    _ref.listenManual(libraryPlaylistOverridesProvider, (_, _) => _changed());
    _ref.listenManual(libraryDeletedPlaylistIdsProvider, (_, _) => _changed());
    _ref.listenManual(smPlayerI18nProvider, (_, _) => _changed());
    unawaited(_channel.invokeMethod<void>('ready'));
    _sync();
  }

  void dispose() {
    _refresh?.cancel();
    _player.removeListener(_sync);
    _channel.setMethodCallHandler(null);
    unawaited(_channel.invokeMethod<void>('dispose'));
  }

  void _changed() {
    _refresh?.cancel();
    _refresh = Timer(const Duration(milliseconds: 150), () {
      unawaited(_channel.invokeMethod<void>('changed'));
    });
  }

  void _sync() {
    final state = _player.state;
    final track = state.track;
    if (state.isProgressSeeking || (track.id == null && _lastState == null)) {
      return;
    }
    final index = state.selectedQueueIndex;
    final rate = state.isPlaying && !track.isLoading ? 1.0 : 0.0;
    final path = track.artworkUrl;
    final artwork =
        isRemoteMusicPath(path)
            ? activeMusicShareAccess!.cachedArtwork(path)?.path ?? ''
            : path;
    final signature = (
      track.id,
      index,
      track.title,
      track.artist,
      track.song?.album,
      artwork,
      state.durationSeconds,
      state.progressSeconds.floor(),
      rate,
    );
    if (_lastState == signature) return;
    if (index != null && _end > _start && (index < _start || index >= _end)) {
      _end = 0;
      _changed();
    }
    _lastState = track.id == null ? null : signature;
    unawaited(
      _channel.invokeMethod<void>('state', {
        'id': track.id,
        'index': index,
        'title': track.title,
        'artist': track.artist,
        'album': track.song?.album ?? '',
        'position': state.progressSeconds,
        'duration': state.durationSeconds,
        'rate': rate,
        'artwork': artwork,
      }),
    );
  }

  Future<Object?> _handle(MethodCall call) async {
    switch (call.method) {
      case 'play':
        shell._playFromCurrentQueue();
      case 'pause':
        shell._pauseCurrentPlayback();
      case 'toggle':
        shell._togglePlayPauseFromCurrentQueue();
      case 'next':
      case 'previous':
        await shell._playFromTransport(forward: call.method == 'next');
      case 'seek':
        _player.onSeek(call.arguments as double);
      case 'browse':
        return _browse((call.arguments['limit'] as int));
      case 'playlist':
        return _openPlaylist(call);
      case 'select':
        return _select(call);
      default:
        throw MissingPluginException();
    }
    return null;
  }

  Future<List<LibrarySong>> _load(List<int> ids) async {
    if (ids.isEmpty) return const [];
    return _ref
        .read(libraryRepositoryProvider)
        .resolveSongDetails(ids, refresh: false);
  }

  List<Map<String, Object>> _rows(
    List<int> ids,
    List<LibrarySong> songs,
    SmPlayerI18n i18n, {
    int offset = 0,
    int? revision,
  }) {
    final tracks = {
      for (final song in songs) song.id: mediaControlTrackForSong(song, i18n),
    };
    return [
      for (final (index, id) in ids.indexed)
        if (tracks[id] case final track?)
          {
            'id': id,
            'index': offset + index,
            'title': track.title,
            'artist': track.artist,
            if (revision != null) 'revision': revision,
          },
    ];
  }

  Future<Map<String, Object>?> _browse(int limit) async {
    final source = _ref.read(selectedLibraryDataSourceProvider);
    final device = source.source.deviceId;
    final (snapshot, i18n) =
        await (
          _ref.read(libraryContentDataProvider.future),
          _ref.read(smPlayerI18nProvider.future),
        ).wait;
    if (!shell.mounted ||
        source != _ref.read(selectedLibraryDataSourceProvider)) {
      return null;
    }
    final ids = shell._playbackSongIds(snapshot);
    final current = shell._currentQueueIndex(snapshot, ids);
    final start =
        (current - limit ~/ 3).clamp(0, max(0, ids.length - limit)).toInt();
    final visible = ids.skip(start).take(limit).toList();
    final (songs, lists) =
        await (
          _load(visible).onError((error, stack) {
            SystemLog.error('CarPlay queue failed', error!, stack);
            return [];
          }),
          source
              .query(
                LibraryDataQuery(
                  LibraryQueryKind.playlistIndex,
                  source: device,
                ),
              )
              .then(
                (page) =>
                    page.playlists
                        .where((p) => !p.isBuiltIn)
                        .take(limit - 1)
                        .toList(),
              )
              .onError((error, stack) {
                SystemLog.error('CarPlay playlist index failed', error!, stack);
                return [];
              }),
        ).wait;
    if (!shell.mounted ||
        source != _ref.read(selectedLibraryDataSourceProvider)) {
      return null;
    }
    _start = start;
    _end = start + visible.length;
    return {
      'queueTitle': i18n.t('common.nowPlaying'),
      'listsTitle': i18n.t('common.playlists'),
      'emptyQueue': i18n.t('car.emptyQueue'),
      'empty': i18n.t('car.emptyPlaylist'),
      'songs': _rows(visible, songs, i18n, offset: start),
      'lists': [
        {
          'name': i18n.t('common.myFavorites'),
          'source': device,
          'favorites': true,
        },
        for (final list in lists)
          {'name': list.name, 'source': device, 'playlistId': list.id},
      ],
    };
  }

  Future<Object?> _openPlaylist(MethodCall call) async {
    final source = _ref.read(selectedLibraryDataSourceProvider);
    if (source.source.deviceId != (call.arguments['source'] as String?)) {
      return null;
    }
    final revision = ++_revision;
    final favorites = (call.arguments['favorites'] as bool?) == true;
    final ids = await source.resolveSongIds(
      LibraryDataQuery(
        favorites ? LibraryQueryKind.favorites : LibraryQueryKind.playlists,
        source: source.source.deviceId,
        playlistId: (call.arguments['playlistId'] as int?),
        usePlaylistOrder: !favorites,
      ),
    );
    if (!shell.mounted || revision != _revision) return null;
    final visible = ids.take((call.arguments['limit'] as int)).toList();
    final songs = await _load(visible);
    if (!shell.mounted || revision != _revision) return null;
    _playlist = ids;
    _songs = songs;
    return _rows(
      visible,
      songs,
      shell.context.smPlayerI18n,
      revision: revision,
    );
  }

  Future<bool> _select(MethodCall call) async {
    final snapshot = await _ref.read(libraryContentDataProvider.future);
    if (!shell.mounted) return false;
    final index = (call.arguments['index'] as int);
    final id = (call.arguments['id'] as int);
    final revision = (call.arguments['revision'] as int?);
    if (revision == null) {
      final ids = shell._playbackSongIds(snapshot);
      if (index >= ids.length || ids[index] != id) {
        _changed();
        return false;
      }
      Future<void>? resolving;
      shell._playQueueIndex(
        snapshot,
        ids,
        index,
        onResolving: (task) => resolving = task,
      );
      await resolving;
    } else {
      if (revision != _revision) return false;
      await replaceNowPlayingQueueAndPlayIndexFromSongs(
        ref: _ref,
        songs: _songs,
        persistedSongIds: snapshot.nowPlaying.songIds,
        i18n: shell.context.smPlayerI18n,
        songIds: _playlist,
        queueIndex: index,
        mediaController: _player,
        showQueueUpdatedNotification: false,
      );
    }
    return shell.mounted && _player.state.track.id == id;
  }
}
