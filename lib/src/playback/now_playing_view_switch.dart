import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';

import '../app/smplayer_vector_icons.dart';
import '../app/two_way_switch.dart';
import '../i18n/app_i18n.dart';
import '../library/ui/command_bar.dart';
import '../library/ui/menu_flyout.dart';
import '../settings/settings_model.dart' show NowPlayingDisplayMode;

CommandBarButton nowPlayingViewSwitch({
  required SmPlayerI18n i18n,
  required NowPlayingDisplayMode mode,
  required ValueChanged<NowPlayingDisplayMode> onChanged,
}) {
  final labels = {
    NowPlayingDisplayMode.list: i18n.t('local.viewList'),
    NowPlayingDisplayMode.gallery: i18n.t('nowPlaying.gallery'),
  };
  void select(NowPlayingDisplayMode next) {
    if (next != mode) onChanged(next);
  }

  return CommandBarButton(
    label: i18n.t('local.viewMode'),
    icon: FluentIcons.apps_list_detail_20_regular,
    overflowSubmenu: [
      for (final entry in labels.entries)
        MenuFlyoutItem(
          key: 'now-playing-view-${entry.key.name}',
          text: entry.value,
          checked: entry.key == mode,
          onPressed: () => select(entry.key),
        ),
    ],
    toolbarChild: TwoWaySwitch<NowPlayingDisplayMode>(
      width: 90,
      mode: mode,
      labels: labels,
      onChanged: select,
      icons: const {
        NowPlayingDisplayMode.list: Icon(
          FluentIcons.text_bullet_list_ltr_20_regular,
          size: 20,
        ),
        NowPlayingDisplayMode.gallery: SmPlayerGalleryIcon(),
      },
    ),
  );
}
