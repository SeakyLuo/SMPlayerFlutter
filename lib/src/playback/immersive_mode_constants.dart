import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:smplayer_flutter/src/app/shell_models.dart';

const nowPlayingQueueIcon = FluentIcons.headphones_20_regular;

const playerControlsHideDelay = Duration(seconds: 2);
const immersiveModePlayerHeight = 120.0;
const immersiveModeLayoutCompactBreakpoint = 760.0;
const immersiveModeImmersiveCompactBreakpoint = 800.0;
const immersiveModeQueueRowHeight = 78.0;
const immersiveModeQueueEdgeInset = SmPlayerShellMetrics.minimalTitlebarHeight;
const immersiveModeQueueMaxWidth = 540.0;
const immersiveModeAppBarHeight = 92.0;
const immersiveModeTopButtonTopInset = 42.0;
const immersiveModeTopButtonEdgeInset = 24.0;
const immersiveModeWideArtworkBaseSize = 300.0;

const immersiveModeMiniModeWindowSize = Size(360, 360);

const immersiveModeTopButtonGlassSettings = LiquidGlassSettings(
  blur: 46,
  thickness: 24,
  refractiveIndex: 1.06,
  saturation: 1.9,
  chromaticAberration: 0,
  lightIntensity: 0.16,
  ambientStrength: 0.12,
  glowIntensity: 0.1,
  glassColor: Color(0x52ffffff),
  standardOpacityMultiplier: 0.5,
);

const immersiveModeTopButtonNightGlassSettings = LiquidGlassSettings(
  blur: 38,
  thickness: 18,
  refractiveIndex: 1.04,
  saturation: 1.45,
  chromaticAberration: 0,
  lightIntensity: 0.08,
  ambientStrength: 0.08,
  glowIntensity: 0.04,
  glassColor: Color(0x18ffffff),
  standardOpacityMultiplier: 0.28,
);
