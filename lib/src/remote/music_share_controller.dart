import 'music_share_song_requests.dart';
import '../library/data/library_history_changes.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;
import 'package:device_info_plus/device_info_plus.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../library/data/library_models.dart';
import '../library/data/library_queries.dart';
import '../library/data/library_repository.dart';
import '../library/data/library_snapshot_service.dart';
import '../platform/system_log.dart';
import '../platform/device_display_name.dart';
import 'music_share_access.dart';
import 'ai_agent_remote_controller.dart';
import 'music_share_artwork_cache.dart';
import 'music_share_audio_cache.dart';
import 'music_share_catalog.dart';
import 'music_share_identity.dart';
import 'music_share_models.dart';
import 'nas_music_client.dart';
import 'remote_directory_refresh.dart';
import 'music_share_server.dart';
import 'music_share_host.dart';
import 'music_share_background_host.dart';
import 'music_share_background_platform.dart';
import 'music_share_connection_store.dart';
import 'music_share_playlist_client.dart';
import 'music_share_relay_clients.dart';

import '../library/data/library_text.dart' show LibraryIndex;

part 'music_share_controller_authorization.dart';
part 'music_share_controller_host.dart';
part 'music_share_controller_connections.dart';
part 'music_share_controller_events.dart';
part 'music_share_controller_page_data.dart';
part 'music_share_controller_initialization.dart';
part 'music_share_controller_reading.dart';
part 'music_share_controller_editing.dart';
part 'music_share_controller_storage.dart';
part 'music_share_controller_nas.dart';
part 'music_share_controller_proxy.dart';
part 'music_share_controller_prefetch.dart';

class MusicShareController extends ChangeNotifier
    with _MusicShareAuthorization
    implements MusicShareAccess {
  MusicShareController(
    this.repository,
    this.onCatalogChanged, {
    required this.loadLibrary,
    required this.onPlaylistsChanged,
    required this.onHostDataChanged,
    required this.onScopedPeerChange,
  }) {
    ready = _load();
    initialConnection = ready.then((_) => checkConnections()).whenComplete(() {
      _initialConnectionDone = true;
      _notify();
    });
    startup = ready.then((_) async {
      busy = true;
      try {
        if (sharing || backgroundSharing) await _startSharingHost();
      } catch (error, stack) {
        hostFailure = (error: error, stack: stack);
        SystemLog.error('Music sharing host startup failed', error, stack);
      } finally {
        busy = false;
        _notify();
      }
    });
  }

  final LibraryRepository repository;
  final _songRequests = <String, MusicShareSongRequests>{};
  @override
  MusicShareSongRequests songRequests(String device) =>
      _songRequests.putIfAbsent(device, MusicShareSongRequests.new);

  final void Function(String source) onCatalogChanged;
  final Future<LibraryContentData> Function() loadLibrary;
  final void Function(List<LibraryPlaylist>) onPlaylistsChanged;
  final void Function(List<String>) onHostDataChanged;
  final Future<void> Function(String, Set<int>, bool) onScopedPeerChange;
  late final Future<void> ready;
  late final Future<void> initialConnection;
  late final Future<void> startup;
  late MusicShareIdentity identity;
  @override
  late MusicShareHost server;
  late String databasePath;
  final peers = <MusicPeer>[];
  late final MusicDeviceType localMusicDeviceType;
  final discovered = <DiscoveredMusicHost>[];
  final grants = <String, String>{};
  final grantIdentities = <String, String>{};
  final mobileGrants = <String>{};
  @override
  final writeGrants = <String>{};
  @override
  final permissionChanges = <String>{};
  var name = Platform.localHostname;
  @override
  var selectedSource = 'local';
  var sharing = false;
  var backgroundSharing = false;
  ({Object error, StackTrace stack})? hostFailure;
  ({int revision, String name})? incomingConnection;
  var autoConnect = true;
  var updatingAutoConnect = false;
  var updatingBackgroundSharing = false;
  var _backgroundUpdateRevision = 0;
  bool? sharingTarget;
  var _sharingUpdateRevision = 0;
  String? lastConnectedPeerId;
  var port = musicSharePort;
  var busy = false;
  var initialized = false;
  var _initialConnectionDone = false;
  var _disposed = false;
  Future<void>? _shutdownFuture;
  Future<void> _savePending = Future.value();
  Future<void> _hostMutations = Future.value();
  Timer? _connectionTimer;
  Future<void>? _connectionCheck;
  final _events = <String, _MusicShareEventConnection>{};
  final _editingRequests = <(String, String, String)>{};
  final _peerTransports = <MusicShareTransport, MusicPeer>{};
  final _peerSyncs = <String, Future<void>>{};
  final _pendingPlaylistPeers = <String>{};
  final _pendingCatalogPeers = <String>{};
  final _pendingPageChanges = <String, _PeerPageChanges>{};
  final _peerDataEpochs = <String, int>{};
  Timer? _localChangeTimer;
  final _localChanges = <String>{};
  final _remoteDataChanges = StreamController<String>.broadcast();
  @override
  Stream<String> get remoteDataChanges => _remoteDataChanges.stream;
  final _connectionFailures = <String, String>{};
  final _heartbeatFailures = <String, int>{};
  final _requestRecoveryPeers = <String>{};
  final _heartbeatSilence = <String, Stopwatch>{};
  HttpServer? _proxy;
  final _proxySecret = newShareSecret();
  final _ahead = _AudioLookahead();
  final audioCache = MusicShareAudioCache();
  final _proxyTransports = <MusicShareTransport>{};
  final _nasLibraries = <MusicPeer, Future<_NasLibrary>>{};
  final _nasStreams = <NasMusicClient, MusicPeer>{};
  late final _artworkCache = MusicShareArtworkCache(
    Directory(p.join(p.dirname(databasePath), 'remote-artwork')),
    onNetworkError: _requestConnectionRecovery,
  );

  late final MusicSharePlaylistClient _playlistClient =
      MusicSharePlaylistClient(
        repository,
        () {
          onPlaylistsChanged(_playlistClient.playlists);
          _notify();
        },
        _notify,
        onNetworkError: _requestConnectionRecovery,
        isCurrent: (peer) => !_disposed && peers.contains(peer),
      );
  bool get selectedPlaylistsLoading =>
      !_initialConnectionDone || _peerSyncs.containsKey(selectedSource);
  List<LibraryPlaylist> get selectedPlaylists =>
      _playlistClient.forDevice(selectedSource);

  @override
  Future<Map<String, dynamic>> directoryOperation(
    String device,
    String path,
    String operation, {
    String? name,
    Map<String, dynamic> values = const {},
  }) =>
      _directoryOperation(device, path, operation, name: name, values: values);
  @override
  Future<Map<String, dynamic>> storageDirectoryIndex(String device) =>
      isNasMusicSource(device)
          ? _nasDirectoryIndex(device)
          : _storageDirectoryIndex(device);
  @override
  Future<Map<String, dynamic>> refreshStorageDirectory(
    String device,
    String path,
    LocalFolderScanCancellation cancellation,
    void Function(LocalFolderRefreshProgress) onProgress,
  ) => _refreshStorageDirectory(device, path, cancellation, onProgress);
  @override
  Future<List<HiddenStorageItem>> hiddenStorageItems(String device) =>
      _hiddenStorageItems(device);
  @override
  Future<void> resumeHiddenStorage(String device, HiddenStorageItem item) =>
      _resumeHiddenStorage(device, item);

  @override
  List<LibraryPlaylist> get remotePlaylists => _playlistClient.playlists;

  @override
  Future<List<LibraryPlaylist>> readPlaylists(String device) async {
    await ready;
    if (isNasMusicSource(device)) return const [];
    if (!_playlistClient.isFresh(device)) await readPlaylistData(device);
    return _playlistClient.forDevice(device);
  }

  @override
  Future<Map<String, dynamic>> historyRequest(
    String device,
    String operation,
    Map<String, dynamic> values,
  ) => _historyRequest(device, operation, values);

  @override
  Future<LibraryContentData> queryLibraryData(
    String device,
    LibraryDataQuery query, {
    Map<int, String>? references,
  }) => songRequests(
    device,
  ).page(query, () => _queryLibraryData(device, query, references: references));

  @override
  Future<LibraryLyricsSearchPage> searchLyrics(
    String device,
    String query,
    String folderPath, {
    int offset = 0,
    MusicLibrarySortCriterion? order,
  }) => _searchLyrics(device, query, folderPath, offset: offset, order: order);

  Future<void> notifyLibraryAccess(String device) async {
    final changes = _pendingPageChanges.remove(device);
    if (changes == null) return;
    // One notification invalidates every affected query once. Pending playlist
    // or song reads must not invalidate unrelated pages again on every visit.
    if (changes.catalog) {
      onCatalogChanged(device);
    } else {
      try {
        await onScopedPeerChange(device, changes.songIds, changes.playlists);
      } catch (_) {
        if (!_disposed && peers.any((peer) => peer.id == device)) {
          _pendingPageChanges
              .putIfAbsent(device, _PeerPageChanges.new)
              .add(
                catalog: false,
                songIds: changes.songIds,
                playlists: changes.playlists,
              );
        }
        rethrow;
      }
    }
  }

  @override
  Future<Map<String, dynamic>> randomPlayRequest(
    String device,
    Map<String, String> parameters,
  ) async {
    final peer = peerFor(remoteMusicPath(device, 0));
    final transport = MusicShareTransport(
      peer.address,
      fingerprint: peer.fingerprint,
      token: peer.token,
      onNetworkError:
          (error, stack) => _requestConnectionRecovery(peer, error, stack),
    );
    _peerTransports[transport] = peer;
    try {
      final selection = parameters['kind'] == 'selection';
      final result = await transport.json(
        selection
            ? '/random-play'
            : Uri(path: '/random-play', queryParameters: parameters).toString(),
        method: selection ? 'POST' : 'GET',
        body: selection ? parameters : null,
      );
      if (_disposed || !peers.contains(peer))
        throw const MusicShareException('share.deviceForgotten');
      return result;
    } finally {
      _peerTransports.remove(transport);
      transport.close();
    }
  }

  @override
  Future<ArtistSplitAnalysisResult> analyzeArtists(
    String device, {
    void Function(double)? onProgress,
  }) => _analyzeArtists(device, onProgress: onProgress);

  @override
  Future<List<int>> resolveSongIds(
    String device,
    LibraryDataQuery query, {
    Map<int, String>? references,
  }) => songRequests(
    device,
  ).select(query, () => _resolveSongIds(device, query, references: references));

  @override
  Future<List<int>> readRandomSelectionIds(
    String device,
    Map<String, String> parameters,
  ) async {
    final result = await randomPlayRequest(device, parameters);
    return repository.cacheRemoteSongReferences(
      device,
      (result['ids'] as List).cast<int>(),
    );
  }

  @override
  Future<LibraryPlaylist?> playlistOperation(
    String device,
    String operation, {
    int? playlistId,
    String? name,
    List<int> songIds = const [],
    List<int> playlistIds = const [],
    LibraryPlaylist? restore,
    PlaylistSortCriterion? criterion,
  }) async {
    final peer = peerFor(remoteMusicPath(device, 0));
    final result = await _playlistClient.operate(
      peer,
      operation,
      playlistId: playlistId,
      name: name,
      songIds: songIds,
      playlistIds: playlistIds,
      restore: restore,
      criterion: criterion,
    );
    _invalidatePeerData(peer, catalog: false);
    return result;
  }

  @override
  void localDataChanged(String scope) => _localDataChanged(scope);

  @override
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> save() => _saveConnections();

  @override
  Future<void> syncSharingConfiguration() =>
      _runHostMutation(_syncSharingConfiguration);

  @override
  Future<T> withSharingSuspended<T>(Future<T> Function() operation) =>
      _runHostMutation(() => _withSharingSuspended(operation));

  @override
  Future<void> _persistHostSettings() async {
    if (server is MusicShareServer)
      await MusicShareConnectionStore.writeHost(_hostConfiguration);
  }

  @override
  Future<T> _runHostMutation<T>(Future<T> Function() action) {
    final operation = _hostMutations.then((_) => action());
    _hostMutations = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return operation;
  }

  Future<void> setSharing(bool enabled) => _updateSharing(enabled);
  Future<void> setBackgroundSharing(bool enabled) =>
      _updateBackgroundSharing(enabled);
  Future<void> setHostName(String value) =>
      _runHostMutation(() => _setHostName(value));
  Future<void> setPort(int value) => _runHostMutation(() => _setPort(value));

  Future<void> setAutoConnect(bool enabled) async {
    final previous = autoConnect;
    autoConnect = enabled;
    updatingAutoConnect = true;
    _notify();
    try {
      await save();
    } catch (_) {
      autoConnect = previous;
      rethrow;
    } finally {
      updatingAutoConnect = false;
      _notify();
    }
    if (enabled) unawaited(checkConnections());
  }

  Future<void> selectSource(String source) async {
    await ready;
    final peer = peers.where((peer) => peer.id == source).firstOrNull;
    if (peer != null) lastConnectedPeerId = peer.id;
    final previous = selectedSource;
    selectedSource = source;
    try {
      await save();
    } catch (_) {
      selectedSource = previous;
      rethrow;
    }
    _notify();
  }

  bool includes(LibrarySong song) {
    if (selectedSource == 'local') return !isRemoteMusicPath(song.path);
    return isRemoteMusicPath(song.path) &&
        Uri.parse(song.path).host == selectedSource;
  }

  @override
  bool isOnline(String path) => peers.any(
    (peer) =>
        peer.id == Uri.parse(path).host &&
        peer.status == MusicPeerStatus.online,
  );

  @override
  bool hasCachedAudio(String path) => _hasCachedAudio(path);

  @override
  bool canWrite(String path) => peers.any(
    (peer) =>
        peer.id == Uri.parse(path).host &&
        peer.canWrite &&
        peer.status != MusicPeerStatus.unauthorized,
  );

  Future<void> forget(MusicPeer peer) async {
    _releaseNasPeer(peer);
    _peerSyncs.remove(peer.id);
    for (final transport
        in _peerTransports.entries
            .where((entry) => identical(entry.value, peer))
            .map((entry) => entry.key)
            .toList()) {
      transport.close();
    }
    _pendingPlaylistPeers.remove(peer.id);
    _pendingCatalogPeers.remove(peer.id);
    _pendingPageChanges.remove(peer.id);
    _songRequests.remove(peer.id)?.invalidate();
    _peerDataEpochs.remove(peer.id);
    _disconnectEvents(peer.id);
    _requestRecoveryPeers.remove(peer.id);
    _heartbeatSilence.remove(peer.id);
    _heartbeatFailures.remove(peer.id);
    _connectionFailures.remove(peer.id);
    final artworkStopped = _artworkCache.disconnect(peer.id);
    peers.remove(peer);
    _playlistClient.forget(peer.id);
    repository.forgetRemotePreferences(peer.id);
    if (lastConnectedPeerId == peer.id) lastConnectedPeerId = null;
    for (final transport
        in _proxyTransports
            .where((item) => item.address == peer.address)
            .toList()) {
      transport.close();
    }
    if (selectedSource == peer.id) selectedSource = 'local';
    await Future.wait([
      artworkStopped,
      LibrarySnapshotService.waitForPendingOperations(),
    ]);
    await save();
    _notify();
  }

  Future<void> discover() async {
    await ready;
    final scanResults = <DiscoveredMusicHost>[];
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.broadcastEnabled = true;
    var peerChanged = false;
    final subscription = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket.receive();
      if (datagram == null || datagram.data.length > 2048) return;
      try {
        final json =
            jsonDecode(utf8.decode(datagram.data)) as Map<String, dynamic>;
        if (json['protocol'] != 'smplayer-music-v1' ||
            json['id'] == identity.id) {
          return;
        }
        final id = json['id'] as String;
        final address = 'https://${datagram.address.address}:${json['port']}';
        final peer = peers.where((peer) => peer.id == id).firstOrNull;
        if (peer != null &&
            peer.address != address &&
            Uri.parse(peer.address).scheme != musicShareRelayScheme) {
          // Discovery is only an address hint. TLS still checks the paired key.
          SystemLog.info(
            'Remote device address changed: device=${peer.name}; '
            'from=${peer.address}; to=$address',
          );
          peer.address = address;
          peerChanged = true;
        }
        final deviceType = MusicDeviceType.fromJson(json);
        if (peer != null &&
            json.containsKey('deviceType') &&
            peer.deviceType != deviceType) {
          peer.deviceType = deviceType;
          peerChanged = true;
        }
        if (scanResults.any((host) => host.id == id)) return;
        scanResults.add(
          DiscoveredMusicHost(
            id,
            json['name'] as String,
            address,
            deviceType: deviceType,
          ),
        );
      } on FormatException {
        return;
      } on TypeError {
        return;
      }
    });
    try {
      socket.send(
        utf8.encode('SMPLAYER_DISCOVER_V1'),
        InternetAddress('255.255.255.255'),
        musicDiscoveryPort,
      );
      await Future<void>.delayed(const Duration(seconds: 3));
    } finally {
      await subscription.cancel();
      socket.close();
    }
    discovered
      ..clear()
      ..addAll(scanResults);
    _notify();
    if (peerChanged) await save();
  }

  Future<MusicPeer> finishPairing(
    MusicShareTransport transport,
    String secret,
    Map<String, dynamic> host,
    bool Function() canceled,
  ) async {
    final deadline = DateTime.now().add(const Duration(minutes: 2));
    while (!canceled() && DateTime.now().isBefore(deadline)) {
      final state = await transport.json(
        '/pair/status',
        method: 'POST',
        body: {'secret': secret},
      );
      if (canceled()) throw const MusicShareException('share.pairingEnded');
      if (state['state'] == 'approved') {
        final peer = MusicPeer(
          id: host['id'] as String,
          name: host['name'] as String,
          deviceType: MusicDeviceType.fromJson(host),
          address: transport.address,
          fingerprint: transport.observedFingerprint!,
          token: state['token'] as String,
        );
        peers.removeWhere((item) => item.id == peer.id);
        peers.add(peer);
        await save();
        await syncPeer(peer, rememberConnection: true);
        await selectSource(peer.id);
        return peer;
      }
      if (state['state'] != 'pending') {
        throw const MusicShareException('share.pairingEnded');
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    throw const MusicShareException('share.pairingEnded');
  }

  MusicPeer peerFor(String path) {
    final id = Uri.parse(path).host;
    final peer = peers.where((peer) => peer.id == id).firstOrNull;
    if (peer == null || peer.status == MusicPeerStatus.unauthorized) {
      throw const MusicShareException('share.authorizationRequired');
    }
    return peer;
  }

  @override
  Future<Uri> audioUri(String path) async {
    await ready;
    final peer = peerFor(path);
    _proxy ??= await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      ..listen((request) => unawaited(_serveProxy(request)));
    final song = Uri.parse(path).pathSegments.single;
    return Uri.parse(
      'http://127.0.0.1:${_proxy!.port}/$_proxySecret/${peer.id}/$song',
    );
  }

  @override
  File? cachedArtwork(String path) =>
      initialized ? _artworkCache.cached(path) : null;

  @override
  Future<File?> artwork(String path) async {
    await ready;
    final peer = peerFor(path);
    return _artworkCache.load(
      path,
      peer,
      open: peer.nas == null ? null : () => _openNasCover(peer, path),
    );
  }

  @override
  Future<Map<String, dynamic>> songRequest(
    String path,
    String resource, {
    String method = 'GET',
    Object? body,
  }) async {
    final result = await _editRequest(
      path,
      '/songs/${Uri.parse(path).pathSegments.single}/$resource',
      method: method,
      body: body,
    );
    return result;
  }

  @override
  Future<Map<String, dynamic>> songsRequest(
    List<String> paths,
    String resource, {
    String method = 'GET',
    Object? body,
  }) async {
    final device = Uri.parse(paths.first).host;
    if (paths.any((path) => Uri.parse(path).host != device)) {
      throw const MusicShareException('share.sameDeviceSongs');
    }
    final ids =
        paths
            .map((path) => int.parse(Uri.parse(path).pathSegments.single))
            .toList();
    final payload = {'ids': ids, 'method': method, 'data': body};
    final endpoint = '/songs/$resource';
    final result =
        method == 'GET'
            ? await _libraryReadRequest(device, endpoint, body: payload)
            : await _editRequest(
              paths.first,
              endpoint,
              method: 'POST',
              body: payload,
            );
    return result;
  }

  @override
  Future<Map<String, dynamic>> preferenceRequest(
    String device,
    String operation,
    Map<String, dynamic> values,
  ) async {
    final read = operation == 'get' || operation == 'level';
    final uri = Uri(
      path: '/preferences',
      queryParameters:
          read
              ? {
                'operation': operation,
                for (final e in values.entries) e.key: e.value.toString(),
              }
              : null,
    );
    final result = await _editRequest(
      remoteMusicPath(device, 0),
      uri.toString(),
      method: read ? 'GET' : 'POST',
      body: read ? null : {'operation': operation, ...values},
    );
    return result;
  }

  @override
  Future<Map<String, dynamic>> fileRequest(
    String path,
    String operation,
    Map<String, dynamic> values,
  ) async {
    final id = Uri.parse(path).pathSegments.single;
    final read = operation == 'info';
    final result = await _editRequest(
      path,
      read ? '/files?operation=info&song=$id' : '/files',
      method: read ? 'GET' : 'POST',
      body: read ? null : {'operation': operation, 'song': id, ...values},
    );
    if (result['error'] case final String key) throw MusicShareException(key);
    if (!read) {
      await applyDirectoryChanges(Uri.parse(path).host, result);
    }
    return result;
  }

  @override
  Future<LyricsSnapshot> lyrics(String path) async {
    await ready;
    final peer = peerFor(path);
    if (peer.nas != null) {
      return const LyricsSnapshot(
        source: LyricsSource.none,
        isSynced: false,
        rawText: '',
        lines: [],
      );
    }
    final remoteId = Uri.parse(path).pathSegments.single;
    final transport = MusicShareTransport(
      peer.address,
      fingerprint: peer.fingerprint,
      token: peer.token,
      onNetworkError:
          (error, stack) => _requestConnectionRecovery(peer, error, stack),
    );
    try {
      final json = await transport.json('/songs/$remoteId/lyrics');
      return LyricsSnapshot(
        source: LyricsSource.lrcFile,
        isSynced: json['isSynced'] as bool,
        rawText: json['rawText'] as String,
        lines: [
          for (final item in json['lines'] as List)
            LyricsLine(
              id: item['id'] as int,
              timestampMs: item['time'] as int?,
              text: item['text'] as String,
            ),
        ],
      );
    } finally {
      transport.close();
    }
  }

  Future<void> shutdown() => _shutdownFuture ??= _shutdown();

  Future<void> _shutdown() async {
    pauseAudioPrefetch();
    _disposed = true;
    // Startup may already have failed; shutdown must still release resources.
    await startup.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    _connectionTimer?.cancel();
    _localChangeTimer?.cancel();
    for (final device in _events.keys.toList()) {
      _disconnectEvents(device);
    }
    await _remoteDataChanges.close();
    if (initialized) _artworkCache.dispose();
    for (final transport in _proxyTransports) {
      transport.close();
    }
    for (final client in _nasStreams.keys) {
      client.close();
    }
    await aiAgentRemoteController.detach();
    await Future.wait([
      if (_proxy != null) _proxy!.close(force: true),
      if (initialized) server.disconnect(),
    ]);
  }

  @override
  void dispose() {
    unawaited(shutdown());
    super.dispose();
  }
}
