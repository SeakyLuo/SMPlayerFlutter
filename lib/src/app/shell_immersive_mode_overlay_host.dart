import 'package:flutter/material.dart';
import 'duo_shell_layout.dart';
import 'package:smplayer_flutter/src/playback/immersive_mode_page.dart';

class ShellImmersiveModeOverlayHost extends StatelessWidget {
  const ShellImmersiveModeOverlayHost({
    super.key,
    required this.visible,
    required this.transitionProgress,
    this.duoBar,
  });

  final bool visible;
  final ValueNotifier<double> transitionProgress;
  final DuoTrailingBar? duoBar;

  @override
  Widget build(BuildContext context) {
    if (!visible) {
      return const SizedBox.shrink();
    }
    return Positioned.fill(
      child: ImmersiveModePage(
        key: const ValueKey('ShellImmersiveModeOverlay.Page'),
        duoBar: duoBar,
        onTransitionProgress: (value) => transitionProgress.value = value,
      ),
    );
  }
}
