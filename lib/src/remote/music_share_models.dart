import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

enum MusicDeviceType {
  desktop,
  mobile,
  ipad,
  tablet;

  static MusicDeviceType fromJson(Map<String, dynamic> json) =>
      switch (json['deviceType']) {
        'ipad' => ipad,
        'tablet' => tablet,
        'mobile' => mobile,
        _ => json['isMobile'] == true ? mobile : desktop,
      };
}

const musicSharePort = 29644;
const musicDiscoveryPort = 29645;
const remoteMusicScheme = 'smplayer-music';

String newShareSecret() {
  final random = Random.secure();
  return base64UrlEncode(List<int>.generate(32, (_) => random.nextInt(256)));
}

String shareDigest(String value) =>
    sha256.convert(utf8.encode(value)).toString();

String remoteMusicPath(String device, int song) =>
    '$remoteMusicScheme://$device/$song';

bool isRemoteMusicPath(String path) => path.startsWith('$remoteMusicScheme://');

enum NasMusicProtocol {
  webDav('WebDAV'),
  openSubsonic('OpenSubsonic');

  const NasMusicProtocol(this.label);
  final String label;
}

bool isNasMusicSource(String device) => device.startsWith('nas-');

class NasMusicCredentials {
  const NasMusicCredentials(this.protocol, this.username, this.password);

  final NasMusicProtocol protocol;
  final String username;
  final String password;

  factory NasMusicCredentials.fromJson(Map<String, dynamic> json) =>
      NasMusicCredentials(
        NasMusicProtocol.values.byName(json['protocol'] as String),
        json['username'] as String,
        json['password'] as String,
      );

  Map<String, dynamic> toJson() => {
    'protocol': protocol.name,
    'username': username,
    'password': password,
  };
}

enum MusicPeerStatus { offline, online, unauthorized }

class MusicPeer {
  MusicPeer({
    required this.id,
    required this.name,
    required this.address,
    required this.fingerprint,
    required this.token,
    this.nas,
    this.deviceType = MusicDeviceType.desktop,
  });

  final String id;
  String name;
  String address;
  final String fingerprint;
  final String token;
  final NasMusicCredentials? nas;
  MusicDeviceType deviceType;
  bool canWrite = false;
  bool supportsPlaylists = false;
  bool catalogLoaded = false;
  bool catalogPublished = false;
  MusicPeerStatus status = MusicPeerStatus.offline;
  Object audioSession = Object();
  String? catalogRevision;

  factory MusicPeer.fromJson(Map<String, dynamic> json) => MusicPeer(
    id: json['id'] as String,
    name: json['name'] as String,
    address: json['address'] as String,
    fingerprint: json['fingerprint'] as String,
    token: json['token'] as String,
    deviceType: MusicDeviceType.fromJson(json),
    nas: switch (json['nas']) {
      final Map<String, dynamic> value => NasMusicCredentials.fromJson(value),
      _ => null,
    },
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'address': address,
    'fingerprint': fingerprint,
    'token': token,
    'deviceType': deviceType.name,
    if (nas case final credentials?) 'nas': credentials.toJson(),
  };
}

class DiscoveredMusicHost {
  const DiscoveredMusicHost(
    this.id,
    this.name,
    this.address, {
    required this.deviceType,
  });
  final MusicDeviceType deviceType;
  final String id;
  final String name;
  final String address;
}

class MusicPairRequest {
  MusicPairRequest({
    required this.name,
    required this.code,
    this.deviceIdentity,
    this.previousGrant,
    this.isMobile = false,
    DateTime? expires,
  }) : expires = expires ?? DateTime.now().add(const Duration(minutes: 2));
  final String name;
  final String code;
  final String? deviceIdentity;
  final String? previousGrant;
  final bool isMobile;
  final DateTime expires;
  String state = 'pending';
  String? token;
}

class MusicShareException implements Exception {
  const MusicShareException(this.messageKey, {this.httpStatusCode});
  final String messageKey;
  final int? httpStatusCode;
  @override
  String toString() =>
      httpStatusCode == null
          ? messageKey
          : '$messageKey (HTTP $httpStatusCode)';
}
