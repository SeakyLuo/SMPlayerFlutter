part of 'music_share_controller.dart';

const _heartbeatFailureLimit = 3;
const _heartbeatOfflineGrace = Duration(minutes: 2);
const _heartbeatRecoveryInterval = Duration(seconds: 3);
const _heartbeatRegularInterval = Duration(seconds: 30);
const _heartbeatOfflineInterval = Duration(seconds: 10);

extension MusicShareConnections on MusicShareController {
  Future<void> checkConnections() {
    if (_disposed) return Future.value();
    return _connectionCheck ??= _checkConnections().whenComplete(() {
      _connectionCheck = null;
      if (!_disposed) _scheduleConnectionCheck();
    });
  }

  Future<void> _checkConnections() async {
    _connectionTimer?.cancel();
    final targets =
        peers
            .where(
              (peer) =>
                  peer.status == MusicPeerStatus.online &&
                      !_events.containsKey(peer.id) ||
                  (autoConnect &&
                      (peer.id == lastConnectedPeerId ||
                          peer.id == selectedSource) &&
                      peer.status != MusicPeerStatus.unauthorized &&
                      !_events.containsKey(peer.id)),
            )
            .toList();
    final failed = <MusicPeer>[];
    await Future.wait(
      targets.map((peer) async {
        try {
          await syncPeer(peer, heartbeat: true);
        } catch (_) {
          if (peer.status != MusicPeerStatus.unauthorized &&
              (_heartbeatFailures[peer.id] ?? 0) > 0) {
            failed.add(peer);
          }
          // Background checks update connection state; user actions show a toast.
        }
      }),
    );
    if (failed.isEmpty) return;
    final addresses = {for (final peer in failed) peer.id: peer.address};
    try {
      await discover();
    } on SocketException catch (error, stack) {
      SystemLog.error(
        'Remote discovery failed during reconnection',
        error,
        stack,
      );
    }
    await Future.wait(
      failed.map((peer) async {
        if (peer.address != addresses[peer.id]) {
          try {
            await syncPeer(peer);
            return;
          } catch (_) {
            // A discovery reply does not guarantee the host is reachable.
          }
        }
        if (peer.status != MusicPeerStatus.unauthorized &&
            Uri.parse(peer.address).scheme != musicShareRelayScheme &&
            activeMusicShareRelayClients?.signedIn == true) {
          await _tryRelayAfterLocalFailure(peer);
        }
      }),
    );
  }

  Future<void> _tryRelayAfterLocalFailure(MusicPeer peer) async {
    final relay = Uri(scheme: musicShareRelayScheme, host: peer.id).toString();
    final previousAddress = peer.address;
    final transport = MusicShareTransport(
      relay,
      fingerprint: peer.fingerprint,
      token: peer.token,
    );
    try {
      await transport.json('/status');
    } catch (_) {
      return;
    } finally {
      transport.close();
    }
    if (_disposed ||
        !peers.contains(peer) ||
        peer.address != previousAddress ||
        peer.status == MusicPeerStatus.unauthorized) {
      return;
    }
    peer.address = relay;
    try {
      await save();
      await syncPeer(peer);
    } catch (error, stack) {
      SystemLog.error('Remote relay recovery failed', error, stack);
    }
  }

  Future<void> reconnectAfterNetworkChange() async {
    await ready;
    if (_disposed) return;
    for (final peer in peers) {
      if (peer.status != MusicPeerStatus.unauthorized &&
          (peer.id == selectedSource || peer.id == lastConnectedPeerId)) {
        _disconnectEvents(peer.id);
        _requestRecoveryPeers.add(peer.id);
        _heartbeatSilence.putIfAbsent(peer.id, () => Stopwatch()..start());
      }
    }
    await checkConnections();
  }

  void recoverRemoteRequest(MusicPeer peer, Object error, StackTrace stack) =>
      _requestConnectionRecovery(peer, error, stack);

  void _requestConnectionRecovery(
    MusicPeer peer,
    Object error,
    StackTrace stack,
  ) {
    if (_disposed ||
        _connectionCheck != null ||
        !isMusicShareNetworkFailure(error) ||
        peer.status == MusicPeerStatus.unauthorized ||
        !peers.contains(peer)) {
      return;
    }
    if (peer.status == MusicPeerStatus.offline &&
        !(autoConnect && peer.id == lastConnectedPeerId)) {
      return;
    }
    if (!_requestRecoveryPeers.add(peer.id)) return;
    _disconnectEvents(peer.id);
    _heartbeatSilence.putIfAbsent(peer.id, () => Stopwatch()..start());
    SystemLog.error(
      'Remote operation failed; checking connection immediately: '
      'device=${peer.name}; address=${peer.address}',
      error,
      stack,
    );
    _connectionTimer?.cancel();
    _connectionTimer = Timer(
      Duration.zero,
      () => unawaited(checkConnections()),
    );
  }

  void _scheduleConnectionCheck() {
    final needsConnection = peers.any(
      (peer) =>
          !_events.containsKey(peer.id) &&
          (peer.status == MusicPeerStatus.online ||
              autoConnect &&
                  peer.id == lastConnectedPeerId &&
                  peer.status != MusicPeerStatus.unauthorized),
    );
    if (!needsConnection) return;
    final recovering = peers.any(
      (peer) =>
          peer.status != MusicPeerStatus.unauthorized &&
          (peer.status == MusicPeerStatus.online ||
              autoConnect && peer.id == lastConnectedPeerId) &&
          ((_heartbeatFailures[peer.id] ?? 0) > 0 ||
              _requestRecoveryPeers.contains(peer.id)) &&
          _heartbeatSilence[peer.id]!.elapsed < _heartbeatOfflineGrace,
    );
    final offlineReconnect =
        autoConnect &&
        peers.any(
          (peer) =>
              peer.id == lastConnectedPeerId &&
              peer.status == MusicPeerStatus.offline,
        );
    _connectionTimer = Timer(
      recovering
          ? _heartbeatRecoveryInterval
          : offlineReconnect
          ? _heartbeatOfflineInterval
          : _heartbeatRegularInterval,
      () => unawaited(checkConnections()),
    );
  }

  Future<void> syncPeer(
    MusicPeer peer, {
    bool heartbeat = false,
    bool rememberConnection = false,
  }) async {
    final pending = _peerSyncs[peer.id];
    if (pending != null) {
      await pending;
      if (_disposed || !peers.contains(peer)) return;
      if (rememberConnection) {
        lastConnectedPeerId = peer.id;
        await save();
      }
      return;
    }
    final operation = _syncPeer(
      peer,
      heartbeat: heartbeat,
      rememberConnection: rememberConnection,
    );
    _peerSyncs[peer.id] = operation;
    try {
      await operation;
    } finally {
      if (identical(_peerSyncs[peer.id], operation)) _peerSyncs.remove(peer.id);
      if (!_disposed &&
          peers.contains(peer) &&
          !_playlistClient.hasLoaded(peer.id)) {
        _notify();
      }
    }
  }

  Future<void> _syncPeer(
    MusicPeer peer, {
    required bool heartbeat,
    required bool rememberConnection,
  }) async {
    if (peer.nas != null) {
      await _syncNas(peer, heartbeat: heartbeat, remember: rememberConnection);
      return;
    }
    final transport = MusicShareTransport(
      peer.address,
      fingerprint: peer.fingerprint,
      token: peer.token,
    );
    _peerTransports[transport] = peer;
    final previous = peer.status;
    final elapsed = Stopwatch()..start();
    var stage = 'status';
    var notifiedStatus = peer.status;
    var reachable = false;
    try {
      final status = await transport.json(
        Uri(path: '/status', queryParameters: {'clientName': name}).toString(),
      );
      peer.supportsPlaylists = status['playlistSupport'] == true;
      final canWrite = status['canWrite'] == true;
      if (peer.canWrite != canWrite) {
        peer.canWrite = canWrite;
        _notify();
      }
      final revision = status['revision'] as String;
      if (peer.catalogRevision != revision) {
        _invalidatePeerData(peer);
        peer.catalogRevision = revision;
      }
      final recovering = _requestRecoveryPeers.contains(peer.id);
      if (_disposed || !peers.contains(peer)) return;
      reachable = true;
      _requestRecoveryPeers.remove(peer.id);
      _heartbeatSilence[peer.id] = Stopwatch()..start();
      final failedHeartbeats = _heartbeatFailures.remove(peer.id) ?? 0;
      if (failedHeartbeats > 0) {
        SystemLog.info(
          'Remote heartbeat recovered: device=${peer.name}; '
          'address=${peer.address}; previousFailures=$failedHeartbeats',
        );
      }
      if (previous != MusicPeerStatus.online ||
          failedHeartbeats > 0 ||
          recovering) {
        _remoteDataChanges.add(peer.id);
      }
      final updatedName = status['name'] as String;
      final deviceType = MusicDeviceType.fromJson(status);
      if (updatedName != peer.name || peer.deviceType != deviceType) {
        peer.deviceType = deviceType;
        peer.name = updatedName;
        await save();
        _notify();
      }
      peer.status = MusicPeerStatus.online;
      if (recovering || failedHeartbeats > 0) {
        _songRequests[peer.id]?.invalidate();
        onCatalogChanged(peer.id);
      }
      if (notifiedStatus != peer.status) {
        notifiedStatus = peer.status;
        SystemLog.info(
          'Remote connection restored: device=${peer.name}; address=${peer.address}; '
          'from=${previous.name}; elapsedMs=${elapsed.elapsedMilliseconds}',
        );
        _notify();
      }
      try {
        await _connectEvents(peer);
      } catch (error, stack) {
        SystemLog.error(
          'Remote notification channel connection failed: device=${peer.name}',
          error,
          stack,
        );
      }
      if (_disposed || !peers.contains(peer)) return;
      stage = 'save';
      if (rememberConnection) {
        lastConnectedPeerId = peer.id;
        await save();
      }
      final recovered = _connectionFailures.remove(peer.id) != null;
      if (previous != MusicPeerStatus.online ||
          recovered ||
          rememberConnection) {
        SystemLog.playback(
          'connected peer=${identityHashCode(peer)} recovered=$recovered ms=${elapsed.elapsedMilliseconds}',
        );
        SystemLog.info(
          'Remote connection check completed: device=${peer.name}; '
          'address=${peer.address}; elapsedMs=${elapsed.elapsedMilliseconds}; '
          'manual=$rememberConnection; recovered=$recovered',
        );
      }
    } catch (error, stack) {
      if (_disposed || !peers.contains(peer)) return;
      if (error is MusicShareException &&
          error.messageKey == 'share.authorizationRequired') {
        _requestRecoveryPeers.remove(peer.id);
        _heartbeatSilence.remove(peer.id);
        _heartbeatFailures.remove(peer.id);
        peer.audioSession = Object();
        peer.status = MusicPeerStatus.unauthorized;
        _disconnectEvents(peer.id);
      } else if (!reachable && heartbeat) {
        _heartbeatSilence.putIfAbsent(peer.id, () => Stopwatch()..start());
        final count = _heartbeatFailures[peer.id] ?? 0;
        final failures = count < _heartbeatFailureLimit ? count + 1 : count;
        _heartbeatFailures[peer.id] = failures;
        if (peer.status == MusicPeerStatus.online &&
            failures >= _heartbeatFailureLimit &&
            _heartbeatSilence[peer.id]!.elapsed >= _heartbeatOfflineGrace) {
          SystemLog.warning(
            'Remote device marked offline after heartbeat grace: '
            'device=${peer.name}; address=${peer.address}; '
            'unansweredMs=${_heartbeatSilence[peer.id]!.elapsedMilliseconds}',
          );
          peer.status = MusicPeerStatus.offline;
        }
      }
      if (!heartbeat) _requestConnectionRecovery(peer, error, stack);
      _logConnectionFailure(peer, stage, previous, elapsed, error, stack);
      rethrow;
    } finally {
      _peerTransports.remove(transport);
      transport.close();
      if (notifiedStatus != peer.status) _notify();
    }
  }

  void _logConnectionFailure(
    MusicPeer peer,
    String stage,
    MusicPeerStatus previous,
    Stopwatch elapsed,
    Object error,
    StackTrace stack,
  ) {
    final failures = _heartbeatFailures[peer.id] ?? 0;
    final signature =
        '$stage:${peer.status.name}:$failures:${error.runtimeType}:$error';
    if (_connectionFailures[peer.id] == signature) return;
    _connectionFailures[peer.id] = signature;
    SystemLog.playback(
      'connection failed peer=${identityHashCode(peer)} stage=$stage status=${peer.status.name} failures=$failures ms=${elapsed.elapsedMilliseconds}',
      error: error,
    );
    SystemLog.error(
      'Remote connection check failed: device=${peer.name}; address=${peer.address}; '
      'stage=$stage; from=${previous.name}; to=${peer.status.name}; '
      'autoConnect=$autoConnect; heartbeatFailures=$failures/$_heartbeatFailureLimit; '
      'elapsedMs=${elapsed.elapsedMilliseconds}',
      error,
      stack,
    );
  }
}
