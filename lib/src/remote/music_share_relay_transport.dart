import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../account/account_service_environment.dart';
import '../platform/system_log.dart';

typedef RelayAccessToken = Future<String> Function();

/// Carries opaque TLS bytes between the existing sharing server and its client.
class MusicShareRelayTransport {
  MusicShareRelayTransport({required this.deviceId, required this.accessToken});

  final String deviceId;
  final RelayAccessToken accessToken;

  static const _handshakeTimeout = Duration(seconds: 8);
  final _handshakes = <HttpClient>{};
  final _webSockets = <WebSocket>{};
  final _localSockets = <Socket>{};
  final _outbound = <WebSocket, StreamIterator<Uint8List>>{};
  ServerSocket? _listener;
  bool _closed = false;

  /// Registers a localhost entry point without exposing it on the LAN.
  Future<Uri> openClient() async {
    final listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    if (_closed) {
      await listener.close();
      throw StateError('Relay transport closed');
    }
    _listener = listener;
    listener.listen((socket) {
      _localSockets.add(socket);
      unawaited(_serveClient(socket));
    });
    return Uri(
      scheme: 'https',
      host: listener.address.address,
      port: listener.port,
    );
  }

  /// Accepts streams from the relay until the host control connection closes.
  Future<void> serveHost(
    int localPort, {
    required void Function() onReady,
  }) async {
    final control = await _connect('host');
    final messages = StreamIterator<dynamic>(control);
    try {
      await _waitForReady(messages);
      onReady();
      while (await messages.moveNext()) {
        final stream = messages.current as String;
        unawaited(_attachHost(localPort, stream));
      }
    } finally {
      await messages.cancel();
      await close();
    }
  }

  Future<void> _serveClient(Socket socket) async {
    WebSocket? link;
    StreamIterator<dynamic>? messages;
    try {
      link = await _connect('client');
      messages = StreamIterator<dynamic>(link);
      await _waitForReady(messages);
      await _pipe(socket, link, messages);
    } catch (error, stack) {
      if (!_closed) SystemLog.error('Relay stream failed', error, stack);
    } finally {
      socket.destroy();
      _localSockets.remove(socket);
      await messages?.cancel();
      if (link != null) await _release(link);
    }
  }

  Future<void> _attachHost(int port, String stream) async {
    Socket? socket;
    WebSocket? link;
    StreamIterator<dynamic>? messages;
    try {
      socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: const Duration(seconds: 5),
      );
      _localSockets.add(socket);
      link = await _connect('attach', stream: stream);
      messages = StreamIterator<dynamic>(link);
      await _pipe(socket, link, messages);
    } catch (error, stack) {
      if (!_closed) SystemLog.error('Relay stream failed', error, stack);
    } finally {
      if (socket != null) {
        socket.destroy();
        _localSockets.remove(socket);
      }
      await messages?.cancel();
      if (link != null) await _release(link);
    }
  }

  Future<WebSocket> _connect(String role, {String? stream}) async {
    if (_closed) throw StateError('Relay transport closed');
    final token = await accessToken();
    if (_closed) throw StateError('Relay transport closed');
    final uri = AccountServiceEnvironment.baseUri
        .resolve('/ws/smplayer/relay')
        .replace(
          scheme: 'wss',
          queryParameters: {
            'role': role,
            'deviceId': deviceId,
            if (stream != null) 'stream': stream,
          },
        );
    final client = HttpClient()..connectionTimeout = _handshakeTimeout;
    _handshakes.add(client);
    var timedOut = false;
    final WebSocket link;
    try {
      final upgrade = WebSocket.connect(
        uri.toString(),
        customClient: client,
        compression: CompressionOptions.compressionOff,
        headers: {HttpHeaders.cookieHeader: 'sjreet_at=$token'},
      ).then((socket) async {
        if (timedOut) await socket.close();
        return socket;
      });
      link = await upgrade.timeout(
        _handshakeTimeout,
        onTimeout: () {
          timedOut = true;
          client.close(force: true);
          throw TimeoutException('Relay WebSocket handshake timed out');
        },
      );
    } finally {
      _handshakes.remove(client);
      client.close();
    }
    if (_closed) {
      await link.close();
      throw StateError('Relay transport closed');
    }
    link.pingInterval = const Duration(seconds: 20);
    _webSockets.add(link);
    return link;
  }

  static Future<void> _waitForReady(StreamIterator<dynamic> messages) async {
    final connected = await messages.moveNext().timeout(
      const Duration(seconds: 12),
    );
    if (!connected || messages.current != 'ready') {
      throw const SocketException('Relay connection was rejected');
    }
  }

  Future<void> _pipe(
    Socket socket,
    WebSocket link,
    StreamIterator<dynamic> messages,
  ) async {
    Future<void> receive() async {
      while (await messages.moveNext()) {
        socket.add(messages.current as List<int>);
        await socket.flush();
      }
    }

    final outbound = StreamIterator<Uint8List>(socket.expand(_frames));
    _outbound[link] = outbound;
    final sending = link.addStream(_outboundFrames(outbound));
    try {
      await Future.any([receive(), sending]);
    } finally {
      try {
        try {
          await outbound.cancel();
        } finally {
          await sending;
        }
      } finally {
        _outbound.remove(link);
      }
    }
  }

  static Stream<Uint8List> _outboundFrames(
    StreamIterator<Uint8List> outbound,
  ) async* {
    while (await outbound.moveNext()) {
      yield outbound.current;
    }
  }

  static Iterable<Uint8List> _frames(Uint8List bytes) sync* {
    const maxBytes = 32 * 1024;
    for (var offset = 0; offset < bytes.length; offset += maxBytes) {
      final available = bytes.length - offset;
      final size = available < maxBytes ? available : maxBytes;
      yield Uint8List.sublistView(bytes, offset, offset + size);
    }
  }

  Future<void> _release(WebSocket link) async {
    _webSockets.remove(link);
    await link.close();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final handshake in _handshakes) {
      handshake.close(force: true);
    }
    _handshakes.clear();
    final sockets = _localSockets.toList();
    _localSockets.clear();
    for (final socket in sockets) {
      socket.destroy();
    }
    final links = _webSockets.toList();
    _webSockets.clear();
    await Future.wait([
      if (_listener case final listener?) listener.close(),
      for (final link in links)
        if (_outbound[link] case final outbound?)
          outbound.cancel()
        else
          link.close(),
    ]);
  }
}
