import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

import '../app/smplayer_switch.dart';
import '../app/smplayer_auto_hide_scrollbar.dart';
import '../library/ui/popup_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/account_session_controller.dart';
import '../app/undoable_notification.dart';
import '../i18n/app_i18n.dart';
import 'music_share_identity.dart';
import 'music_share_controller.dart';
import 'music_share_pair_identity.dart';
import 'music_share_models.dart';
import 'music_share_peers.dart';
import 'music_share_relay_clients.dart';
import 'music_share_connect_button.dart';
import 'music_share_scanner.dart';
import 'music_share_pair_code.dart';
import 'music_source_providers.dart';
import 'music_source_selector.dart';

class MusicShareConnect extends ConsumerStatefulWidget {
  const MusicShareConnect({super.key, required this.onConnected});
  final VoidCallback onConnected;
  @override
  ConsumerState<MusicShareConnect> createState() => _MusicShareConnectState();
}

class _MusicShareConnectState extends ConsumerState<MusicShareConnect> {
  final _address = TextEditingController();
  final _scrollController = ScrollController(keepScrollOffset: false);
  var _discovering = true;
  var _connecting = false;
  String? _connectingPeerId;
  var _connectingFromScan = false;
  var _canceled = false;
  var _waitingApproval = false;
  String? _hostName;
  MusicShareTransport? _transport;

  @override
  void initState() {
    super.initState();
    unawaited(_discover());
  }

  Future<void> _discover() async {
    try {
      await ref.read(musicShareProvider).discover();
    } catch (_) {
      // Manual address entry remains available when discovery is unavailable.
    } finally {
      if (mounted) setState(() => _discovering = false);
    }
  }

  Future<void> _connectKnown(MusicPeer peer, {String? address}) async {
    setState(() {
      _connecting = true;
      _connectingPeerId = peer.id;
    });
    try {
      await runMusicShareAction(context, () async {
        final share = ref.read(musicShareProvider);
        final changeAddress = address != null && address != peer.address;
        if (changeAddress) {
          final transport = MusicShareTransport(
            address,
            fingerprint: peer.fingerprint,
            token: peer.token,
          );
          try {
            await transport.json('/status');
          } on MusicShareException catch (error) {
            if (error.messageKey != 'share.authorizationRequired') rethrow;
            if (mounted) {
              await _connect(
                address,
                peerId: peer.id,
                fingerprint: peer.fingerprint,
              );
            }
            return;
          } finally {
            transport.close();
          }
          if (!mounted) return;
          peer.address = address;
        }
        if (changeAddress ||
            share.selectedSource != peer.id ||
            peer.status != MusicPeerStatus.online) {
          await share.syncPeer(peer, rememberConnection: true);
          await share.selectSource(peer.id);
        }
        if (!mounted) return;
        widget.onConnected();
      });
    } finally {
      if (mounted) {
        setState(() {
          _connecting = false;
          _connectingPeerId = null;
        });
      }
    }
  }

  Future<void> _connect(
    String address, {
    String? fingerprint,
    String? peerId,
    bool fromScan = false,
  }) async {
    final i18n = context.smPlayerI18n;
    final host = Uri.tryParse(
      address.trim().contains('://')
          ? address.trim()
          : 'https://${address.trim()}',
    );
    final relay = host?.scheme == musicShareRelayScheme;
    if (host == null ||
        (!relay && host.scheme != 'https') ||
        (relay && (peerId == null || host.host != peerId)) ||
        host.host.isEmpty ||
        host.userInfo.isNotEmpty ||
        host.hasQuery ||
        host.hasFragment ||
        (host.path.isNotEmpty && host.path != '/')) {
      showAppNotification(
        context: context,
        message: i18n.t('share.invalidAddress'),
      );
      return;
    }
    setState(() {
      _connecting = true;
      _connectingPeerId = peerId;
      _connectingFromScan = fromScan;
      _canceled = false;
    });
    final transport = MusicShareTransport(
      relay
          ? host.toString()
          : host
              .replace(port: host.hasPort ? host.port : musicSharePort)
              .toString(),
      fingerprint: fingerprint,
    );
    _transport = transport;
    try {
      final share = ref.read(musicShareProvider);
      await share.ready;
      final hello = await transport.json('/hello');
      final hostId = hello['id'] as String;
      if (!RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
          ).hasMatch(hostId) ||
          (relay && hostId != peerId) ||
          hostId == share.identity.id ||
          hello['version'] != 1) {
        throw const MusicShareException('share.connectionFailed');
      }
      // The first connection is trusted after approval on the sharing device.
      // All subsequent connections pin this certificate.
      final secret = newShareSecret();
      await transport.json(
        '/pair',
        method: 'POST',
        body: {
          'name': share.name,
          'secret': secret,
          ...await signPairIdentity(
            share.identity,
            transport.observedFingerprint!,
            secret,
            share.name,
          ),
          if (share.peers
                  .where(
                    (peer) =>
                        peer.id == hostId &&
                        peer.fingerprint == transport.observedFingerprint,
                  )
                  .firstOrNull
              case final previous?)
            'previousToken': previous.token,
        },
      );
      if (!mounted || _canceled) return;
      setState(() {
        _waitingApproval = true;
        _hostName = hello['name'] as String;
      });
      await share.finishPairing(
        transport,
        secret,
        hello,
        () => _canceled || !mounted,
      );
      if (!mounted || _canceled) return;
      showAppNotification(context: context, message: i18n.t('share.connected'));
      widget.onConnected();
    } catch (error) {
      if (mounted && !_canceled) {
        showAppNotification(
          context: context,
          message: i18n.t(
            error is MusicShareException
                ? error.messageKey
                : 'share.connectionFailed',
          ),
        );
      }
    } finally {
      transport.close();
      if (mounted) {
        setState(() {
          _connecting = false;
          _connectingPeerId = null;
          _connectingFromScan = false;
          _transport = null;
          _waitingApproval = false;
        });
      }
    }
  }

  void _cancelConnection() {
    _canceled = true;
    _transport?.close();
    setState(() => _waitingApproval = false);
  }

  void _reauthorize(String address) {
    final peer = ref
        .read(musicShareProvider)
        .peers
        .firstWhere((peer) => peer.address == address);
    unawaited(
      _connect(
        address,
        peerId: peer.id,
        fingerprint:
            Uri.parse(address).scheme == musicShareRelayScheme
                ? peer.fingerprint
                : null,
      ),
    );
  }

  Future<void> _scan() async {
    final code = await Navigator.of(
      context,
      rootNavigator: true,
    ).push<MusicSharePairCode>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder:
            (scanContext) => MusicShareScanner(
              onCancel: () => Navigator.of(scanContext).pop(),
              onScanned: (code) => Navigator.of(scanContext).pop(code),
            ),
      ),
    );
    if (!mounted || code == null) return;
    setState(() {
      _connecting = true;
      _connectingFromScan = true;
    });
    try {
      await _connectScannedCode(code);
    } finally {
      if (mounted && _connectingFromScan) {
        setState(() {
          _connecting = false;
          _connectingFromScan = false;
        });
      }
    }
  }

  Future<void> _connectScannedCode(MusicSharePairCode code) async {
    final invite = code.invite;
    if (invite == null) {
      await _connect(
        code.address,
        fingerprint: code.fingerprint,
        fromScan: true,
      );
      return;
    }
    if (code.localAddress case final local?) {
      final probe = MusicShareTransport(local, fingerprint: code.fingerprint);
      var reachable = false;
      try {
        await probe.json('/hello').timeout(const Duration(seconds: 2));
        reachable = true;
      } catch (_) {
        // One QR also carries an invitation when the LAN is unreachable.
      } finally {
        probe.close();
      }
      if (!mounted) return;
      if (reachable) {
        await _connect(local, fingerprint: code.fingerprint, fromScan: true);
        return;
      }
    }
    final account = ref.read(accountSessionProvider);
    if (account.valueOrNull == null) {
      showAppNotification(
        context: context,
        message: context.smPlayerI18n.t('share.remoteInviteSignIn'),
      );
      return;
    }
    final deviceId = Uri.parse(code.address).host;
    await runMusicShareAction(context, () async {
      await ref
          .read(accountSessionProvider.notifier)
          .redeemRemoteInvite(deviceId, invite);
      if (!mounted) return;
      await _connect(
        code.address,
        fingerprint: code.fingerprint,
        peerId: deviceId,
        fromScan: true,
      );
    });
  }

  @override
  void dispose() {
    _canceled = true;
    _transport?.close();
    _address.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Widget _deviceRow(String id, String name, VoidCallback onConnect) {
    final i18n = context.smPlayerI18n;
    final colors = PopupDialogColors.resolve(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(
            FluentIcons.desktop_24_regular,
            color: colors.textMuted,
            size: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              style: TextStyle(color: colors.textStrong, fontSize: 14),
            ),
          ),
          const SizedBox(width: 12),
          MusicShareConnectButton(
            label: i18n.t(
              _connectingPeerId == id ? 'share.connecting' : 'share.connect',
            ),
            loading: _connectingPeerId == id,
            enabled: !_connecting,
            onPressed: onConnect,
          ),
        ],
      ),
    );
  }

  Widget _buildScrollable({
    required String page,
    required List<Widget> children,
  }) {
    const scrollbarGutter = 8.0;
    return ScrollConfiguration(
      key: ValueKey(page),
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: SmPlayerAutoHideScrollbar(
        controller: _scrollController,
        crossAxisMargin: (scrollbarGutter - 7) / 2,
        showOnHover: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: scrollbarGutter),
          child: ListView(
            controller: _scrollController,
            primary: false,
            padding: EdgeInsets.zero,
            children: children,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final share = ref.watch(musicShareProvider);
    final colors = PopupDialogColors.resolve(context);
    if (_waitingApproval) {
      return LayoutBuilder(
        builder:
            (context, constraints) => _buildScrollable(
              page: 'approval',
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Align(
                    alignment: const Alignment(0, -0.25),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            FluentIcons.laptop_24_regular,
                            size: 40,
                            color: colors.textMuted,
                          ),
                          const SizedBox(height: 20),
                          Text(
                            i18n.t('share.waitingApprovalTitle'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colors.textStrong,
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _hostName!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const SizedBox.square(
                            dimension: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(height: 10),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 320),
                            child: Text(
                              i18n.t('share.waitingApprovalHint'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: colors.textMuted,
                                fontSize: 14,
                                height: 1.5,
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          PopupDialogActionButton(
                            label: i18n.t('share.cancelConnection'),
                            height: 40,
                            onPressed: _cancelConnection,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
      );
    }
    ref.listen(accountRemoteHostsProvider, (previous, next) {
      if (next.hasError &&
          !next.isLoading &&
          !identical(previous?.error, next.error)) {
        showAppNotification(
          context: context,
          message: i18n.t('share.pageLoadFailed'),
        );
      }
    });
    final remoteHosts = ref.watch(accountRemoteHostsProvider);
    final signedIn = ref.watch(
      accountSessionProvider.select((state) => state.valueOrNull != null),
    );
    final mobile = Platform.isAndroid || Platform.isIOS;
    final knownIds = share.peers.map((peer) => peer.id).toSet();
    final nearbyAddresses = {
      for (final host in share.discovered) host.id: host.address,
    };
    final accountHosts =
        (remoteHosts.valueOrNull ?? [])
            .where(
              (host) =>
                  (!share.initialized || host.deviceId != share.identity.id) &&
                  !nearbyAddresses.containsKey(host.deviceId),
            )
            .toList();
    final accountHostIds = accountHosts.map((host) => host.deviceId).toSet();
    final savedPeers =
        share.peers
            .where(
              (peer) =>
                  !nearbyAddresses.containsKey(peer.id) &&
                  !accountHostIds.contains(peer.id),
            )
            .toList();
    final nearbyPeers =
        share.peers
            .where((peer) => nearbyAddresses.containsKey(peer.id))
            .toList();
    final nearby =
        share.discovered.where((host) => !knownIds.contains(host.id)).toList();
    final devices = _buildScrollable(
      page: 'devices',
      children: [
        Text(
          i18n.t(signedIn ? 'share.accountConnectHint' : 'share.connectHint'),
          style: TextStyle(color: colors.textMuted, fontSize: 14),
        ),
        const SizedBox(height: 20),
        Text(
          i18n.t('share.connectComputer'),
          style: TextStyle(
            color: colors.textStrong,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 42,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: PopupDialogTextField(
                  controller: _address,
                  enabled: !_connecting,
                  prefixIcon:
                      mobile
                          ? IconButton(
                            tooltip: i18n.t(
                              _connectingFromScan
                                  ? 'share.connecting'
                                  : 'share.scanToConnect',
                            ),
                            onPressed: _connecting ? null : _scan,
                            icon:
                                _connectingFromScan
                                    ? const SizedBox.square(
                                      dimension: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                    : const Icon(
                                      FluentIcons.scan_camera_24_regular,
                                    ),
                          )
                          : null,
                  placeholder:
                      mobile ? null : i18n.t('share.addressPlaceholder'),
                  onSubmitted: _connecting ? null : _connect,
                ),
              ),
              const SizedBox(width: 10),
              MusicShareConnectButton(
                label: i18n.t(
                  _connecting &&
                          _connectingPeerId == null &&
                          !_connectingFromScan
                      ? 'share.connecting'
                      : 'share.connect',
                ),
                loading:
                    _connecting &&
                    _connectingPeerId == null &&
                    !_connectingFromScan,
                enabled: !_connecting,
                onPressed: () => _connect(_address.text),
              ),
            ],
          ),
        ),
        if (mobile) ...[
          const SizedBox(height: 8),
          Text(
            i18n.t('share.addressPlaceholder'),
            style: TextStyle(
              color: colors.textMuted,
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
        if (savedPeers.isNotEmpty) ...[
          const SizedBox(height: 20),
          Divider(height: 1, color: colors.border),
          const SizedBox(height: 16),
          MusicSharePeers(
            peers: savedPeers,
            busy: _connecting,
            onReauthorize: _reauthorize,
            onConnect: _connectKnown,
            connectingPeerId: _connectingPeerId,
          ),
        ],
        const SizedBox(height: 20),
        Divider(height: 1, color: colors.border),
        const SizedBox(height: 16),
        Text(
          i18n.t('share.nearbyDevices'),
          style: TextStyle(
            color: colors.textStrong,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (nearbyPeers.isNotEmpty)
          MusicSharePeers(
            peers: nearbyPeers,
            showTitle: false,
            busy: _connecting,
            onReauthorize: _reauthorize,
            onConnect:
                (peer) =>
                    _connectKnown(peer, address: nearbyAddresses[peer.id]!),
            connectingPeerId: _connectingPeerId,
          ),
        for (final host in nearby)
          _deviceRow(
            host.id,
            host.name,
            () => _connect(host.address, peerId: host.id),
          ),
        if (accountHosts.isNotEmpty) ...[
          const SizedBox(height: 20),
          Divider(height: 1, color: colors.border),
          const SizedBox(height: 16),
          Text(
            i18n.t('share.accountDevices'),
            style: TextStyle(
              color: colors.textStrong,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          for (final host in accountHosts)
            _deviceRow(host.deviceId, host.deviceName, () async {
              final address =
                  Uri(
                    scheme: musicShareRelayScheme,
                    host: host.deviceId,
                  ).toString();
              final peer =
                  share.peers
                      .where((item) => item.id == host.deviceId)
                      .firstOrNull;
              if (peer != null && peer.status != MusicPeerStatus.unauthorized) {
                await _connectKnown(peer, address: address);
              } else {
                await _connect(
                  address,
                  peerId: host.deviceId,
                  fingerprint: peer?.fingerprint,
                );
              }
            }),
        ],
        if (_discovering || remoteHosts.isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
        if (!_discovering &&
            !remoteHosts.isLoading &&
            share.discovered.isEmpty &&
            accountHosts.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: [
                Icon(
                  FluentIcons.desktop_24_regular,
                  size: 32,
                  color: colors.textMuted,
                ),
                const SizedBox(height: 12),
                Text(
                  i18n.t(
                    savedPeers.isEmpty
                        ? 'share.noDevices'
                        : 'share.noOtherDevices',
                  ),
                  style: TextStyle(
                    color: colors.textStrong,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  i18n.t('share.noNearbyHint'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.textMuted, fontSize: 13),
                ),
              ],
            ),
          ),
      ],
    );
    return Column(
      children: [
        Expanded(child: devices),
        const SizedBox(height: 12),
        const _AutoConnectSetting(),
      ],
    );
  }
}

class _AutoConnectSetting extends ConsumerWidget {
  const _AutoConnectSetting();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final share = ref.watch(musicShareProvider);
    final i18n = context.smPlayerI18n;
    final colors = PopupDialogColors.resolve(context);
    final interactive = share.initialized && !share.updatingAutoConnect;
    void change(bool value) {
      unawaited(
        runMusicShareAction(context, () => share.setAutoConnect(value)),
      );
    }

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: interactive ? () => change(!share.autoConnect) : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 38),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                i18n.t('share.autoConnect'),
                style: TextStyle(
                  color: colors.textStrong,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 16),
            IgnorePointer(
              ignoring: !interactive,
              child: Opacity(
                opacity: interactive ? 1 : .55,
                child: SmPlayerSwitch(
                  value: share.autoConnect,
                  onChanged: change,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
