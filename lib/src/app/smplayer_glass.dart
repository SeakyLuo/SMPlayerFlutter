import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

class SmPlayerGlass extends GlassContainer {
  const SmPlayerGlass({
    super.key,
    required super.child,
    required super.shape,
    super.settings,
    super.useOwnLayer,
    super.quality,
    super.clipBehavior,
    super.allowElevation,
    super.width,
    super.height,
    this.brightness,
  });

  final Brightness? brightness;

  @override
  Widget build(BuildContext context) {
    if (!NativeGlassSurface.isSupported) return super.build(context);

    return SizedBox(
      width: width,
      height: height,
      child: NativeGlassSurface(
        borderRadius: switch (shape) {
          LiquidRoundedRectangle(:final borderRadius) => borderRadius,
          LiquidOval() => 999,
          _ => throw ArgumentError.value(shape, 'shape'),
        },
        clipBehavior: clipBehavior,
        brightness: brightness,
        child: child!,
      ),
    );
  }
}

class NativeGlassSurface extends StatelessWidget {
  const NativeGlassSurface({
    super.key,
    required this.borderRadius,
    required this.child,
    this.clipBehavior = Clip.none,
    this.brightness,
    this.glassVisible = true,
  });

  static const _viewType = 'smplayer_flutter/liquid_glass';
  static final _appleMajorVersion = int.parse(
    RegExp(r'\d+').firstMatch(Platform.operatingSystemVersion)![0]!,
  );

  static bool get isSupported =>
      !kIsWeb &&
      ((Platform.isIOS && defaultTargetPlatform == TargetPlatform.iOS) ||
          (Platform.isMacOS &&
              defaultTargetPlatform == TargetPlatform.macOS)) &&
      _appleMajorVersion >= 26;

  final double borderRadius;
  final Widget child;
  final Clip clipBehavior;
  final Brightness? brightness;
  final bool glassVisible;

  @override
  Widget build(BuildContext context) {
    final dark =
        (brightness ?? Theme.of(context).brightness) == Brightness.dark;
    final parameters = {'radius': borderRadius, 'dark': dark};
    final viewKey = ValueKey((borderRadius, dark));
    final view =
        Platform.isIOS
            ? UiKitView(
              key: viewKey,
              viewType: _viewType,
              creationParams: parameters,
              creationParamsCodec: const StandardMessageCodec(),
              hitTestBehavior: PlatformViewHitTestBehavior.transparent,
            )
            : AppKitView(
              key: viewKey,
              viewType: _viewType,
              creationParams: parameters,
              creationParamsCodec: const StandardMessageCodec(),
              hitTestBehavior: PlatformViewHitTestBehavior.transparent,
            );
    final surface = Stack(
      fit: StackFit.passthrough,
      children: [
        if (glassVisible) Positioned.fill(child: ExcludeSemantics(child: view)),
        child,
      ],
    );
    if (clipBehavior == Clip.none) return surface;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      clipBehavior: clipBehavior,
      child: surface,
    );
  }
}

class SmPlayerGlassBackdrop extends StatelessWidget {
  const SmPlayerGlassBackdrop({
    super.key,
    required this.borderRadius,
    required this.filter,
    required this.child,
    this.brightness,
  });

  final double borderRadius;
  final ImageFilter filter;
  final Widget child;
  final Brightness? brightness;

  @override
  Widget build(BuildContext context) =>
      NativeGlassSurface.isSupported
          ? NativeGlassSurface(
            borderRadius: borderRadius,
            brightness: brightness,
            child: child,
          )
          : BackdropFilter(filter: filter, child: child);
}
