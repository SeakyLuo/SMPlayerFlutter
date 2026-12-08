import 'dart:math';
import 'dart:ui' show FontVariation, ImageFilter;

import 'package:flutter/material.dart';

import '../../app/app_surface_colors.dart';
import '../../app/smplayer_glass.dart';
import '../../i18n/app_i18n.dart';
import 'quick_jump_rail_column.dart';
import 'quick_jump_tooltip.dart';

class LibraryQuickJumpIcon extends StatelessWidget {
  const LibraryQuickJumpIcon({super.key});

  static const label = '#-Z';

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 36,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: TextStyle(
            color: IconTheme.of(context).color,
            fontSize: 14,
            fontWeight: FontWeight.w300,
            fontVariations: const [FontVariation.weight(300)],
            height: 1,
          ),
        ),
      ),
    ),
  );
}

class _QuickJumpPanel extends StatelessWidget {
  const _QuickJumpPanel({
    required this.keyPrefix,
    required this.activeKey,
    required this.keys,
    required this.enabledKeys,
    required this.i18n,
    required this.underWorkspaceAppBar,
    required this.onJump,
    required this.availableHeight,
  });

  final String keyPrefix;
  final String activeKey;
  final List<String> keys;
  final Set<String> enabledKeys;
  final SmPlayerI18n i18n;
  final bool underWorkspaceAppBar;
  final ValueChanged<String> onJump;
  final double availableHeight;

  @override
  Widget build(BuildContext context) {
    final topPadding = underWorkspaceAppBar ? 10.0 : 50.0;
    final colors = _LibraryQuickJumpPanelColors.of(context);
    final visibleKeys = visibleQuickJumpKeys(keys, enabledKeys);
    return Positioned(
      key: ValueKey('$keyPrefix.QuickJumpPanel'),
      top: 0,
      left: 0,
      right: 0,
      child: Material(
        color: Colors.transparent,
        child: ClipRect(
          child: SmPlayerGlassBackdrop(
            borderRadius: 0,
            filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: NativeGlassSurface.isSupported ? null : colors.panel,
                boxShadow: [
                  BoxShadow(
                    color: colors.panelShadow,
                    offset: Offset(0, 18),
                    blurRadius: 36,
                  ),
                ],
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(18, topPadding, 18, 18),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 680,
                      maxHeight: max(0.0, availableHeight - topPadding - 18),
                    ),
                    child: GridView(
                      shrinkWrap: true,
                      primary: false,
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 50,
                            mainAxisExtent: 40,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                          ),
                      children:
                          visibleKeys.map((key) {
                            final enabled = enabledKeys.contains(key);
                            final active = activeKey == key;
                            return Tooltip(
                              message: getQuickJumpTooltip(
                                key: key,
                                enabled: enabled,
                                i18n: i18n,
                              ),
                              child: TextButton(
                                key: ValueKey('$keyPrefix.QuickJumpPanel.$key'),
                                style: ButtonStyle(
                                  padding: const WidgetStatePropertyAll(
                                    EdgeInsets.zero,
                                  ),
                                  minimumSize: const WidgetStatePropertyAll(
                                    Size(42, 40),
                                  ),
                                  foregroundColor:
                                      WidgetStateProperty.resolveWith((states) {
                                        if (!enabled) {
                                          return colors.disabledText;
                                        }
                                        if (active ||
                                            states.contains(
                                              WidgetState.hovered,
                                            ) ||
                                            states.contains(
                                              WidgetState.focused,
                                            )) {
                                          return colors.activeText;
                                        }
                                        return colors.text;
                                      }),
                                  backgroundColor:
                                      WidgetStateProperty.resolveWith((states) {
                                        if (!enabled) {
                                          return colors.disabledBackground;
                                        }
                                        if (active ||
                                            states.contains(
                                              WidgetState.hovered,
                                            ) ||
                                            states.contains(
                                              WidgetState.focused,
                                            )) {
                                          return colors.activeBackground;
                                        }
                                        return colors.buttonBackground;
                                      }),
                                  overlayColor: const WidgetStatePropertyAll(
                                    Colors.transparent,
                                  ),
                                  side: WidgetStateProperty.resolveWith((
                                    states,
                                  ) {
                                    if (active ||
                                        states.contains(WidgetState.hovered) ||
                                        states.contains(WidgetState.focused)) {
                                      return BorderSide(
                                        color: colors.activeBorder,
                                      );
                                    }
                                    return BorderSide(
                                      color: colors.buttonBorder,
                                    );
                                  }),
                                  shape: WidgetStatePropertyAll(
                                    RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  textStyle: const WidgetStatePropertyAll(
                                    TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                onPressed:
                                    enabled
                                        ? () {
                                          onJump(key);
                                        }
                                        : null,
                                child: Text(key),
                              ),
                            );
                          }).toList(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LibraryQuickJumpPanel extends StatelessWidget {
  const LibraryQuickJumpPanel({
    super.key,
    required this.visible,
    required this.keyPrefix,
    required this.activeKey,
    required this.keys,
    required this.enabledKeys,
    required this.i18n,
    required this.underWorkspaceAppBar,
    required this.onDismiss,
    required this.onJump,
  });

  final bool visible;
  final String keyPrefix;
  final String activeKey;
  final List<String> keys;
  final Set<String> enabledKeys;
  final SmPlayerI18n i18n;
  final bool underWorkspaceAppBar;
  final VoidCallback onDismiss;
  final ValueChanged<String> onJump;

  @override
  Widget build(BuildContext context) {
    final animationsDisabled = MediaQuery.disableAnimationsOf(context);
    return Positioned.fill(
      child: AnimatedSwitcher(
        duration:
            animationsDisabled
                ? Duration.zero
                : const Duration(milliseconds: 180),
        reverseDuration:
            animationsDisabled
                ? Duration.zero
                : const Duration(milliseconds: 140),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, -0.035),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child:
            visible
                ? SizedBox.expand(
                  key: ValueKey('$keyPrefix.QuickJumpOverlay.visible'),
                  child: LayoutBuilder(
                    builder:
                        (context, constraints) => Stack(
                          children: [
                            Positioned.fill(
                              child: GestureDetector(
                                key: ValueKey(
                                  '$keyPrefix.QuickJumpDismissBarrier',
                                ),
                                behavior: HitTestBehavior.translucent,
                                onTap: onDismiss,
                              ),
                            ),
                            _QuickJumpPanel(
                              availableHeight: constraints.maxHeight,
                              keyPrefix: keyPrefix,
                              activeKey: activeKey,
                              keys: keys,
                              enabledKeys: enabledKeys,
                              i18n: i18n,
                              underWorkspaceAppBar: underWorkspaceAppBar,
                              onJump: onJump,
                            ),
                          ],
                        ),
                  ),
                )
                : SizedBox.expand(
                  key: ValueKey('$keyPrefix.QuickJumpOverlay.hidden'),
                ),
      ),
    );
  }
}

class _LibraryQuickJumpPanelColors {
  const _LibraryQuickJumpPanelColors({
    required this.panel,
    required this.panelShadow,
    required this.buttonBackground,
    required this.buttonBorder,
    required this.text,
    required this.activeBackground,
    required this.activeBorder,
    required this.activeText,
    required this.disabledBackground,
    required this.disabledText,
  });

  final Color panel;
  final Color panelShadow;
  final Color buttonBackground;
  final Color buttonBorder;
  final Color text;
  final Color activeBackground;
  final Color activeBorder;
  final Color activeText;
  final Color disabledBackground;
  final Color disabledText;

  static const light = _LibraryQuickJumpPanelColors(
    panel: SmPlayerAppSurfaceColors.minimalToolbarSurface,
    panelShadow: Color(0x1f2a384e),
    buttonBackground: Color(0xadffffff),
    buttonBorder: Color(0x1a677486),
    text: Color(0xff5b697a),
    activeBackground: Color(0x1a0078d7),
    activeBorder: Color(0x2e0078d7),
    activeText: Color(0xff0063b1),
    disabledBackground: Color(0xadffffff),
    disabledText: Color(0x3d5b697a),
  );

  static const dark = _LibraryQuickJumpPanelColors(
    panel: SmPlayerAppSurfaceColors.nightShellSurface,
    panelShadow: Color(0x5c000000),
    buttonBackground: Color(0xff1d232b),
    buttonBorder: Color(0x1fd6e0ec),
    text: Color(0xadcbd5e1),
    activeBackground: Color(0x2e0078d7),
    activeBorder: Color(0x570078d7),
    activeText: Colors.white,
    disabledBackground: Colors.transparent,
    disabledText: Color(0x3dcbd5e1),
  );

  static _LibraryQuickJumpPanelColors of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}
