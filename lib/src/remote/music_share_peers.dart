import 'package:flutter/material.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

import '../library/ui/popup_dialog.dart';

import '../i18n/app_i18n.dart';
import 'music_share_models.dart';
import 'music_share_connect_button.dart';

IconData musicDeviceIcon({
  required MusicDeviceType deviceType,
  bool isNas = false,
}) {
  if (isNas) return FluentIcons.hard_drive_24_regular;
  return switch (deviceType) {
    MusicDeviceType.desktop => FluentIcons.desktop_24_regular,
    MusicDeviceType.mobile => FluentIcons.phone_24_regular,
    MusicDeviceType.ipad ||
    MusicDeviceType.tablet => FluentIcons.tablet_24_regular,
  };
}

class MusicSharePeers extends StatelessWidget {
  const MusicSharePeers({
    super.key,
    required this.onReauthorize,
    required this.busy,
    required this.onConnect,
    this.connectingPeerId,
    required this.peers,
    this.showTitle = true,
    this.onEditNas,
    this.onRemoveNas,
  });

  final ValueChanged<String> onReauthorize;
  final bool busy;
  final ValueChanged<MusicPeer> onConnect;
  final String? connectingPeerId;
  final List<MusicPeer> peers;
  final bool showTitle;
  final ValueChanged<MusicPeer>? onEditNas;
  final ValueChanged<MusicPeer>? onRemoveNas;

  @override
  Widget build(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final colors = PopupDialogColors.resolve(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle)
          Text(
            i18n.t(
              peers.first.nas != null
                  ? 'share.pairedNas'
                  : 'share.connectedComputers',
            ),
            style: TextStyle(
              color: colors.textStrong,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        for (final peer in peers)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              musicDeviceIcon(
                deviceType: peer.deviceType,
                isNas: peer.nas != null,
              ),
              color: colors.textMuted,
            ),
            title: Text(
              peer.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.textStrong, fontSize: 14),
            ),
            subtitle: Row(
              children: [
                if (peer.status == MusicPeerStatus.online) ...[
                  const SizedBox.square(
                    dimension: 7,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color(0xff34c759),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    i18n.t(switch (peer.status) {
                      MusicPeerStatus.online => 'share.connectedState',
                      MusicPeerStatus.unauthorized =>
                        'share.authorizationRequired',
                      MusicPeerStatus.offline => 'share.offline',
                    }),
                    style: TextStyle(color: colors.textMuted, fontSize: 13),
                  ),
                ),
              ],
            ),
            onTap:
                peer.nas == null || busy
                    ? null
                    : () =>
                        peer.status == MusicPeerStatus.unauthorized
                            ? onEditNas!(peer)
                            : onConnect(peer),
            trailing:
                peer.nas != null
                    ? PopupMenuButton<bool>(
                      enabled: !busy,
                      tooltip: i18n.t('player.more'),
                      onSelected:
                          (edit) =>
                              edit ? onEditNas!(peer) : onRemoveNas!(peer),
                      itemBuilder:
                          (context) => [
                            PopupMenuItem(
                              value: true,
                              child: Text(i18n.t('common.edit')),
                            ),
                            PopupMenuItem(
                              value: false,
                              child: Text(i18n.t('share.disconnect')),
                            ),
                          ],
                    )
                    : peer.status == MusicPeerStatus.online
                    ? null
                    : MusicShareConnectButton(
                      label: i18n.t(
                        peer.status == MusicPeerStatus.unauthorized
                            ? 'share.reauthorize'
                            : 'share.connect',
                      ),
                      loading: connectingPeerId == peer.id,
                      enabled: !busy,
                      onPressed: () {
                        if (peer.status == MusicPeerStatus.unauthorized) {
                          onReauthorize(peer.address);
                        } else {
                          onConnect(peer);
                        }
                      },
                    ),
          ),
      ],
    );
  }
}
