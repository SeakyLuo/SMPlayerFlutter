part of 'settings_page.dart';

class TimeSettingRow extends StatelessWidget {
  const TimeSettingRow({
    super.key,
    required this.label,
    required this.startLabel,
    required this.endLabel,
    required this.startValue,
    required this.endValue,
    required this.onStartChange,
    required this.onEndChange,
  });

  final String label;
  final String startLabel;
  final String endLabel;
  final String startValue;
  final String endValue;
  final ValueChanged<String> onStartChange;
  final ValueChanged<String> onEndChange;

  @override
  Widget build(BuildContext context) {
    final colors = SettingsPageColors.of(context);
    return _SettingsRowFrame(
      label: label,
      controlWidth: 300,
      child: Row(
        children: [
          Text(startLabel, style: TextStyle(color: colors.textMuted)),
          const SizedBox(width: 8),
          Expanded(
            child: _TimePicker(value: startValue, onChange: onStartChange),
          ),
          const SizedBox(width: 12),
          Text(endLabel, style: TextStyle(color: colors.textMuted)),
          const SizedBox(width: 8),
          Expanded(child: _TimePicker(value: endValue, onChange: onEndChange)),
        ],
      ),
    );
  }
}

class RangeSettingRow extends StatelessWidget {
  const RangeSettingRow({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.valueLabel,
    required this.onChange,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final String valueLabel;
  final ValueChanged<int> onChange;

  @override
  Widget build(BuildContext context) {
    final colors = SettingsPageColors.of(context);
    return _SettingsRowFrame(
      label: label,
      controlWidth: 290,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                activeTrackColor: colors.accent,
                inactiveTrackColor: const Color(0x2e323e4e),
                thumbColor: colors.accent,
                overlayShape: SliderComponentShape.noOverlay,
                tickMarkShape: SliderTickMarkShape.noTickMark,
                showValueIndicator: ShowValueIndicator.never,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 9,
                  elevation: 2,
                  pressedElevation: 3,
                ),
              ),
              child: SizedBox(
                height: 18,
                child: Slider(
                  value: value.toDouble(),
                  min: min.toDouble(),
                  max: max.toDouble(),
                  divisions: ((max - min) / step).round(),
                  onChanged: (nextValue) {
                    onChange(nextValue.round());
                  },
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 58,
            child: Text(
              valueLabel,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: colors.textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ColorSettingRow extends StatefulWidget {
  const ColorSettingRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChange,
    this.onPickColor,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChange;
  final SettingsPickColorCallback? onPickColor;

  @override
  State<ColorSettingRow> createState() => _ColorSettingRowState();
}

class _ColorSettingRowState extends State<ColorSettingRow> {
  @override
  Widget build(BuildContext context) {
    final colors = SettingsPageColors.of(context);
    final normalized = widget.value.toUpperCase();
    return _SettingsRowFrame(
      label: widget.label,
      controlWidth: 102,
      keepInlineWhenNarrow: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: _pickColor,
        child: SizedBox(
          height: 34,
          width: 102,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: _parseHexColor(widget.value),
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox.square(dimension: 22),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 58,
                  child: Text(
                    normalized,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    softWrap: false,
                    style: TextStyle(
                      color: colors.textMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickColor() async {
    final picked = await _pickNativeColor();
    if (picked == null) {
      return;
    }
    widget.onChange(picked);
  }

  Future<String?> _pickNativeColor() async {
    final picker = widget.onPickColor ?? pickDesktopColor;
    final picked = await picker(widget.value);
    if (picked == null) {
      return null;
    }
    return RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(picked)
        ? picked.toLowerCase()
        : null;
  }

  Color _parseHexColor(String value) {
    return Color(0xff000000 + int.parse(value.substring(1), radix: 16));
  }
}

class SettingsSectionCard extends StatelessWidget {
  const SettingsSectionCard({
    super.key,
    required this.title,
    this.id,
    this.headerAction,
    this.children,
  });

  final String title;
  final String? id;
  final Widget? headerAction;
  final List<Widget>? children;

  @override
  Widget build(BuildContext context) {
    final colors = SettingsPageColors.of(context);
    return Container(
      key: id == null ? null : ValueKey(id),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
      decoration: BoxDecoration(
        color: colors.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.cardBorder),
        boxShadow: [
          BoxShadow(
            color: colors.cardShadow,
            offset: const Offset(0, 18),
            blurRadius: 42,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: colors.textStrong,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (headerAction != null) headerAction!,
            ],
          ),
          if (children != null) ...[
            const SizedBox(height: 14),
            for (var index = 0; index < children!.length; index++) ...[
              children![index],
              if (index != children!.length - 1) const SizedBox(height: 12),
            ],
          ],
        ],
      ),
    );
  }
}

class SettingsCard extends SettingsSectionCard {
  const SettingsCard({
    super.key,
    required super.title,
    super.id,
    super.headerAction,
    super.children,
  });
}

class SettingsActionButton extends StatelessWidget {
  const SettingsActionButton({
    super.key,
    required this.child,
    this.icon,
    this.primary = false,
    this.compact = false,
    this.disabled = false,
    this.loading = false,
    this.tooltip,
    this.onClick,
  });

  final Widget child;
  final IconData? icon;
  final bool primary;
  final bool compact;
  final bool disabled;
  final bool loading;
  final String? tooltip;
  final VoidCallback? onClick;

  @override
  Widget build(BuildContext context) {
    final colors = SettingsPageColors.of(context);
    final label =
        tooltip ??
        switch (child) {
          Text(:final data?) => data,
          _ => '',
        };
    final button = _settingsNoTextScaling(
      context,
      SmPlayerTextIconButtonTheme(
        colors: _settingsActionButtonColors(colors, primary: primary),
        child: SmPlayerTextIconButton(
          icon: icon,
          label: label,
          disabled: disabled,
          loading: loading,
          active: false,
          minWidth: compact ? 0 : 0,
          height: 40,
          horizontalPadding: compact ? 12 : 14,
          iconSize: compact ? 16 : 18,
          onPressed: onClick,
          child: child,
        ),
      ),
    );
    if (tooltip == null) {
      return button;
    }
    return Tooltip(message: tooltip!, child: button);
  }
}

SmPlayerTextIconButtonColors _settingsActionButtonColors(
  SettingsPalette colors, {
  required bool primary,
}) {
  return SmPlayerTextIconButtonColors(
    commandText: primary ? Colors.white : colors.textStrong,
    commandTextHover: primary ? Colors.white : colors.accentStrong,
    control:
        primary ? colors.accent.withValues(alpha: 0.28) : colors.buttonSurface,
    controlHover:
        primary ? colors.accent.withValues(alpha: 0.36) : colors.accentHover,
    controlHoverBorder:
        primary ? colors.accent.withValues(alpha: 0.62) : colors.inputBorder,
    controlActive:
        primary ? colors.accent.withValues(alpha: 0.28) : colors.accentHover,
    controlBorder:
        primary ? colors.accent.withValues(alpha: 0.46) : colors.inputBorder,
    accentStrong: primary ? Colors.white : colors.accentStrong,
  );
}

class SettingsButtonRow extends StatelessWidget {
  const SettingsButtonRow({
    super.key,
    required this.children,
    this.stretchSingle = false,
  });

  final List<Widget> children;
  final bool stretchSingle;

  @override
  Widget build(BuildContext context) {
    if (stretchSingle && children.length == 1) {
      return SizedBox(width: double.infinity, child: children.single);
    }
    return Wrap(spacing: 12, runSpacing: 12, children: children);
  }
}
