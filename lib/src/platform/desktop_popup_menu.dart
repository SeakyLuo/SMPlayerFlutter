import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../library/ui/menu_flyout.dart';
import '../remote/music_source_selector.dart';

const _popupMenuChannel = MethodChannel('smplayer_flutter/macos_popup_menu');
const _windowsDesktopFeatures = MethodChannel(
  'smplayer_flutter/desktop_features',
);

Future<double> attachMacosMiniToolbar({
  required double width,
  required double height,
  required double right,
}) async {
  return (await _popupMenuChannel.invokeMethod<double>('attachMiniToolbar', {
    'width': width,
    'height': height,
    'right': right,
  }))!;
}

Future<void> setMacosMiniToolbarVisible(bool visible) =>
    _popupMenuChannel.invokeMethod<void>('setMiniToolbarVisible', visible);

Future<void> detachMacosMiniToolbar() =>
    _popupMenuChannel.invokeMethod<void>('detachMiniToolbar');

Future<void> showDesktopPopupMenu(
  BuildContext context, {
  required Offset position,
  required List<MenuFlyoutItem> items,
}) async {
  final actions = <MenuFlyoutItem>[];

  Map<String, Object> encode(MenuFlyoutItem item) {
    if (item.separator) return {'separator': true};
    final entry = <String, Object>{
      'title': item.text,
      'enabled': !item.disabled,
      'checked': item.checked,
    };
    if (item.submenu.isNotEmpty) {
      entry['children'] = item.submenu.map(encode).toList();
    } else {
      entry['action'] = actions.length;
      actions.add(item);
    }
    return entry;
  }

  await runMusicShareAction(
    context,
    failureMessageKey: 'song.updateFailed',
    () async {
      final arguments = {
        'x': position.dx,
        'y': position.dy,
        'items': items.map(encode).toList(),
      };
      final selection =
          await (Platform.isWindows
              ? _windowsDesktopFeatures.invokeMethod<int>(
                'showPopupMenu',
                arguments,
              )
              : _popupMenuChannel.invokeMethod<int>('show', arguments));
      if (selection == null || !context.mounted) return;
      final item = actions[selection];
      if (item.onPressedWithContext case final onPressed?) {
        await onPressed(context);
      } else {
        await item.onPressed?.call();
      }
    },
  );
}
