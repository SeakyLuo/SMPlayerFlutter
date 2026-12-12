part of 'command_bar.dart';

class _CommandBarStyleScope extends InheritedWidget {
  const _CommandBarStyleScope({required this.data, required super.child});

  final _CommandBarStyleData data;

  static _CommandBarStyleData of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<_CommandBarStyleScope>();
    return scope?.data ?? _CommandBarStyleData.standard(compact: false);
  }

  @override
  bool updateShouldNotify(covariant _CommandBarStyleScope oldWidget) {
    return oldWidget.data != data;
  }
}

class _CommandBarTextIconTheme extends StatelessWidget {
  const _CommandBarTextIconTheme({
    required this.enabled,
    required this.style,
    required this.child,
  });

  final bool enabled;
  final _CommandBarStyleData style;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) {
      return child;
    }
    final brightness = Theme.of(context).brightness;
    final dark = brightness == Brightness.dark;
    final baseColors = SmPlayerTextIconButtonColors.of(context);
    final hoverForeground =
        style.transparent
            ? dark
                ? CommandBarColors.appBarHoverForegroundDark
                : CommandBarColors.appBarHoverForeground
            : baseColors.commandTextHover;
    return SmPlayerTextIconButtonTheme(
      colors: baseColors.copyWith(
        commandText:
            !style.transparent && dark
                ? baseColors.commandText
                : style.foreground,
        commandTextHover: hoverForeground,
        control:
            !style.transparent && dark ? baseColors.control : style.surface,
        controlHover:
            !style.transparent ? baseColors.controlHover : style.hoverSurface,
        controlHoverBorder:
            !style.transparent
                ? baseColors.controlHoverBorder
                : style.borderColor,
        controlActive: CommandBarColors.accentSoft,
        controlBorder:
            !style.transparent && dark
                ? baseColors.controlBorder
                : style.borderColor,
        accentStrong: CommandBarColors.accentStrong,
      ),
      child: child,
    );
  }
}

class _CommandBarStyleData {
  const _CommandBarStyleData({
    required this.toolbarMinHeight,
    required this.visibleRowHeight,
    required this.toolbarPadding,
    required this.contentHorizontalPadding,
    required this.primaryAlignment,
    required this.visibleAlignment,
    required this.buttonMargin,
    required this.minWidth,
    required this.minHeight,
    required this.maxWidth,
    required this.horizontalPadding,
    required this.borderRadius,
    required this.borderWidth,
    required this.borderColor,
    required this.surface,
    required this.hoverSurface,
    required this.pressedSurface,
    required this.foreground,
    required this.highlightColor,
    required this.shadow,
    required this.disabledOpacity,
    required this.fontSize,
    required this.fontWeight,
    required this.fontVariations,
    required this.iconSize,
    required this.iconGap,
    required this.transparent,
  });

  final double toolbarMinHeight;
  final double visibleRowHeight;
  final EdgeInsets toolbarPadding;
  final double contentHorizontalPadding;
  final MainAxisAlignment primaryAlignment;
  final Alignment visibleAlignment;
  final EdgeInsets buttonMargin;
  final double minWidth;
  final double minHeight;
  final double? maxWidth;
  final double horizontalPadding;
  final double borderRadius;
  final double borderWidth;
  final Color borderColor;
  final Color surface;
  final Color hoverSurface;
  final Color pressedSurface;
  final Color foreground;
  final Color highlightColor;
  final List<BoxShadow> shadow;
  final double disabledOpacity;
  final double fontSize;
  final FontWeight fontWeight;
  final List<FontVariation> fontVariations;
  final double iconSize;
  final double iconGap;
  final bool transparent;

  double get iconOnlyOuterWidth =>
      minWidth + buttonMargin.horizontal + borderWidth * 2;

  Size? fixedButtonSize(bool showLabel) {
    if (showLabel || maxWidth != minWidth) {
      return null;
    }
    return Size(minWidth, minHeight);
  }

  Size minimumButtonSize(bool showLabel) {
    return Size(showLabel ? minWidth : minWidth, minHeight);
  }

  Size maximumButtonSize(bool showLabel) {
    if (showLabel && maxWidth != null) {
      return Size(maxWidth!, minHeight);
    }
    if (!showLabel) {
      return Size(minWidth, minHeight);
    }
    return const Size(double.infinity, double.infinity);
  }

  static _CommandBarStyleData standard({required bool compact}) {
    return _CommandBarStyleData(
      toolbarMinHeight: compact ? 44 : 48,
      visibleRowHeight: compact ? 46 : 48,
      toolbarPadding: EdgeInsets.zero,
      contentHorizontalPadding: compact ? 8 : 12,
      primaryAlignment: MainAxisAlignment.end,
      visibleAlignment: Alignment.centerRight,
      buttonMargin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
      minWidth: 44,
      minHeight: compact ? 38 : 40,
      maxWidth: null,
      horizontalPadding: compact ? 10 : 14,
      borderRadius: 10,
      borderWidth: 1,
      borderColor: CommandBarColors.buttonBorder,
      surface: CommandBarColors.buttonSurface,
      hoverSurface: CommandBarColors.buttonHoverSurface,
      pressedSurface: CommandBarColors.buttonPressedSurface,
      foreground: CommandBarColors.textStrong,
      highlightColor: CommandBarColors.buttonInsetHighlight,
      shadow: [],
      disabledOpacity: 0.45,
      fontSize: 14,
      fontWeight: FontWeight.w700,
      fontVariations: [FontVariation.weight(720)],
      iconSize: 20,
      iconGap: 8,
      transparent: false,
    );
  }

  static _CommandBarStyleData appBar(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return _CommandBarStyleData(
      toolbarMinHeight: 40,
      visibleRowHeight: 40,
      toolbarPadding: EdgeInsets.zero,
      contentHorizontalPadding: 0,
      primaryAlignment: MainAxisAlignment.end,
      visibleAlignment: Alignment.centerRight,
      buttonMargin: EdgeInsets.zero,
      minWidth: 40,
      minHeight: 40,
      maxWidth: 132,
      horizontalPadding: 10,
      borderRadius: 10,
      borderWidth: 0,
      borderColor: Colors.transparent,
      surface: Colors.transparent,
      hoverSurface:
          dark
              ? CommandBarColors.appBarHoverDark
              : CommandBarColors.appBarHover,
      pressedSurface:
          dark
              ? CommandBarColors.appBarPressedDark
              : CommandBarColors.appBarPressed,
      foreground:
          dark
              ? CommandBarColors.appBarForegroundDark
              : CommandBarColors.appBarForeground,
      highlightColor: Colors.transparent,
      shadow: const [],
      disabledOpacity: 0.45,
      fontSize: 14,
      fontWeight: FontWeight.w600,
      fontVariations: [FontVariation.weight(650)],
      iconSize: 19,
      iconGap: 7,
      transparent: true,
    );
  }

  static _CommandBarStyleData headeredPlaylist({required bool compact}) {
    return _CommandBarStyleData(
      toolbarMinHeight: compact ? 44 : 48,
      visibleRowHeight: compact ? 46 : 48,
      toolbarPadding: EdgeInsets.zero,
      contentHorizontalPadding: compact ? 8 : 12,
      primaryAlignment: MainAxisAlignment.start,
      visibleAlignment: Alignment.centerLeft,
      buttonMargin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
      minWidth: 44,
      minHeight: compact ? 38 : 40,
      maxWidth: null,
      horizontalPadding: compact ? 10 : 12,
      borderRadius: 10,
      borderWidth: 1,
      borderColor: CommandBarColors.buttonBorder,
      surface: CommandBarColors.buttonSurface,
      hoverSurface: CommandBarColors.buttonHoverSurface,
      pressedSurface: CommandBarColors.buttonPressedSurface,
      foreground: CommandBarColors.textStrong,
      highlightColor: CommandBarColors.buttonInsetHighlight,
      shadow: const [],
      disabledOpacity: 0.45,
      fontSize: 14,
      fontWeight: FontWeight.w700,
      fontVariations: const [FontVariation.weight(720)],
      iconSize: 20,
      iconGap: 8,
      transparent: false,
    );
  }
}
