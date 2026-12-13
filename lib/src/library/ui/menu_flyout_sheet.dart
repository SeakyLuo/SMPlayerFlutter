part of 'menu_flyout.dart';

Future<void> _showTouchMenu(
  BuildContext context,
  List<MenuFlyoutItem> items,
  ValueListenable<List<MenuFlyoutItem>>? updates,
  Future<List<MenuFlyoutItem>> Function()? load,
) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    clipBehavior: Clip.antiAlias,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _TouchMenuSheet(context, items, updates, load),
  );
}

class _TouchMenuSheet extends StatefulWidget {
  const _TouchMenuSheet(this.anchor, this.items, this.updates, this.load);
  final BuildContext anchor;
  final List<MenuFlyoutItem> items;
  final ValueListenable<List<MenuFlyoutItem>>? updates;
  final Future<List<MenuFlyoutItem>> Function()? load;

  @override
  State<_TouchMenuSheet> createState() => _TouchMenuSheetState();
}

class _TouchMenuSheetState extends State<_TouchMenuSheet> {
  final _levels = <(String, List<MenuFlyoutItem>)>[];
  final _active = ValueNotifier<int?>(null);
  List<MenuFlyoutItem>? _loaded;

  @override
  void initState() {
    super.initState();
    _openMenuFlyoutClosers.add(_close);
    widget.updates?.addListener(_refresh);
    if (widget.load != null) unawaited(_load());
  }

  Future<void> _load() async {
    var extra = const <MenuFlyoutItem>[];
    await runMusicShareAction(widget.anchor, () async {
      extra = await widget.load!();
    });
    if (!mounted) return;
    if (extra.isEmpty && widget.items.isEmpty) {
      _close();
    } else {
      setState(() => _loaded = [...extra, ...widget.items]);
    }
  }

  void _refresh() => setState(() {});

  void _close() {
    if (ModalRoute.of(context)!.isCurrent) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _openMenuFlyoutClosers.remove(_close);
    widget.updates?.removeListener(_refresh);
    _active.dispose();
    super.dispose();
  }

  void _back() => setState(() => _levels.removeLast());

  @override
  Widget build(BuildContext context) {
    final root = _levels.isEmpty;
    final items =
        root
            ? _loaded ?? widget.updates?.value ?? widget.items
            : _levels.last.$2;
    final icons = items.any(_menuFlyoutItemHasLeadingIcon);
    return PopScope(
      canPop: root,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _levels.isNotEmpty) _back();
      },
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.75,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!root)
                  Row(
                    children: [
                      BackButton(onPressed: _back),
                      Expanded(
                        child: Text(
                          _levels.last.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      CloseButton(onPressed: _close),
                    ],
                  ),
                if (root && widget.load != null && _loaded == null)
                  const LinearProgressIndicator(minHeight: 2),
                Flexible(
                  child: ListView.builder(
                    key: PageStorageKey(
                      [for (final level in _levels) level.$1].join('/'),
                    ),
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return _MenuFlyoutItemWidget(
                        key: ValueKey(item.key),
                        item: item,
                        itemIndex: index,
                        depth: _levels.length,
                        showLeadingIconSpace: icons,
                        activeItemIndexListenable: _active,
                        anchorContext: widget.anchor,
                        positionContext: context,
                        metrics: _MenuFlyoutMetrics.touch,
                        onClose: _close,
                        onItemEntered: (_) {},
                        onItemExited: (_) {},
                        onPassiveItemEntered: () {},
                        onSubmenuEntered:
                            ({
                              required itemIndex,
                              required triggerRect,
                              required items,
                            }) {},
                        pushSheet:
                            (title, children) =>
                                setState(() => _levels.add((title, children))),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
