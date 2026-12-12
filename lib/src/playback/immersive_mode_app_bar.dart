import 'dart:io';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:smplayer_flutter/src/app/text_icon_button.dart';
import 'package:smplayer_flutter/src/app/duo_shell_layout.dart';
import 'package:smplayer_flutter/src/app/smplayer_glass.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_constants.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_theme.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_top_button_style.dart';

class ImmersiveModeAppBar extends StatelessWidget {
  const ImmersiveModeAppBar({
    super.key,
    required this.i18n,
    required this.opacity,
    required this.enabled,
    required this.playlistOpen,
    required this.onClose,
    required this.onTogglePlaylist,
    this.duoBar,
  });

  final SmPlayerI18n i18n;
  final Animation<double> opacity;
  final bool enabled;
  final bool playlistOpen;
  final VoidCallback onClose;
  final VoidCallback onTogglePlaylist;
  final DuoTrailingBar? duoBar;

  @override
  Widget build(BuildContext context) {
    final mobile = Platform.isAndroid || Platform.isIOS;
    final topInset = mobile ? 8.0 : immersiveModeTopButtonTopInset;
    final immersiveColors = ImmersiveModeThemeColors.of(context);
    if (duoBar case final bar? when bar.compact) {
      const buttonSize = 40.0;
      const groupInset = 4.0;
      return Positioned(
        top: bar.top,
        right: DuoRailMetrics.rightInset,
        width: bar.width,
        child: _transition(
          Center(
            child: NativeGlassSurface(
              borderRadius: buttonSize / 2 + groupInset,
              child: Padding(
                padding: const EdgeInsets.all(groupInset),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: DuoRailMetrics.spacing,
                  children: [
                    SizedBox.square(
                      dimension: buttonSize,
                      child: IconButton(
                        color: immersiveColors.text,
                        tooltip: i18n.t('sidebar.back'),
                        onPressed: enabled ? onClose : null,
                        icon: const Icon(
                          FluentIcons.arrow_left_24_regular,
                          key: ValueKey('ImmersiveMode.BackIcon'),
                        ),
                      ),
                    ),
                    SizedBox.square(
                      dimension: buttonSize,
                      child: IconButton(
                        color: immersiveColors.text,
                        tooltip: i18n.t('common.nowPlaying'),
                        onPressed: enabled ? onTogglePlaylist : null,
                        icon: const Icon(
                          nowPlayingQueueIcon,
                          key: ValueKey('ImmersiveMode.QueueIcon'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final topButtonColors = immersiveModeTopButtonColors(
      context,
      immersiveColors,
    );
    final glassSettings = immersiveModeTopButtonGlassSettingsFor(
      immersiveColors,
    );
    return _transition(
      SizedBox(
        width: double.infinity,
        height: mobile ? 58 : immersiveModeAppBarHeight,
        child: Stack(
          children: [
            Positioned(
              top: topInset,
              left: immersiveModeTopButtonEdgeInset,
              child: SmPlayerTextIconButtonTheme(
                colors: topButtonColors,
                child: SmPlayerTextIconButton(
                  tooltip: i18n.t('sidebar.back'),
                  label: i18n.t('sidebar.back'),
                  tooltipEnabled: false,
                  showLabel: false,
                  borderRadius: 12,
                  glassSettings: glassSettings,
                  onPressed: enabled ? onClose : null,
                  iconWidget: const Icon(
                    FluentIcons.arrow_left_24_regular,
                    key: ValueKey('ImmersiveMode.BackIcon'),
                  ),
                ),
              ),
            ),
            Positioned(
              top: topInset,
              right: immersiveModeTopButtonEdgeInset + (duoBar?.width ?? 0),
              child: SmPlayerTextIconButtonTheme(
                colors: topButtonColors,
                child: SmPlayerTextIconButton(
                  active: playlistOpen,
                  tooltip: i18n.t('common.nowPlaying'),
                  label: i18n.t('common.nowPlaying'),
                  tooltipEnabled: false,
                  borderRadius: 12,
                  glassSettings: glassSettings,
                  onPressed: enabled ? onTogglePlaylist : null,
                  iconWidget: const Icon(
                    nowPlayingQueueIcon,
                    key: ValueKey('ImmersiveMode.QueueIcon'),
                  ),
                  child: Text(
                    key: const ValueKey('ImmersiveMode.QueueLabel'),
                    i18n.t('common.nowPlaying'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _transition(Widget child) => FadeTransition(
    opacity: opacity,
    child: ExcludeFocus(excluding: !enabled, child: child),
  );
}
