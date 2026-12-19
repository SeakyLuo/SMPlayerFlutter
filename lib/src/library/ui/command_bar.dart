import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:smplayer_flutter/src/app/smplayer_vector_icons.dart';
import 'package:smplayer_flutter/src/app/text_icon_button.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/ui/command_bar_colors.dart';
import 'package:smplayer_flutter/src/library/ui/menu_flyout.dart';

part 'command_bar_style.dart';

enum CommandBarStyleVariant { standard, appBar, headeredPlaylist }

enum CommandBarPrimaryAlignment { start, end, center }

enum CommandBarContentSizing { flexible, intrinsic }

class CommandBar extends StatefulWidget {
  const CommandBar({
    super.key,
    this.content,
    this.contentSizing = CommandBarContentSizing.flexible,
    this.style = CommandBarStyleVariant.standard,
    this.dynamicOverflow = true,
    this.overflowReserve = 0,
    this.overflowItems = const [],
    this.overflowLabel,
    this.primaryAlignment = CommandBarPrimaryAlignment.end,
    required this.children,
  });

  final Widget? content;
  final CommandBarContentSizing contentSizing;
  final CommandBarStyleVariant style;
  final bool dynamicOverflow;
  final double overflowReserve;
  final List<MenuFlyoutItem> overflowItems;
  final String? overflowLabel;
  final CommandBarPrimaryAlignment primaryAlignment;
  final List<Widget> children;

  @override
  State<CommandBar> createState() => _CommandBarState();
}

class _CommandBarState extends State<CommandBar> {
  late List<GlobalKey> _itemKeys;
  final _moreKey = GlobalKey();
  var _itemWidths = <double>[];
  double? _measuredMoreWidth;
  var _measureScheduled = false;

  @override
  void initState() {
    super.initState();
    _itemKeys = _newItemKeys(widget.children.length);
    _itemWidths = List.filled(widget.children.length, 0);
  }

  @override
  void didUpdateWidget(covariant CommandBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.children.length != widget.children.length) {
      _itemKeys = _newItemKeys(widget.children.length);
      _itemWidths = List.filled(widget.children.length, 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width <= 720;
    final style = switch (widget.style) {
      CommandBarStyleVariant.standard => _CommandBarStyleData.standard(
        compact: compact,
      ),
      CommandBarStyleVariant.appBar => _CommandBarStyleData.appBar(
        Theme.of(context).brightness,
      ),
      CommandBarStyleVariant.headeredPlaylist =>
        _CommandBarStyleData.headeredPlaylist(compact: compact),
    };
    final shrinkWrapAppBarActions =
        widget.style == CommandBarStyleVariant.appBar &&
        widget.content == null &&
        widget.primaryAlignment == CommandBarPrimaryAlignment.end;
    _scheduleMeasure();
    if (shrinkWrapAppBarActions) {
      return _buildShrinkWrappedAppBarActions(style);
    }
    final contentWidget =
        widget.content == null
            ? null
            : Padding(
              padding: EdgeInsets.symmetric(
                horizontal: style.contentHorizontalPadding,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: widget.content!,
              ),
            );
    final toolbar = ConstrainedBox(
      constraints: BoxConstraints(minHeight: style.toolbarMinHeight),
      child: Padding(
        padding: style.toolbarPadding,
        child: _CommandBarStyleScope(
          data: style,
          child: _CommandBarTextIconTheme(
            enabled: true,
            style: style,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (contentWidget != null)
                  if (widget.contentSizing == CommandBarContentSizing.intrinsic)
                    contentWidget
                  else
                    Flexible(fit: FlexFit.loose, child: contentWidget),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final maxWidth =
                          constraints.maxWidth.isFinite &&
                                  constraints.maxWidth > 0
                              ? constraints.maxWidth
                              : MediaQuery.sizeOf(context).width;
                      final overflow = _resolveCommandBarOverflow(
                        context: context,
                        maxWidth: maxWidth,
                        dynamicOverflow: widget.dynamicOverflow,
                        overflowReserve: widget.overflowReserve,
                        overflowItems: widget.overflowItems,
                        children: widget.children,
                        measuredItemWidths: _itemWidths,
                        measuredMoreWidth: _measuredMoreWidth,
                      );
                      final overflowMenuItems = [
                        for (final entry in overflow.overflowedChildren)
                          _toMenuFlyoutItem(context, entry.$2, entry.$1),
                        ...widget.overflowItems,
                      ];
                      final toolbarWidth =
                          shrinkWrapAppBarActions
                              ? _commandBarVisibleWidth(
                                context: context,
                                children: widget.children,
                                overflowedIndexes: {
                                  for (final entry
                                      in overflow.overflowedChildren)
                                    entry.$1,
                                },
                                measuredItemWidths: _itemWidths,
                                includeMoreButton: overflowMenuItems.isNotEmpty,
                                measuredMoreWidth: _measuredMoreWidth,
                              ).clamp(0.0, maxWidth).toDouble()
                              : maxWidth;
                      final moreButtonWidth =
                          (_measuredMoreWidth ?? style.iconOnlyOuterWidth)
                              .clamp(0.0, toolbarWidth)
                              .toDouble();
                      final measurementLayer = Positioned(
                        left: -100000,
                        top: 0,
                        height: style.visibleRowHeight,
                        child: Offstage(
                          child: SizedBox(
                            height: style.visibleRowHeight,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (
                                  var index = 0;
                                  index < widget.children.length;
                                  index += 1
                                )
                                  KeyedSubtree(
                                    key: _itemKeys[index],
                                    child: widget.children[index],
                                  ),
                                KeyedSubtree(
                                  key: _moreKey,
                                  child: CommandBarButton(
                                    iconWidget:
                                        const SmPlayerMoreHorizontalIcon(),
                                    label: widget.overflowLabel ?? 'More',
                                    showLabel: false,
                                    canOverflow: false,
                                    onPressed: () {},
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );

                      Widget moreButton() {
                        return SizedBox(
                          width: moreButtonWidth,
                          child: _CommandBarMoreButton(
                            label: widget.overflowLabel ?? 'More',
                            items: overflowMenuItems,
                          ),
                        );
                      }

                      Widget visibleRow({required bool includeMore}) {
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final child in overflow.visibleChildren) child,
                            if (includeMore && overflowMenuItems.isNotEmpty)
                              moreButton(),
                          ],
                        );
                      }

                      final primaryRow =
                          widget.primaryAlignment !=
                                  CommandBarPrimaryAlignment.end
                              ? ClipRect(
                                child: Align(
                                  alignment:
                                      widget.primaryAlignment ==
                                              CommandBarPrimaryAlignment.center
                                          ? Alignment.center
                                          : Alignment.centerLeft,
                                  child: OverflowBox(
                                    minWidth: 0,
                                    maxWidth: double.infinity,
                                    minHeight: 0,
                                    maxHeight: style.visibleRowHeight,
                                    alignment:
                                        widget.primaryAlignment ==
                                                CommandBarPrimaryAlignment
                                                    .center
                                            ? Alignment.center
                                            : Alignment.centerLeft,
                                    child: visibleRow(includeMore: true),
                                  ),
                                ),
                              )
                              : Row(
                                mainAxisSize: MainAxisSize.max,
                                mainAxisAlignment: style.primaryAlignment,
                                children: [
                                  Expanded(
                                    child: ClipRect(
                                      child: Align(
                                        alignment: style.visibleAlignment,
                                        child: OverflowBox(
                                          minWidth: 0,
                                          maxWidth: double.infinity,
                                          minHeight: 0,
                                          maxHeight: style.visibleRowHeight,
                                          alignment: style.visibleAlignment,
                                          child: visibleRow(includeMore: false),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (overflowMenuItems.isNotEmpty)
                                    moreButton(),
                                ],
                              );

                      return SizedBox(
                        width: toolbarWidth,
                        height: style.visibleRowHeight,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [measurementLayer, primaryRow],
                        ),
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
    return toolbar;
  }

  Widget _buildShrinkWrappedAppBarActions(_CommandBarStyleData style) {
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: style.toolbarMinHeight),
      child: Padding(
        padding: style.toolbarPadding,
        child: _CommandBarStyleScope(
          data: style,
          child: _CommandBarTextIconTheme(
            enabled: true,
            style: style,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxWidth =
                    constraints.maxWidth.isFinite && constraints.maxWidth > 0
                        ? constraints.maxWidth
                        : MediaQuery.sizeOf(context).width;
                final overflow = _resolveCommandBarOverflow(
                  context: context,
                  maxWidth: maxWidth,
                  dynamicOverflow: widget.dynamicOverflow,
                  overflowReserve: widget.overflowReserve,
                  overflowItems: widget.overflowItems,
                  children: widget.children,
                  measuredItemWidths: _itemWidths,
                  measuredMoreWidth: _measuredMoreWidth,
                );
                final overflowMenuItems = [
                  for (final entry in overflow.overflowedChildren)
                    _toMenuFlyoutItem(context, entry.$2, entry.$1),
                  ...widget.overflowItems,
                ];
                final toolbarWidth =
                    _commandBarVisibleWidth(
                      context: context,
                      children: widget.children,
                      overflowedIndexes: {
                        for (final entry in overflow.overflowedChildren)
                          entry.$1,
                      },
                      measuredItemWidths: _itemWidths,
                      includeMoreButton: overflowMenuItems.isNotEmpty,
                      measuredMoreWidth: _measuredMoreWidth,
                    ).clamp(0.0, maxWidth).toDouble();
                final moreButtonWidth =
                    (_measuredMoreWidth ?? style.iconOnlyOuterWidth)
                        .clamp(0.0, toolbarWidth)
                        .toDouble();
                final measurementLayer = Positioned(
                  left: -100000,
                  top: 0,
                  height: style.visibleRowHeight,
                  child: Offstage(
                    child: SizedBox(
                      height: style.visibleRowHeight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (
                            var index = 0;
                            index < widget.children.length;
                            index += 1
                          )
                            KeyedSubtree(
                              key: _itemKeys[index],
                              child: widget.children[index],
                            ),
                          KeyedSubtree(
                            key: _moreKey,
                            child: CommandBarButton(
                              iconWidget: const SmPlayerMoreHorizontalIcon(),
                              label: widget.overflowLabel ?? 'More',
                              showLabel: false,
                              canOverflow: false,
                              onPressed: () {},
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );

                Widget moreButton() {
                  return SizedBox(
                    width: moreButtonWidth,
                    child: _CommandBarMoreButton(
                      label: widget.overflowLabel ?? 'More',
                      items: overflowMenuItems,
                    ),
                  );
                }

                Widget visibleRow({required bool includeMore}) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final child in overflow.visibleChildren) child,
                      if (includeMore && overflowMenuItems.isNotEmpty)
                        moreButton(),
                    ],
                  );
                }

                return SizedBox(
                  width: toolbarWidth,
                  height: style.visibleRowHeight,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      measurementLayer,
                      Row(
                        mainAxisSize: MainAxisSize.max,
                        mainAxisAlignment: style.primaryAlignment,
                        children: [
                          Expanded(
                            child: ClipRect(
                              child: Align(
                                alignment: style.visibleAlignment,
                                child: OverflowBox(
                                  minWidth: 0,
                                  maxWidth: double.infinity,
                                  minHeight: 0,
                                  maxHeight: style.visibleRowHeight,
                                  alignment: style.visibleAlignment,
                                  child: visibleRow(includeMore: false),
                                ),
                              ),
                            ),
                          ),
                          if (overflowMenuItems.isNotEmpty) moreButton(),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  List<GlobalKey> _newItemKeys(int length) {
    return List.generate(length, (_) => GlobalKey());
  }

  void _scheduleMeasure() {
    if (_measureScheduled) {
      return;
    }
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) {
        return;
      }
      final nextWidths = [
        for (final key in _itemKeys) _renderBoxWidth(key) ?? 0,
      ];
      final nextMoreWidth = _renderBoxWidth(_moreKey);
      if (_doubleListsEqual(_itemWidths, nextWidths) &&
          _measuredMoreWidth == nextMoreWidth) {
        return;
      }
      setState(() {
        _itemWidths = nextWidths;
        _measuredMoreWidth = nextMoreWidth;
      });
    });
  }

  double? _renderBoxWidth(GlobalKey key) {
    final renderObject = key.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) {
      return null;
    }
    return renderObject.size.width.ceilToDouble();
  }

  bool _doubleListsEqual(List<double> left, List<double> right) {
    if (left.length != right.length) {
      return false;
    }
    for (var index = 0; index < left.length; index += 1) {
      if (left[index] != right[index]) {
        return false;
      }
    }
    return true;
  }
}

class CommandBarButton extends StatefulWidget {
  const CommandBarButton({
    super.key,
    required this.label,
    this.toolbarChild,
    this.icon,
    this.iconWidget,
    this.useShuffleIcon = false,
    this.active = false,
    this.activeSurface = true,
    this.activeMatchesHover = false,
    this.canOverflow = true,
    this.disabled = false,
    this.loading = false,
    this.loadingProgress,
    this.showOverflowLoading = false,
    this.overflowSubmenu = const [],
    this.showLabel = true,
    this.minWidth,
    this.maxWidth,
    this.horizontalPadding,
    this.onOverflowPressed,
    this.onOverflowPressedWithContext,
    this.onPressed,
    this.onPressedWithContext,
    this.tooltip,
  });

  final Widget? toolbarChild;
  final IconData? icon;
  final Widget? iconWidget;
  final bool useShuffleIcon;
  final String label;
  final bool active;
  final bool activeSurface;
  final bool activeMatchesHover;
  final bool canOverflow;
  final bool disabled;
  final bool loading;
  final ValueListenable<double?>? loadingProgress;
  final bool showOverflowLoading;
  final List<MenuFlyoutItem> overflowSubmenu;
  final bool showLabel;
  final double? minWidth;
  final double? maxWidth;
  final double? horizontalPadding;
  final FutureOr<void> Function()? onOverflowPressed;
  final FutureOr<void> Function(BuildContext context)?
  onOverflowPressedWithContext;
  final FutureOr<void> Function()? onPressed;
  final FutureOr<void> Function(BuildContext context)? onPressedWithContext;
  final String? tooltip;

  double _iconSize(_CommandBarStyleData style) => switch (iconWidget) {
    ShuffleIcon(:final size) => size,
    _ => style.iconSize,
  };

  @override
  State<CommandBarButton> createState() => _CommandBarButtonState();
}

class _CommandBarButtonState extends State<CommandBarButton> {
  @override
  Widget build(BuildContext context) {
    final style = _CommandBarStyleScope.of(context);
    final toolbarChild = widget.toolbarChild;
    if (toolbarChild != null) {
      return Padding(padding: style.buttonMargin, child: toolbarChild);
    }
    final loadingProgress = widget.loadingProgress;
    if (loadingProgress != null) {
      return ValueListenableBuilder<double?>(
        valueListenable: loadingProgress,
        builder: (context, progress, child) {
          return _buildButton(style, progress);
        },
      );
    }
    return _buildButton(style, null);
  }

  Widget _buildButton(_CommandBarStyleData style, double? progress) {
    return Padding(
      padding: style.buttonMargin,
      child: SmPlayerTextIconButton(
        icon: widget.icon,
        iconWidget: widget.iconWidget,
        loading: widget.loading,
        loadingProgress: progress,
        label: widget.label,
        active: widget.active,
        activeSurface: widget.activeSurface,
        activeMatchesHover: widget.activeMatchesHover,
        disabled: widget.disabled,
        showLabel: widget.showLabel,
        tooltip: widget.tooltip ?? (widget.showLabel ? null : widget.label),
        minWidth: widget.minWidth ?? style.minWidth,
        maxWidth: widget.maxWidth ?? style.maxWidth,
        height: style.minHeight,
        horizontalPadding: widget.horizontalPadding ?? style.horizontalPadding,
        iconSize: widget._iconSize(style),
        iconGap: style.iconGap,
        opacityWhenDisabled: style.disabledOpacity,
        borderRadius: style.borderRadius,
        fontSize: style.fontSize,
        fontWeight: style.fontWeight,
        fontVariations: style.fontVariations,
        onPressed:
            widget.onPressedWithContext != null
                ? () => widget.onPressedWithContext!(context)
                : widget.onPressed,
      ),
    );
  }
}

class _CommandBarMoreButton extends StatelessWidget {
  const _CommandBarMoreButton({required this.label, required this.items});

  final String label;
  final List<MenuFlyoutItem> items;

  @override
  Widget build(BuildContext context) {
    return CommandBarButton(
      key: const ValueKey('CommandBar.MoreButton'),
      iconWidget: const SmPlayerMoreHorizontalIcon(),
      label: label,
      showLabel: false,
      canOverflow: false,
      onPressedWithContext: (buttonContext) {
        showMenuFlyout(buttonContext, items: items);
      },
    );
  }
}

class _CommandBarOverflowResult {
  const _CommandBarOverflowResult({
    required this.visibleChildren,
    required this.overflowedChildren,
  });

  final List<Widget> visibleChildren;
  final List<(int, CommandBarButton)> overflowedChildren;
}

_CommandBarOverflowResult _resolveCommandBarOverflow({
  required BuildContext context,
  required double maxWidth,
  required bool dynamicOverflow,
  required double overflowReserve,
  required List<MenuFlyoutItem> overflowItems,
  required List<Widget> children,
  required List<double> measuredItemWidths,
  required double? measuredMoreWidth,
}) {
  if (!dynamicOverflow || maxWidth.isInfinite || maxWidth <= 0) {
    return _CommandBarOverflowResult(
      visibleChildren: children,
      overflowedChildren: const [],
    );
  }

  final itemWidths =
      children.indexed
          .map(
            (entry) =>
                measuredItemWidths.length > entry.$1 &&
                        measuredItemWidths[entry.$1] > 0
                    ? measuredItemWidths[entry.$1]
                    : _estimateCommandBarItemWidth(context, entry.$2),
          )
          .toList();
  final style = _CommandBarStyleScope.of(context);
  final availableWidth = (maxWidth - overflowReserve).clamp(0, maxWidth);
  final moreWidth = measuredMoreWidth ?? style.iconOnlyOuterWidth;
  final overflowedIndexes = <int>{};
  var totalWidth = itemWidths.fold<double>(
    0,
    (total, width) => total + width + _commandBarItemGap,
  );
  final reservedMoreWidth =
      overflowItems.isNotEmpty || totalWidth > availableWidth ? moreWidth : 0;

  final overflowableIndexes = [
    for (var index = 0; index < children.length; index += 1)
      if (children[index] is CommandBarButton &&
          (children[index] as CommandBarButton).canOverflow)
        index,
  ];

  for (final index in overflowableIndexes.reversed) {
    if (totalWidth + reservedMoreWidth <= availableWidth) {
      break;
    }

    overflowedIndexes.add(index);
    totalWidth -= itemWidths[index] + _commandBarItemGap;
  }

  return _CommandBarOverflowResult(
    visibleChildren: [
      for (var index = 0; index < children.length; index += 1)
        if (!overflowedIndexes.contains(index)) children[index],
    ],
    overflowedChildren: [
      for (var index = 0; index < children.length; index += 1)
        if (overflowedIndexes.contains(index))
          (index, children[index] as CommandBarButton),
    ],
  );
}

double _commandBarVisibleWidth({
  required BuildContext context,
  required List<Widget> children,
  required Set<int> overflowedIndexes,
  required List<double> measuredItemWidths,
  required bool includeMoreButton,
  required double? measuredMoreWidth,
}) {
  final style = _CommandBarStyleScope.of(context);
  var width = 0.0;
  for (var index = 0; index < children.length; index += 1) {
    if (overflowedIndexes.contains(index)) {
      continue;
    }
    width +=
        measuredItemWidths.length > index && measuredItemWidths[index] > 0
            ? measuredItemWidths[index]
            : _estimateCommandBarItemWidth(context, children[index]);
  }
  if (includeMoreButton) {
    width += measuredMoreWidth ?? style.iconOnlyOuterWidth;
  }
  return width;
}

MenuFlyoutItem _toMenuFlyoutItem(
  BuildContext context,
  CommandBarButton button,
  int overflowIndex,
) {
  final hasSubmenu = !button.disabled && button.overflowSubmenu.isNotEmpty;
  return MenuFlyoutItem(
    key: 'commandbar-overflow-$overflowIndex',
    text: button.label,
    pendingText:
        button.showOverflowLoading
            ? context.smPlayerI18n.t('nowPlaying.loading')
            : null,
    icon: button.icon,
    useShuffleIcon: button.useShuffleIcon,
    disabled: button.disabled,
    submenu: hasSubmenu ? button.overflowSubmenu : const [],
    onPressedWithContext:
        button.disabled || hasSubmenu
            ? null
            : button.onOverflowPressedWithContext ??
                (button.onOverflowPressed == null
                    ? button.onPressedWithContext ??
                        (button.onPressed == null
                            ? null
                            : (_) => button.onPressed!())
                    : (_) => button.onOverflowPressed!()),
  );
}

double _estimateCommandBarItemWidth(BuildContext context, Widget child) {
  if (child is! CommandBarButton || child.toolbarChild != null) {
    return 80;
  }

  final style = _CommandBarStyleScope.of(context);
  if (!child.showLabel) {
    return style.iconOnlyOuterWidth;
  }

  final labelPainter = TextPainter(
    text: TextSpan(
      text: child.label,
      style: TextStyle(
        fontSize: style.fontSize,
        fontWeight: style.fontWeight,
        fontVariations: const [FontVariation.weight(650)],
      ),
    ),
    maxLines: 1,
    textDirection: Directionality.of(context),
  )..layout();
  final labelWidth = labelPainter.width;
  return (child._iconSize(style) +
          style.iconGap +
          labelWidth +
          style.horizontalPadding * 2 +
          style.buttonMargin.horizontal)
      .ceilToDouble();
}

const _commandBarItemGap = 0.0;
