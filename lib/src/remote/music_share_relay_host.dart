import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/account_session_controller.dart';
import '../platform/system_log.dart';
import 'music_share_controller.dart';
import 'music_share_relay_transport.dart';
import 'music_source_providers.dart';

bool get supportsMusicShareRelayHost =>
    Platform.isWindows || Platform.isMacOS || Platform.isLinux;

final musicShareRelayHostProvider = ChangeNotifierProvider<MusicShareRelayHost>(
  (ref) {
    final host = MusicShareRelayHost(
      ref.read(musicShareProvider),
      ref.read(accountSessionProvider.notifier),
    );
    ref.listen(
      accountSessionProvider.select((value) => value.valueOrNull?.email),
      (_, email) => host.accountChanged(email),
      fireImmediately: true,
    );
    return host;
  },
);

class MusicShareRelayHost extends ChangeNotifier {
  MusicShareRelayHost(this._share, this._account) {
    _share.addListener(_sharingChanged);
  }

  final MusicShareController _share;
  final AccountSessionController _account;
  MusicShareRelayTransport? _transport;
  Timer? _retry;
  String? _email;
  int? _relayPort;
  bool _disposed = false;
  bool registered = false;
  bool busy = false;
  bool online = false;

  void accountChanged(String? email) {
    _email = email;
    registered = false;
    _disconnect();
    if (email != null) {
      unawaited(_restore(email));
    } else {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _restore(String email) async {
    busy = true;
    notifyListeners();
    try {
      await _share.ready;
      if (_disposed || _email != email) return;
      final hosts = await _account.listRemoteHosts();
      if (_disposed || _email != email) return;
      registered = hosts.any((host) => host.deviceId == _share.identity.id);
      _sharingChanged();
    } catch (error, stack) {
      SystemLog.error('Could not restore remote sharing', error, stack);
    } finally {
      if (!_disposed && _email == email) {
        busy = false;
        notifyListeners();
      }
    }
  }

  Future<void> setEnabled(bool enabled) async {
    final email = _email!;
    busy = true;
    notifyListeners();
    try {
      await _account.setRemoteHost(
        deviceId: _share.identity.id,
        deviceName: _share.name,
        enabled: enabled,
      );
      if (_disposed || _email != email) return;
      registered = enabled;
      if (enabled) {
        await _start();
      } else {
        _disconnect();
      }
    } finally {
      if (!_disposed && _email == email) {
        busy = false;
        notifyListeners();
      }
    }
  }

  bool get _shouldConnect =>
      !_disposed &&
      _email != null &&
      registered &&
      _share.initialized &&
      _share.sharing &&
      _share.server.running;

  void _sharingChanged() {
    if (!_shouldConnect) {
      _disconnect();
      return;
    }
    if (_relayPort != _share.port && _transport != null) _disconnect();
    if (_transport == null && _retry == null) {
      unawaited(
        _start().catchError((Object error, StackTrace stack) {
          SystemLog.error('Remote sharing connection failed', error, stack);
        }),
      );
    }
  }

  Future<void> _start() {
    if (!_shouldConnect || _transport != null) return Future.value();
    final ready = Completer<void>();
    final transport = MusicShareRelayTransport(
      deviceId: _share.identity.id,
      accessToken: _account.remoteAccessToken,
    );
    _transport = transport;
    _relayPort = _share.port;
    unawaited(_run(transport, _share.port, ready));
    return ready.future;
  }

  Future<void> _run(
    MusicShareRelayTransport transport,
    int port,
    Completer<void> ready,
  ) async {
    try {
      await transport.serveHost(
        port,
        onReady: () {
          if (!identical(_transport, transport)) return;
          online = true;
          ready.complete();
          notifyListeners();
        },
      );
    } catch (error, stack) {
      if (!ready.isCompleted) {
        ready.completeError(error, stack);
      } else if (identical(_transport, transport)) {
        SystemLog.error('Remote sharing disconnected', error, stack);
      }
    } finally {
      await transport.close();
      if (!ready.isCompleted) ready.complete();
      if (identical(_transport, transport)) {
        _transport = null;
        _relayPort = null;
        online = false;
        notifyListeners();
        if (_shouldConnect) {
          _retry = Timer(const Duration(seconds: 10), () {
            _retry = null;
            _sharingChanged();
          });
        }
      }
    }
  }

  void _disconnect() {
    _retry?.cancel();
    _retry = null;
    final transport = _transport;
    _transport = null;
    _relayPort = null;
    if (online) {
      online = false;
      notifyListeners();
    }
    if (transport != null) unawaited(transport.close());
  }

  @override
  void dispose() {
    _disposed = true;
    _share.removeListener(_sharingChanged);
    _disconnect();
    super.dispose();
  }
}
