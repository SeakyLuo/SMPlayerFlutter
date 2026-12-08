import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../library/ui/menu_flyout.dart';

const _popupMenuChannel = MethodChannel('smplayer_flutter/macos_popup_menu');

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

Future<void> detachMacosMiniToolbar() =>
    _popupMenuChannel.invokeMethod<void>('detachMiniToolbar');

Future<void> showMacosPopupMenu(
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

  final selection = await _popupMenuChannel.invokeMethod<int>('show', {
    'x': position.dx,
    'y': position.dy,
    'items': items.map(encode).toList(),
  });
  if (selection == null || !context.mounted) return;
  final item = actions[selection];
  final onPressedWithContext = item.onPressedWithContext;
  if (onPressedWithContext != null) {
    await onPressedWithContext(context);
  } else {
    await item.onPressed?.call();
  }
}
