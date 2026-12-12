import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/undoable_notification.dart';
import '../platform/system_log.dart';
import '../i18n/app_i18n.dart';
import '../library/ui/menu_flyout.dart';
import 'music_share_dialog.dart';
import 'music_share_host_details.dart';
import 'music_share_models.dart';
import 'music_source_providers.dart';

Future<void> runMusicShareAction(
  BuildContext context,
  Future<void> Function() action, {
  bool showLoading = false,
  String failureMessageKey = 'share.connectionFailed',
}) async {
  final dismissLoading =
      showLoading
          ? showAppLoadingNotification(
            context.smPlayerI18n.t('nowPlaying.loading'),
          )
          : null;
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
  } finally {
    dismissLoading?.call();
  }
}

MenuFlyoutItem? buildMusicSourceMenuItem(
  BuildContext context, {
  Future<void> Function(String source)? onSelectSource,
}) {
  final share = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(musicShareProvider);
  if (share.peers.isEmpty && !share.sharing) return null;
  final i18n = context.smPlayerI18n;
  final peer =
      share.peers.where((peer) => peer.id == share.selectedSource).firstOrNull;
  final label = peer?.name ?? i18n.t('share.localSource');

  Future<void> selectSource(String source) => runMusicShareAction(
    context,
    showLoading: source != share.selectedSource,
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
          text: device.name,
          checked: share.selectedSource == device.id,
          icon: FluentIcons.desktop_24_regular,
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
        text: i18n.t('share.manageSharing'),
        icon: FluentIcons.share_screen_start_24_regular,
        onPressed:
            () => runMusicShareAction(context, () async {
              await withAppLoadingNotification(
                i18n.t('nowPlaying.loading'),
                () async {
                  await share.startup;
                  if (!share.server.running) await share.setSharing(true);
                },
              );
              if (context.mounted) await showMusicShareConnectionInfo(context);
            }),
      ),
    ],
  );
}
