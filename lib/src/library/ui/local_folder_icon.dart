import 'package:flutter/material.dart';

class LocalFolderIcon extends StatelessWidget {
  const LocalFolderIcon({super.key, required this.size});

  final double size;

  // Map the yellow artwork to blue while preserving its shading and alpha.
  static const _appleColor = ColorFilter.matrix([
    0, 0, 0.65, 0, 26, // Red
    0, 1, 0, 0, -29, // Green
    0, 0, 0.36, 0, 187, // Blue
    0, 0, 0, 1, 0, // Alpha
  ]);

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/branding/folder.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    return switch (Theme.of(context).platform) {
      TargetPlatform.macOS || TargetPlatform.iOS => ColorFiltered(
        colorFilter: _appleColor,
        child: image,
      ),
      _ => image,
    };
  }
}
