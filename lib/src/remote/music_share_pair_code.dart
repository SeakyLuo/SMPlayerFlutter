import 'music_share_relay_clients.dart';

class MusicSharePairCode {
  const MusicSharePairCode(
    this.address,
    this.fingerprint, {
    this.invite,
    this.localAddress,
  });

  final String address;
  final String fingerprint;
  final String? invite;
  final String? localAddress;

  String encode() =>
      Uri(
        scheme: 'smplayer-music-pair',
        host: 'connect',
        queryParameters: {
          'v': '1',
          'address': address,
          'fingerprint': fingerprint,
          if (localAddress != null) 'local': localAddress!,
          if (invite != null) 'invite': invite!,
        },
      ).toString();

  static MusicSharePairCode? parse(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'smplayer-music-pair' ||
        uri.host != 'connect' ||
        uri.path.isNotEmpty ||
        uri.queryParameters['v'] != '1') {
      return null;
    }
    final address = uri.queryParameters['address'];
    final fingerprint = uri.queryParameters['fingerprint'];
    if (address == null ||
        fingerprint == null ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(fingerprint)) {
      return null;
    }
    final host = Uri.tryParse(address);
    final invite = uri.queryParameters['invite'];
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    final validRelay =
        host?.scheme == musicShareRelayScheme &&
        uuid.hasMatch(host!.host) &&
        !host.hasPort &&
        invite != null &&
        uuid.hasMatch(invite);
    if (host == null ||
        (!validRelay && (host.scheme != 'https' || invite != null)) ||
        host.host.isEmpty ||
        host.userInfo.isNotEmpty ||
        host.hasQuery ||
        host.hasFragment ||
        (host.path.isNotEmpty && host.path != '/')) {
      return null;
    }
    final localAddress = uri.queryParameters['local'];
    if (localAddress != null) {
      final local = Uri.tryParse(localAddress);
      if (!validRelay ||
          local == null ||
          local.scheme != 'https' ||
          local.host.isEmpty ||
          local.userInfo.isNotEmpty ||
          local.hasQuery ||
          local.hasFragment ||
          (local.path.isNotEmpty && local.path != '/')) {
        return null;
      }
    }
    return MusicSharePairCode(
      address,
      fingerprint,
      invite: invite,
      localAddress: localAddress,
    );
  }
}
