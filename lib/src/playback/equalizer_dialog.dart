import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluentui_system_icons/fluentui_system_icons.dart';

import '../app/input_dialog.dart';
import '../app/smplayer_switch.dart';
import '../app/text_icon_button.dart';

import '../app/undoable_notification.dart';
import '../i18n/app_i18n.dart';
import '../library/ui/menu_flyout.dart';
import '../library/ui/popup_dialog.dart';
import 'equalizer_controller.dart';

part 'equalizer_controls.dart';
part 'equalizer_presets.dart';

Future<void> showEqualizer(BuildContext context) async {
  final eq = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(equalizerProvider);
  await eq.ready;
  if (!context.mounted) return;
  if (!eq.loaded) {
    showAppNotification(
      context: context,
      message: context.smPlayerI18n.t('eq.storageError'),
    );
    return;
  }
  if (eq.dialogOpen) return;
  eq.dialogOpen = true;
  try {
    await showScopedPopupDialog<void>(
      context: context,
      builder: (_) => _EqualizerPanel(eq),
    );
  } finally {
    eq.dialogOpen = false;
  }
}

List<MenuFlyoutItem> equalizerPresetItems(
  EqualizerController eq,
  SmPlayerI18n i18n, {
  bool includeOff = false,
}) {
  MenuFlyoutItem choice(String key, String label) => MenuFlyoutItem(
    key: key,
    text: label,
    checked: (!includeOff || eq.enabled) && eq.preset == key,
    onPressed: () => eq.select(key),
  );
  return [
    if (includeOff)
      MenuFlyoutItem(
        key: 'off',
        text: i18n.t('common.close'),
        checked: !eq.enabled,
        onPressed: () => eq.toggle(false),
      ),
    choice('manual', i18n.t('eq.manual')),
    for (final name in eq.saved.keys) choice('user:$name', name),
    const MenuFlyoutItem.separator(key: 'builtins'),
    for (final key in equalizerPresets.keys) choice(key, i18n.t('eq.$key')),
  ];
}

class _EqualizerPanel extends StatelessWidget {
  const _EqualizerPanel(this.eq);
  final EqualizerController eq;

  @override
  Widget build(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final title = i18n.t('eq.title');
    final mobileTitle =
        (Platform.isAndroid || Platform.isIOS) &&
        MediaQuery.sizeOf(context).width <= popupDialogMobileBreakpoint;
    final toggle = ListenableBuilder(
      listenable: eq,
      builder:
          (context, _) => Semantics(
            label: title,
            child: SmPlayerSwitch(value: eq.enabled, onChanged: eq.toggle),
          ),
    );
    final save = ListenableBuilder(
      listenable: eq,
      builder: (anchor, _) {
        final editing = eq.editTarget != null;
        final label = i18n.t(editing ? 'settings.save' : 'eq.saveAs');
        final compact = MediaQuery.sizeOf(context).width < 370;
        return SmPlayerTextIconButtonTheme(
          colors: popupDialogActionButtonColors(
            PopupDialogColors.resolve(context),
            primary: true,
            destructive: false,
          ),
          child: SmPlayerTextIconButton(
            label: label,
            tooltip: label,
            icon: FluentIcons.save_20_regular,
            trailingIcon: editing ? FluentIcons.chevron_down_16_regular : null,
            showLabel: !compact,
            height: 36,
            minWidth: 40,
            maxWidth: editing ? 190 : 164,
            glassEnabled: false,
            onPressed: () {
              unawaited(_save(anchor));
            },
          ),
        );
      },
    );
    return PopupDialog(
      navLabel: title,
      navChildren: [
        if (!mobileTitle) ...[
          Expanded(
            child: Row(
              children: [
                Flexible(child: PopupDialogTitle(title)),
                const SizedBox(width: 12),
                toggle,
              ],
            ),
          ),
          save,
          const SizedBox(width: 8),
        ],
      ],
      mobileTitleActions: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          toggle,
          const SizedBox(width: 8),
          save,
          const SizedBox(width: 4),
        ],
      ),
      onClose: () => Navigator.of(context).pop(),
      width: 720,
      height: 796,
      child: Material(
        type: MaterialType.transparency,
        child: ListenableBuilder(
          listenable: eq,
          builder: (context, _) => _controls(context),
        ),
      ),
    );
  }

  Future<void> _save(BuildContext context) async {
    final target = eq.editTarget;
    if (target == null) return _name(context);
    final i18n = context.smPlayerI18n;
    final curve = eq.gains;
    await showMenuFlyout(
      context,
      layer: MenuFlyoutLayer.dialog,
      items: [
        MenuFlyoutItem(
          key: 'overwrite',
          text: i18n.t('eq.overwrite', {'name': target}),
          onPressed: () => eq.saveAs(target, 'manual', curve),
        ),
        MenuFlyoutItem(
          key: 'saveAs',
          text: i18n.t('eq.saveAs'),
          onPressed: () => _name(context),
        ),
      ],
    );
  }

  Future<void> _name(BuildContext context, {String? old}) async {
    final i18n = context.smPlayerI18n;
    final source = eq.preset;
    final curve = eq.gains;

    var value = old ?? '';
    while (context.mounted) {
      final name = await showSmPlayerInputDialog(
        context: context,
        i18n: i18n,
        title: i18n.t(old == null ? 'eq.saveAs' : 'playlists.rename'),
        defaultValue: value,
        fullscreenOnNarrow: old == null,
        placeholder: i18n.t('common.name'),
        confirmText: i18n.t('settings.save'),
      );
      if (name == null || name == old || !context.mounted) return;
      if (_validPresetName(eq, i18n, name, old: old)) {
        if (old == null) {
          eq.saveAs(name, source, curve);
        } else {
          eq.renamePreset(old, name);
        }
        return;
      }
      value = name;
      showAppNotification(context: context, message: i18n.t('eq.invalidName'));
    }
  }

  Future<void> _delete(BuildContext context, String name) async {
    final i18n = context.smPlayerI18n;

    final confirmed = await showSmPlayerConfirmDialog(
      context: context,
      i18n: i18n,
      title: i18n.t('common.delete'),
      message: i18n.t('eq.delete', {'name': name}),
      confirmText: i18n.t('common.delete'),
    );
    if (confirmed) eq.deletePreset(name);
  }

  Future<void> _manage(BuildContext context) async {
    final key = await showScopedPopupDialog<String>(
      context: context,
      builder:
          (dialog) => _PresetManager(
            eq,
            rename: (name) => _name(dialog, old: name),
            delete: (name) => _delete(dialog, name),
            create: () => _name(dialog),
          ),
    );
    if (key != null) eq.select(key);
  }

  Future<void> _presets(BuildContext context) {
    return showMenuFlyout(
      context,
      layer: MenuFlyoutLayer.dialog,
      scrollRoot: true,
      avoidPlayerBar: false,
      items: equalizerPresetItems(eq, context.smPlayerI18n),
    );
  }

  Widget _controls(BuildContext context) {
    final i18n = context.smPlayerI18n;
    return LayoutBuilder(
      builder: (context, box) {
        final inset = box.maxWidth < 450 ? 10.0 : 24.0;
        final height = (box.maxHeight - 520).clamp(155.0, 330.0);
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(inset, 8, inset, 20),
          child: Column(
            children: [
              _SectionTitle(
                i18n.t('eq.presets'),
                i18n.t('eq.manage'),
                FluentIcons.options_20_regular,
                () => unawaited(_manage(context)),
                open: _presets,
              ),
              const SizedBox(height: 4),
              _PresetStrip(eq),
              const SizedBox(height: 12),
              _SectionTitle(
                i18n.t('eq.bands'),
                i18n.t('common.reset'),
                FluentIcons.arrow_clockwise_20_regular,
                () => eq.adjust(0, equalizerPresets['flat']!),
              ),
              const SizedBox(height: 6),
              _EqualizerBank(eq, height),
              const SizedBox(height: 16),
              _DialGrid(eq),
            ],
          ),
        );
      },
    );
  }
}

class _DialGrid extends StatefulWidget {
  const _DialGrid(this.eq);
  final EqualizerController eq;

  @override
  State<_DialGrid> createState() => _DialGridState();
}

class _DialGridState extends State<_DialGrid> {
  static const dials = [
    ('low', 1, 4),
    ('vocal', 4, 8),
    ('high', 8, 11),
    ('preamp', 0, 1),
    ('reverb', reverbIndex, reverbIndex + 1),
    ('decay', decayIndex, decayIndex + 1),
  ];
  final keys = List.generate(
    dials.length,
    (_) => GlobalKey<_GainControlState>(),
  );

  Widget dial(int index) {
    final (label, start, end) = dials[index];
    return Expanded(
      child: _GainControl(
        widget.eq,
        start,
        end,
        context.smPlayerI18n.t('eq.$label'),
        key: keys[index],
        onMove: (direction) {
          final next = (index + direction) % dials.length;
          keys[next].currentState!.edit();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var start = 0; start < dials.length; start += 3)
        Row(children: [for (var i = start; i < start + 3; i++) dial(i)]),
    ],
  );
}
