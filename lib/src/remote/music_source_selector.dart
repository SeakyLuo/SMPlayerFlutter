import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/undoable_notification.dart';
import '../platform/system_log.dart';
import '../i18n/app_i18n.dart';
import '../library/ui/menu_flyout.dart';
import 'music_share_authorized_devices.dart';
import 'music_share_dialog.dart';
import 'music_share_host_details.dart';
import 'music_share_models.dart';
import 'music_share_peers.dart' show musicDeviceIcon;
import 'music_source_providers.dart';

Future<void> runMusicShareAction(
  BuildContext context,
  Future<void> Function() action, {
  String failureMessageKey = 'share.connectionFailed',
}) async {
  try {
    await action();
  } catch (error, stack) {
    SystemLog.error('Music share action failed', error, stack);
    if (!context.mounted) return;
    showAppNotification(
      context: context,
      message: context.smPlayerI18n.t(
        error is MusicShareException ? error.messageKey : failureMessageKey,
      ),
    );
  }
}

MenuFlyoutItem? buildMusicSourceMenuItem(
  BuildContext context, {
  Future<void> Function(String source)? onSelectSource,
  bool alwaysShow = false,
}) {
  final share = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(musicShareProvider);
  if (!alwaysShow && share.peers.isEmpty && !share.sharing) return null;
  final i18n = context.smPlayerI18n;
  final peer =
      share.peers.where((peer) => peer.id == share.selectedSource).firstOrNull;
  final label = peer?.name ?? i18n.t('share.localSource');

  Future<void> selectSource(String source) => runMusicShareAction(
    context,
    () =>
        onSelectSource != null
            ? onSelectSource(source)
            : share.selectSource(source),
  );

  return MenuFlyoutItem(
    key: 'music-source',
    text: '${i18n.t('library.title')}: $label',
    icon: FluentIcons.library_24_regular,
    submenu: [
      MenuFlyoutItem(
        key: 'local',
        pendingText: i18n.t('nowPlaying.loading'),
        text: i18n.t('share.localSource'),
        icon: FluentIcons.hard_drive_24_regular,
        checked: share.selectedSource == 'local',
        onPressed: () => selectSource('local'),
      ),
      for (final device in share.peers.where(
        (device) => device.status == MusicPeerStatus.online,
      ))
        MenuFlyoutItem(
          key: device.id,
          pendingText: i18n.t('nowPlaying.loading'),
          text: device.name,
          checked: share.selectedSource == device.id,
          icon: musicDeviceIcon(
            deviceType: device.deviceType,
            isNas: device.nas != null,
          ),
          onPressed: () => selectSource(device.id),
        ),
      const MenuFlyoutItem.separator(key: 'source-actions'),
      MenuFlyoutItem(
        key: 'connect',
        text: i18n.t('share.connectComputer'),
        icon: FluentIcons.plug_connected_24_regular,
        onPressed: () => showMusicShareDialog(context),
      ),
      MenuFlyoutItem(
        key: 'manage',
        pendingText: i18n.t('nowPlaying.loading'),
        text: i18n.t('share.manageSharing'),
        icon: FluentIcons.share_screen_start_24_regular,
        onPressed:
            () => runMusicShareAction(context, () async {
              await share.startup;
              if (!share.server.running) await share.setSharing(true);
              if (context.mounted) await showMusicShareConnectionInfo(context);
            }),
      ),
      MenuFlyoutItem(
        key: 'authorized-devices',
        text: i18n.t('share.authorizedDevices'),
        icon: FluentIcons.desktop_24_regular,
        disabled: !share.initialized,
        onPressed: () => showMusicShareAuthorizedDevices(context),
      ),
    ],
  );
}
