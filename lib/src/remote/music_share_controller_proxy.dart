part of 'music_share_controller.dart';

extension _MusicShareProxy on MusicShareController {
  Future<void> _serveProxy(HttpRequest request) async {
    MusicShareTransport? transport;
    NasMusicClient? nas;
    final elapsed = Stopwatch()..start();
    var streaming = false;
    try {
      final segments = request.uri.pathSegments;
      if (segments.length != 3 ||
          segments[0] != _proxySecret ||
          request.headers.value('origin') != null ||
          (request.method != 'GET' && request.method != 'HEAD')) {
        request.response.statusCode = HttpStatus.forbidden;
        return;
      }
      final song = int.parse(segments[2]);
      final peer = peerFor(remoteMusicPath(segments[1], song));
      final range = request.headers.value(HttpHeaders.rangeHeader);
      final source = '${peer.id}:${peer.fingerprint}:$song';
      final session = peer.audioSession;
      if (peer.nas == null &&
          await audioCache.serveSession(request, source, session))
        return;
      late final Future<HttpClientResponse> Function(String, String?) open;
      if (peer.nas != null) {
        final library = await _loadNasLibrary(peer);
        final track = library.catalog.tracks[song];
        if (track == null) {
          request.response.statusCode = HttpStatus.notFound;
          return;
        }
        nas = NasMusicClient(peer);
        _nasStreams[nas] = peer;
        final client = nas;
        open =
            (method, bytes) =>
                client.audio(track, method: method, range: bytes);
      } else {
        final computer = MusicShareTransport(
          peer.address,
          fingerprint: peer.fingerprint,
          token: peer.token,
          onNetworkError:
              (error, stack) => _requestConnectionRecovery(peer, error, stack),
        );
        transport = computer;
        _proxyTransports.add(computer);
        open =
            (method, bytes) => computer.open(
              '/songs/$song/audio',
              method: method,
              range: bytes,
            );
      }
      void rememberPeer() {
        if (lastConnectedPeerId == peer.id) return;
        lastConnectedPeerId = peer.id;
        unawaited(
          save().catchError((Object error, StackTrace stack) {
            SystemLog.error('Unable to remember audio device', error, stack);
          }),
        );
      }

      if (request.method == 'GET' &&
          await audioCache.serve(session, request, source, open)) {
        rememberPeer();
        return;
      }
      final response = await open(request.method, range);
      if (response.statusCode == HttpStatus.ok ||
          response.statusCode == HttpStatus.partialContent) {
        rememberPeer();
      }
      request.response.statusCode = response.statusCode;
      for (final header in [
        HttpHeaders.contentTypeHeader,
        HttpHeaders.contentLengthHeader,
        HttpHeaders.contentRangeHeader,
        HttpHeaders.acceptRangesHeader,
      ]) {
        final value = response.headers.value(header);
        if (value != null) request.response.headers.set(header, value);
      }
      if (request.method == 'HEAD') return;
      streaming = true;
      final stream =
          nas == null
              ? response
              : response.timeout(const Duration(seconds: 30));
      await request.response.addStream(
        audioCache.record(
          source,
          response,
          stream.handleError((Object error, StackTrace stack) {
            transport?.reportNetworkFailure(error, stack);
            Error.throwWithStackTrace(error, stack);
          }),
          session: session,
        ),
      );
    } catch (error) {
      SystemLog.playback(
        'audio proxy failed streaming=$streaming ms=${elapsed.elapsedMilliseconds}',
        error: error,
      );
      if (!streaming && request.response.contentLength < 0) {
        request.response.statusCode = HttpStatus.badGateway;
      }
      // Closing an incomplete stream lets the backend report an interruption.
    } finally {
      SystemLog.playback(
        'audio proxy status=${request.response.statusCode} ms=${elapsed.elapsedMilliseconds}',
      );
      if (transport != null) {
        _proxyTransports.remove(transport);
        transport.close();
      }
      if (nas != null) {
        _nasStreams.remove(nas);
        nas.close();
      }
      await request.response.close();
    }
  }
}
