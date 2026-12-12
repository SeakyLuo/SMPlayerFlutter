import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../i18n/app_i18n.dart';
import '../settings/settings_page.dart';
import 'music_share_pair_code.dart';

class MusicSharePairQr extends StatefulWidget {
  const MusicSharePairQr({
    super.key,
    required this.addresses,
    required this.fingerprint,
    this.relayCode,
  });

  final List<String> addresses;
  final String fingerprint;
  final MusicSharePairCode? relayCode;

  @override
  State<MusicSharePairQr> createState() => _MusicSharePairQrState();
}

class _MusicSharePairQrState extends State<MusicSharePairQr> {
  late String? _selectedAddress = widget.addresses.firstOrNull;

  @override
  Widget build(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final address =
        widget.addresses.contains(_selectedAddress)
            ? _selectedAddress
            : widget.addresses.firstOrNull;
    final local = address == null ? null : 'https://$address';
    final relay = widget.relayCode;
    final code =
        relay == null
            ? MusicSharePairCode(local!, widget.fingerprint)
            : MusicSharePairCode(
              relay.address,
              widget.fingerprint,
              invite: relay.invite,
              localAddress: local,
            );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Center(
          child: QrImageView(
            data: code.encode(),
            size: 184,
            padding: const EdgeInsets.all(12),
            backgroundColor: Colors.white,
          ),
        ),
        if (relay == null) ...[
          const SizedBox(height: 12),
          Text(i18n.t('share.qrConnectHint'), textAlign: TextAlign.center),
        ],
        if (address != null) const SizedBox(height: 12),
        if (widget.addresses.length > 1)
          SelectSettingRow<String>(
            label: i18n.t('share.networkAddress'),
            value: address!,
            options: [
              for (final address in widget.addresses)
                SelectSettingOption(value: address, label: address),
            ],
            onChange: (address) => setState(() => _selectedAddress = address),
          )
        else if (address != null)
          SelectableText(address),
      ],
    );
  }
}
