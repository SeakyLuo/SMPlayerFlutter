part of 'music_share_controller.dart';

class _AudioLookahead {
  String? current;
  final next = <String>[];
  int depth = 2;
  int index = 0;
  MusicShareTransport? transport;
  Future<void>? task;
}

extension MusicShareAudioPrefetch on MusicShareController {
  bool _hasCachedAudio(String path) {
    final uri = Uri.parse(path);
    final peer = peers.where((p) => p.id == uri.host).firstOrNull;
    return peer != null &&
        peer.nas == null &&
        peer.status != MusicPeerStatus.unauthorized &&
        audioCache.available(
          '${peer.id}:${peer.fingerprint}:${uri.pathSegments.single}',
          peer.audioSession,
        );
  }

  void setPrefetchNetwork({required bool wifi, required bool connected}) {
    _ahead.depth =
        !connected
            ? 0
            : wifi
            ? 5
            : 2;
    if (_ahead.index >= _ahead.depth) pauseAudioPrefetch();
  }

  void planAudioPrefetch(String current, Iterable<String> next) {
    pauseAudioPrefetch();
    _ahead.current = current;
    _ahead.index = 0;
    _ahead.next
      ..clear()
      ..addAll(next);
  }

  void pauseAudioPrefetch() {
    _ahead.transport?.close();
    _ahead.transport = null;
  }

  void updateAudioPrefetch(String? path, Duration ahead, bool fullyBuffered) {
    if (path != _ahead.current || _disposed) return;
    if (!fullyBuffered && ahead < const Duration(seconds: 30)) {
      pauseAudioPrefetch();
      return;
    }
    if (_ahead.index >= _ahead.depth ||
        _ahead.index >= _ahead.next.length ||
        _ahead.task != null ||
        (!fullyBuffered && ahead < const Duration(seconds: 60)))
      return;
    final pathToLoad = _ahead.next[_ahead.index];
    if (_hasCachedAudio(pathToLoad)) {
      _ahead.index++;
      return;
    }
    if (!isOnline(pathToLoad)) return;
    _ahead.task = _downloadFollowingAudio(pathToLoad).whenComplete(() {
      _ahead.task = null;
    });
  }

  Future<void> _downloadFollowingAudio(String path) async {
    MusicShareTransport? transport;
    try {
      final peer = peerFor(path);
      if (peer.nas != null || peer.status == MusicPeerStatus.offline) return;
      final song = Uri.parse(path).pathSegments.single;
      final client = MusicShareTransport(
        peer.address,
        fingerprint: peer.fingerprint,
        token: peer.token,
      );
      transport = client;
      _ahead.transport = client;
      _proxyTransports.add(client);
      await audioCache.prefetch(
        peer.audioSession,
        '${peer.id}:${peer.fingerprint}:$song',
        (method, range) =>
            client.open('/songs/$song/audio', method: method, range: range),
      );
    } catch (error) {
      if (transport == _ahead.transport) {
        SystemLog.playback('audio prefetch failed', error: error);
      }
    } finally {
      if (transport == _ahead.transport) {
        _ahead.index++;
        _ahead.transport = null;
      }
      if (transport != null) {
        _proxyTransports.remove(transport);
        transport.close();
      }
    }
  }
}
