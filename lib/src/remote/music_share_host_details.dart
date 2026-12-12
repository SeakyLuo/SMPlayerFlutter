import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/account_session_controller.dart';
import '../app/undoable_notification.dart';
import '../i18n/app_i18n.dart';
import '../library/ui/popup_dialog.dart';
import 'music_share_pair_code.dart';
import 'music_share_pair_qr.dart';
import 'music_share_relay_clients.dart';
import 'music_share_relay_host.dart';
import 'music_source_selector.dart';
import 'music_source_providers.dart';

var _connectionInfoOpen = false;

Future<void> showMusicShareConnectionInfo(
  BuildContext context, {
  Rect? Function()? closeTarget,
}) async {
  if (_connectionInfoOpen) return;
  _connectionInfoOpen = true;
  final share = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(musicShareProvider);
  try {
    bool awaitingApproval() => share.server.requests.values.any(
      (request) => request.state == 'pending',
    );
    while (share.server.running && awaitingApproval()) {
      final completed = Completer<void>();
      void changed() {
        if ((!share.server.running || !awaitingApproval()) &&
            !completed.isCompleted) {
          completed.complete();
        }
      }

      share.addListener(changed);
      try {
        await completed.future;
        // Let the approval route finish closing before showing connection info.
        await Future<void>.delayed(popupConfirmDialogDismissDelay);
      } finally {
        share.removeListener(changed);
      }
    }
    if (!context.mounted || !share.server.running) return;
    var closing = false;
    await showScopedPopupDialog<void>(
      context: context,
      builder:
          (dialogContext) => Consumer(
            builder: (context, ref, _) {
              final state = ref.watch(musicShareProvider);
              void close() {
                if (closing) return;
                closing = true;
                final route = ModalRoute.of(dialogContext)!;
                final navigator = Navigator.of(dialogContext);
                if (route.isCurrent) {
                  navigator.pop();
                } else {
                  navigator.removeRoute(route);
                }
              }

              if (!state.server.running) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (dialogContext.mounted) close();
                });
              }
              final title = context.smPlayerI18n.t('share.connectionInfo');
              return PopupDialog(
                navLabel: title,
                navChildren: [Expanded(child: PopupDialogTitle(title))],
                width: 480,
                fitContent: true,
                fullScreenOnNarrow: false,
                onClose: close,
                closeTarget: closeTarget,
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: MusicShareHostDetails(),
                ),
              );
            },
          ),
    );
  } finally {
    _connectionInfoOpen = false;
  }
}

class MusicShareHostDetails extends ConsumerStatefulWidget {
  const MusicShareHostDetails({super.key});
  @override
  ConsumerState<MusicShareHostDetails> createState() =>
      _MusicShareHostDetailsState();
}

class _MusicShareHostDetailsState extends ConsumerState<MusicShareHostDetails> {
  List<String> _addresses = [];
  var _loadingAddresses = true;
  var _creatingInvite = false;
  MusicSharePairCode? _inviteQr;
  Timer? _inviteExpiry;

  @override
  void dispose() {
    _inviteExpiry?.cancel();
    super.dispose();
  }

  Future<void> _createInvite(String deviceId, String fingerprint) async {
    if (_creatingInvite) return;
    _inviteExpiry?.cancel();
    _inviteExpiry = null;
    setState(() {
      _creatingInvite = true;
      _inviteQr = null;
    });
    try {
      await runMusicShareAction(context, () async {
        final code = await ref
            .read(accountSessionProvider.notifier)
            .createRemoteInvite(deviceId);
        if (!mounted) return;
        final address = Uri(scheme: musicShareRelayScheme, host: deviceId);
        setState(
          () =>
              _inviteQr = MusicSharePairCode(
                address.toString(),
                fingerprint,
                invite: code,
              ),
        );
        _inviteExpiry = Timer(const Duration(seconds: 110), () {
          setState(() {
            _inviteExpiry = null;
            _inviteQr = null;
          });
          if (ref.read(musicShareRelayHostProvider).online) {
            unawaited(_createInvite(deviceId, fingerprint));
          }
        });
      });
    } finally {
      if (mounted) {
        _inviteExpiry ??= Timer(const Duration(seconds: 30), () {
          setState(() => _inviteExpiry = null);
        });
        setState(() => _creatingInvite = false);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    final share = ref.read(musicShareProvider);
    unawaited(
      share.ready
          .then((_) async {
            final interfaces = await NetworkInterface.list(
              type: InternetAddressType.IPv4,
            );
            // Prefer physical Wi-Fi/Ethernet interfaces before VPN adapters.
            bool physical(NetworkInterface network) =>
                RegExp(r'^(en|eth|wl)').hasMatch(network.name);
            interfaces.sort(
              (a, b) => (physical(a) ? 0 : 1).compareTo(physical(b) ? 0 : 1),
            );
            if (mounted) {
              setState(() {
                _loadingAddresses = false;
                _addresses = [
                  for (final interface in interfaces)
                    for (final address in interface.addresses) address.address,
                ];
              });
            }
          })
          .catchError((Object error) {
            if (mounted) {
              setState(() => _loadingAddresses = false);
              showAppNotification(
                context: context,
                message: context.smPlayerI18n.t('share.connectionFailed'),
              );
            }
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final share = ref.watch(musicShareProvider);
    if (!share.initialized || _loadingAddresses) {
      return const Center(child: CircularProgressIndicator());
    }
    final signedIn = ref.watch(accountSessionProvider).valueOrNull != null;
    final online =
        supportsMusicShareRelayHost &&
        signedIn &&
        ref.watch(musicShareRelayHostProvider.select((relay) => relay.online));
    final relayCode = online ? _inviteQr : null;
    if (online &&
        relayCode == null &&
        !_creatingInvite &&
        _inviteExpiry == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !ref.read(musicShareRelayHostProvider).online) return;
        unawaited(_createInvite(share.identity.id, share.identity.fingerprint));
      });
    }
    if (online) {
      ref.listen(
        musicShareProvider.select(
          (value) => value.incomingConnection?.revision,
        ),
        (previous, next) {
          if (next == null || previous == next || _inviteQr == null) return;
          _inviteExpiry?.cancel();
          _inviteExpiry = Timer(const Duration(seconds: 2), () {
            if (!mounted) return;
            if (!ref.read(musicShareRelayHostProvider).online) {
              setState(() {
                _inviteExpiry = null;
                _inviteQr = null;
              });
              return;
            }
            unawaited(
              _createInvite(share.identity.id, share.identity.fingerprint),
            );
          });
        },
      );
    }
    if (online && relayCode == null && _creatingInvite) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_addresses.isEmpty && relayCode == null) return const SizedBox.shrink();
    return MusicSharePairQr(
      key: ValueKey(share.port),
      addresses: [for (final address in _addresses) '$address:${share.port}'],
      fingerprint: share.identity.fingerprint,
      relayCode: relayCode,
    );
  }
}
