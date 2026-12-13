part of 'settings_page.dart';

class SelectSettingOption<T> {
  const SelectSettingOption({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final IconData? icon;
}

class SelectSettingRow<T> extends StatelessWidget {
  const SelectSettingRow({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChange,
    this.searchable = false,
    this.searchPlaceholder,
    this.emptyLabel,
  });

  final String label;
  final T value;
  final List<SelectSettingOption<T>> options;
  final ValueChanged<T> onChange;
  final bool searchable;
  final String? searchPlaceholder;
  final String? emptyLabel;

  @override
  Widget build(BuildContext context) {
    return _InlineSelectSettingRow<T>(
      label: label,
      value: value,
      options: options,
      searchable: searchable,
      searchPlaceholder: searchPlaceholder,
      emptyLabel: emptyLabel,
      onChange: onChange,
    );
  }
}

class _InlineSelectSettingRow<T> extends StatelessWidget {
  const _InlineSelectSettingRow({
    required this.label,
    required this.value,
    required this.options,
    required this.searchable,
    required this.searchPlaceholder,
    required this.emptyLabel,
    required this.onChange,
  });

  final String label;
  final T value;
  final List<SelectSettingOption<T>> options;
  final bool searchable;
  final String? searchPlaceholder;
  final String? emptyLabel;
  final ValueChanged<T> onChange;

  @override
  Widget build(BuildContext context) {
    return _SettingsRowFrame(
      label: label,
      controlWidth: 210,
      child: _SettingsSelectControl<T>(
        value: value,
        options: options,
        searchable: searchable,
        searchPlaceholder: searchPlaceholder,
        emptyLabel: emptyLabel,
        onChange: onChange,
      ),
    );
  }
}

class _SettingsSelectControl<T> extends StatefulWidget {
  const _SettingsSelectControl({
    required this.value,
    required this.options,
    required this.onChange,
    this.searchable = false,
    this.searchPlaceholder,
    this.emptyLabel,
    this.width,
    this.height = 38,
    this.borderRadius = 8,
    this.horizontalPadding = 12,
    this.fontWeight = FontWeight.w600,
  });

  final T value;
  final List<SelectSettingOption<T>> options;
  final ValueChanged<T> onChange;
  final bool searchable;
  final String? searchPlaceholder;
  final String? emptyLabel;
  final double? width;
  final double height;
  final double borderRadius;
  final double horizontalPadding;
  final FontWeight fontWeight;

  @override
  State<_SettingsSelectControl<T>> createState() =>
      _SettingsSelectControlState<T>();
}

class _SettingsSelectControlState<T> extends State<_SettingsSelectControl<T>> {
  final _link = LayerLink();
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  BuildContext? _targetContext;
  OverlayEntry? _overlayEntry;
  var _open = false;
  var _openUpward = false;
  var _query = '';
  double? _dropdownMaxHeight;

  @override
  void dispose() {
    _removeOverlay();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = SettingsPageColors.of(context);
    final selectedOption = widget.options.firstWhere(
      (option) => option.value == widget.value,
    );
    return CompositedTransformTarget(
      link: _link,
      child: Builder(
        builder: (targetContext) {
          _targetContext = targetContext;
          return SizedBox(
            width: widget.width,
            height:
                mobileControls(context)
                    ? math.max(44.0, widget.height)
                    : widget.height,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                backgroundColor:
                    _open ? colors.selectOpenSurface : colors.inputSurface,
                foregroundColor:
                    _open ? colors.accentStrong : colors.textStrong,
                side: BorderSide(
                  color: _open ? colors.selectOpenBorder : colors.inputBorder,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(widget.borderRadius),
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: widget.horizontalPadding,
                ),
              ),
              onPressed: _toggleOpen,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      selectedOption.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: widget.fontWeight,
                      ),
                    ),
                  ),
                  Icon(
                    _open
                        ? FluentIcons.chevron_up_20_regular
                        : FluentIcons.chevron_down_20_regular,
                    size: 16,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _toggleOpen() {
    if (mobileControls(context)) {
      _openTouchOptions();
      return;
    }
    if (_open) {
      _close();
      return;
    }
    final geometry = _dropdownGeometry();
    setState(() {
      _open = true;
      _openUpward = geometry.openUpward;
      _dropdownMaxHeight = geometry.maxHeight;
    });
    _showOverlay();
  }

  Future<void> _openTouchOptions() async {
    final options = widget.options;
    var visible = options;
    final selected = await showModalBottomSheet<SelectSettingOption<T>>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (context) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: StatefulBuilder(
              builder:
                  (context, update) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.searchable)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: TextField(
                            decoration: InputDecoration(
                              hintText: widget.searchPlaceholder,
                              prefixIcon: const Icon(Icons.search),
                            ),
                            onChanged: (value) {
                              final query = value.toLowerCase();
                              update(
                                () =>
                                    visible =
                                        options
                                            .where(
                                              (option) => option.label
                                                  .toLowerCase()
                                                  .contains(query),
                                            )
                                            .toList(),
                              );
                            },
                          ),
                        ),
                      Flexible(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: MediaQuery.sizeOf(context).height * 0.65,
                          ),
                          child:
                              visible.isEmpty
                                  ? Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Text(widget.emptyLabel ?? ''),
                                  )
                                  : ListView.builder(
                                    padding: const EdgeInsets.all(8),
                                    shrinkWrap: true,
                                    itemCount: visible.length,
                                    itemBuilder: (context, index) {
                                      final option = visible[index];
                                      return _SettingsSelectOptionButton(
                                        selected: option.value == widget.value,
                                        label: option.label,
                                        icon: option.icon,
                                        reserveLeading: true,
                                        onPressed:
                                            () => Navigator.of(
                                              context,
                                            ).pop(option),
                                      );
                                    },
                                  ),
                        ),
                      ),
                    ],
                  ),
            ),
          ),
        );
      },
    );
    if (mounted && selected != null) widget.onChange(selected.value);
  }

  void _showOverlay() {
    _removeOverlay();
    _overlayEntry = OverlayEntry(builder: _buildOverlay);
    Overlay.of(context, rootOverlay: true).insert(_overlayEntry!);
  }

  Widget _buildOverlay(BuildContext context) {
    final normalizedQuery = _query.toLowerCase();
    final visibleOptions =
        normalizedQuery.isEmpty
            ? widget.options
            : widget.options
                .where(
                  (option) =>
                      option.label.toLowerCase().contains(normalizedQuery),
                )
                .toList();
    return _settingsNoTextScaling(
      context,
      Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _close,
              child: const SizedBox.expand(),
            ),
          ),
          CompositedTransformFollower(
            link: _link,
            targetAnchor:
                _openUpward ? Alignment.topRight : Alignment.bottomRight,
            followerAnchor:
                _openUpward ? Alignment.bottomRight : Alignment.topRight,
            offset: Offset(0, _openUpward ? -6 : 6),
            child: SizedBox(
              width: _overlayWidth(),
              child: _SettingsSelectOptionsPanel<T>(
                options: visibleOptions,
                maxHeight: _dropdownMaxHeight,
                value: widget.value,
                searchable: widget.searchable,
                searchController: _searchController,
                searchFocusNode: _searchFocusNode,
                searchPlaceholder: widget.searchPlaceholder,
                emptyLabel: widget.emptyLabel,
                onSearchChanged: (value) {
                  setState(() {
                    _query = value;
                  });
                  _overlayEntry?.markNeedsBuild();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _open) {
                      _updateDropdownGeometry();
                    }
                  });
                },
                onSelected: (value) {
                  widget.onChange(value);
                  _close();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _close() {
    if (!_open && _overlayEntry == null) {
      return;
    }
    setState(() {
      _open = false;
      _query = '';
    });
    _searchController.clear();
    _removeOverlay();
  }

  double _overlayWidth() {
    final box = _targetBox();
    final triggerWidth = box?.size.width ?? 210;
    final contentWidth = widget.searchable ? 240.0 : 210.0;
    return math.min(320.0, math.max(triggerWidth, contentWidth));
  }

  void _updateDropdownGeometry() {
    final geometry = _dropdownGeometry();
    setState(() {
      _openUpward = geometry.openUpward;
      _dropdownMaxHeight = geometry.maxHeight;
    });
    _overlayEntry?.markNeedsBuild();
  }

  ({bool openUpward, double maxHeight}) _dropdownGeometry() {
    final box = _targetBox();
    if (box == null) {
      return (openUpward: false, maxHeight: 260);
    }
    final position = box.localToGlobal(Offset.zero);
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final bottomBoundary = math.max(0.0, viewportHeight - 8.0);
    final optionHeight = widget.searchable ? 48.0 : 0.0;
    final desiredHeight = math.max(
      120.0,
      math.min(320.0, optionHeight + (_visibleOptionCount() * 38.0) + 12.0),
    );
    final spaceBelow = math.max(
      0.0,
      bottomBoundary - position.dy - box.size.height - 8.0,
    );
    final spaceAbove = math.max(0.0, position.dy - 8.0);
    final openUpward = spaceBelow < desiredHeight && spaceAbove > spaceBelow;
    final availableSpace = openUpward ? spaceAbove : spaceBelow;
    final maxHeight = math.min(desiredHeight, math.max(120.0, availableSpace));
    return (openUpward: openUpward, maxHeight: maxHeight);
  }

  int _visibleOptionCount() {
    final normalizedQuery = _query.toLowerCase();
    if (normalizedQuery.isEmpty) {
      return widget.options.length;
    }
    return widget.options
        .where((option) => option.label.toLowerCase().contains(normalizedQuery))
        .length;
  }

  RenderBox? _targetBox() {
    final targetContext = _targetContext;
    if (targetContext == null || !targetContext.mounted) {
      return null;
    }
    return targetContext.findRenderObject() as RenderBox?;
  }
}

class _SettingsSelectOptionsPanel<T> extends StatelessWidget {
  const _SettingsSelectOptionsPanel({
    required this.options,
    required this.maxHeight,
    required this.value,
    required this.searchable,
    required this.searchController,
    required this.searchFocusNode,
    required this.searchPlaceholder,
    required this.emptyLabel,
    required this.onSearchChanged,
    required this.onSelected,
  });

  final List<SelectSettingOption<T>> options;
  final double? maxHeight;
  final T value;
  final bool searchable;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final String? searchPlaceholder;
  final String? emptyLabel;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = SettingsPageColors.of(context);
    final reserveLeading = options.any(
      (option) => option.icon != null || option.value == value,
    );
    return Material(
      color: Colors.transparent,
      child: SmPlayerClippedRoundedSurface(
        color: colors.dropdownSurface,
        radius: 10,
        borderSide: BorderSide(color: colors.inputBorder),
        boxShadow: [
          BoxShadow(
            color: colors.dropdownShadow,
            offset: const Offset(0, 18),
            blurRadius: 44,
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (searchable)
              Container(
                height: 46,
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                decoration: BoxDecoration(
                  color: colors.dropdownSurface,
                  border: Border(bottom: BorderSide(color: colors.cardBorder)),
                ),
                child: SizedBox(
                  height: 34,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 20,
                        child: Icon(
                          FluentIcons.search_20_regular,
                          color: colors.textMuted,
                          size: 16,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ClipRect(
                          child: SizedBox(
                            height: 18,
                            child: Stack(
                              alignment: Alignment.centerLeft,
                              children: [
                                if (searchController.text.isEmpty)
                                  IgnorePointer(
                                    child: Text(
                                      searchPlaceholder ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: colors.textMuted,
                                        fontSize: 13,
                                        height: 1,
                                      ),
                                    ),
                                  ),
                                EditableText(
                                  controller: searchController,
                                  focusNode: searchFocusNode,
                                  autofocus: true,
                                  maxLines: 1,
                                  cursorHeight: 15,
                                  cursorColor: colors.accent,
                                  backgroundCursorColor: Colors.transparent,
                                  selectionColor: colors.accentHover,
                                  style: TextStyle(
                                    color: colors.textStrong,
                                    fontSize: 13,
                                    height: 1,
                                  ),
                                  onChanged: onSearchChanged,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight ?? 260),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(6),
                child:
                    options.isEmpty
                        ? Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 12,
                          ),
                          child: Text(
                            emptyLabel ?? '',
                            style: TextStyle(
                              color: colors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        )
                        : Column(
                          mainAxisSize: MainAxisSize.min,
                          children:
                              options.indexed.map((entry) {
                                final index = entry.$1;
                                final option = entry.$2;
                                final selected = option.value == value;
                                return Padding(
                                  padding: EdgeInsets.only(
                                    bottom: index == options.length - 1 ? 0 : 4,
                                  ),
                                  child: _SettingsSelectOptionButton(
                                    selected: selected,
                                    label: option.label,
                                    icon: option.icon,
                                    reserveLeading: reserveLeading,
                                    onPressed: () {
                                      onSelected(option.value);
                                    },
                                  ),
                                );
                              }).toList(),
                        ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSelectOptionButton extends StatelessWidget {
  const _SettingsSelectOptionButton({
    required this.selected,
    required this.label,
    required this.icon,
    required this.reserveLeading,
    required this.onPressed,
  });

  final bool selected;
  final String label;
  final IconData? icon;
  final bool reserveLeading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = SettingsPageColors.of(context);
    final foreground = selected ? colors.accentStrong : colors.textStrong;
    final leadingIcon = selected ? FluentIcons.checkmark_20_regular : icon;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        hoverColor: colors.accentHover,
        onTap: onPressed,
        child: Ink(
          height: mobileControls(context) ? 46 : 34,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? colors.accentHover : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            children: [
              if (reserveLeading) ...[
                SizedBox(
                  width: 20,
                  child:
                      leadingIcon == null
                          ? null
                          : Icon(leadingIcon, size: 16, color: foreground),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: foreground, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
