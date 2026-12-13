import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../app/smplayer_glass.dart';
import '../app/smplayer_vector_icons.dart';
import '../app/text_icon_button.dart';
import '../i18n/app_i18n.dart';
import '../library/ui/command_bar.dart';
import '../library/ui/command_bar_colors.dart';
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
    toolbarChild: _ViewSegments(mode: mode, labels: labels, onChanged: select),
  );
}

class _ViewSegments extends StatelessWidget {
  const _ViewSegments({
    required this.mode,
    required this.labels,
    required this.onChanged,
  });

  final NowPlayingDisplayMode mode;
  final Map<NowPlayingDisplayMode, String> labels;
  final ValueChanged<NowPlayingDisplayMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final windows = theme.platform == TargetPlatform.windows;
    final colors = SmPlayerTextIconButtonColors.of(context);
    final foreground =
        windows ? colors.commandText : theme.colorScheme.onSurface;
    final thumb =
        windows
            ? ShapeDecoration(
              shape: _lightShape,
              color: dark ? const Color(0x1affffff) : const Color(0x12000000),
            )
            : (dark ? _darkThumb : _lightThumb);
    final segments = Container(
      decoration:
          windows
              ? BoxDecoration(
                color: colors.control,
                borderRadius: BorderRadius.circular(10),
              )
              : null,
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color:
              windows
                  ? colors.controlBorder
                  : (dark
                      ? CommandBarColors.actionNightBorder
                      : CommandBarColors.buttonBorder),
        ),
      ),
      padding: const EdgeInsets.all(3),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedAlign(
            duration:
                MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment:
                mode == NowPlayingDisplayMode.list
                    ? AlignmentDirectional.centerStart
                    : AlignmentDirectional.centerEnd,
            child: FractionallySizedBox(
              widthFactor: .5,
              heightFactor: 1,
              child: DecoratedBox(decoration: thumb),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final entry in labels.entries)
                Expanded(
                  child: IconButton(
                    tooltip: entry.value,
                    isSelected: mode == entry.key,
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      foregroundColor:
                          mode == entry.key
                              ? foreground
                              : foreground.withValues(alpha: .64),
                      overlayColor: foreground,
                      shape: dark && !windows ? _darkShape : _lightShape,
                    ),
                    onPressed: () => onChanged(entry.key),
                    icon:
                        entry.key == NowPlayingDisplayMode.list
                            ? const Icon(
                              FluentIcons.text_bullet_list_ltr_20_regular,
                              size: 20,
                            )
                            : const SmPlayerGalleryIcon(),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    if (windows) return SizedBox(width: 90, height: 40, child: segments);
    return SmPlayerGlass(
      width: 90,
      height: 40,
      shape: const LiquidRoundedRectangle(borderRadius: 10),
      useOwnLayer: true,
      child: segments,
    );
  }

  static const _lightShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
  );
  static const _darkRadius = BorderRadius.all(Radius.circular(7));
  static const _darkShape = RoundedRectangleBorder(borderRadius: _darkRadius);
  static const _lightThumb = ShapeDecoration(
    shape: _lightShape,
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0x88ffffff),
        Color(0x19333b42),
        Color(0x21333b42),
        Color(0x2e333b42),
      ],
      stops: [0, .05, .72, 1],
    ),
  );

  static const _darkThumb = ShapeDecoration(
    shape: RoundedRectangleBorder(
      borderRadius: _darkRadius,
      side: BorderSide(color: Colors.white12),
    ),
    color: Color(0x33ffffff),
    shadows: [
      BoxShadow(color: Color(0x20000000), blurRadius: 4, offset: Offset(0, 1)),
    ],
  );
}
