import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/account_service_client.dart';
import '../account/account_session_controller.dart';
import 'music_share_relay_transport.dart';

const musicShareRelayScheme = 'smplayer-relay';

final accountRemoteHostsProvider =
    FutureProvider.autoDispose<List<AccountRemoteHost>>((ref) {
      final email = ref.watch(
        accountSessionProvider.select((value) => value.valueOrNull?.email),
      );
      if (email == null) return const [];
      return ref.read(accountSessionProvider.notifier).listRemoteHosts();
    });

MusicShareRelayClients? activeMusicShareRelayClients;

final musicShareRelayClientsProvider = Provider<MusicShareRelayClients>((ref) {
  final controller = ref.read(accountSessionProvider.notifier);
  final clients = MusicShareRelayClients(
    controller.remoteAccessToken,
    () => ref.read(accountSessionProvider.future),
  );
  ref.listen(
    accountSessionProvider.select((value) => value.valueOrNull?.email),
    (_, email) => clients.setAccount(email),
    fireImmediately: true,
  );
  activeMusicShareRelayClients = clients;
  ref.onDispose(() {
    if (identical(activeMusicShareRelayClients, clients)) {
      activeMusicShareRelayClients = null;
    }
    clients.setAccount(null);
  });
  return clients;
});

class MusicShareRelayClients {
  MusicShareRelayClients(this._accessToken, this._accountReady);

  final Future<SignedInAccount?> Function() _accountReady;

  final RelayAccessToken _accessToken;
  final _clients = <String, (MusicShareRelayTransport, Future<Uri>)>{};
  String? _email;
  bool get signedIn => _email != null;

  void setAccount(String? email) {
    if (email == _email) return;
    _email = email;
    resetConnections();
  }

  void resetConnections() {
    final connections = _clients.values.toList();
    _clients.clear();
    for (final (transport, _) in connections) {
      unawaited(transport.close());
    }
  }

  Future<Uri> resolve(String deviceId) async {
    // A restored library can issue requests while the saved session is refreshing.
    if (!signedIn) await _accountReady();
    if (!signedIn) throw const SocketException('Account sign-in required');
    final existing = _clients[deviceId];
    if (existing != null) return existing.$2;

    final transport = MusicShareRelayTransport(
      deviceId: deviceId,
      accessToken: _accessToken,
    );
    final address = transport.openClient();
    _clients[deviceId] = (transport, address);
    try {
      return await address;
    } catch (_) {
      if (identical(_clients[deviceId]?.$1, transport)) {
        _clients.remove(deviceId);
      }
      await transport.close();
      rethrow;
    }
  }
}
