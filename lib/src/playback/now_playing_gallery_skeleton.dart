import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/loading_state.dart';

class NowPlayingGallerySkeleton extends StatelessWidget {
  const NowPlayingGallerySkeleton({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final height = math.min(
        constraints.maxHeight,
        math.min(600.0, width * 0.64 + 150),
      );
      final captionSpace = math.min(68.0, height * 0.3);
      final size = math.min(
        (height - captionSpace) * 0.8,
        math.min(width * 0.64, math.min(width * 0.16 + 185, 420.0)),
      );
      final sideWidth = size * 0.16;
      return Center(
        child: SizedBox(
          width: width,
          height: height,
          child: SmPlayerSkeletonShimmer(
            child: Column(
              children: [
                Expanded(
                  child: ClipRect(
                    child: Stack(
                      alignment: Alignment.center,
                      fit: StackFit.expand,
                      children: [
                        for (final direction in [-1, 1])
                          for (var i = 0; i < 3; i++)
                            Center(
                              child: Transform.translate(
                                offset: Offset(
                                  direction *
                                      (size / 2 +
                                          sideWidth * (0.75 + i * 1.25)),
                                  -size * 0.06,
                                ),
                                child: SmPlayerSkeletonBlock(
                                  width: sideWidth,
                                  height: size * (0.98 - i * 0.035),
                                  radius: 2,
                                ),
                              ),
                            ),
                        Center(
                          child: Transform.translate(
                            offset: Offset(0, -size * 0.06),
                            child: SmPlayerSkeletonBlock(
                              width: size,
                              height: size,
                              radius: 3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  height: captionSpace,
                  child: Column(
                    children: [
                      SmPlayerSkeletonBlock(
                        width: math.min(124.0, size * 0.64),
                        height: captionSpace * 0.24,
                      ),
                      SizedBox(height: captionSpace * 0.1),
                      SmPlayerSkeletonBlock(
                        width: math.min(84.0, size * 0.48),
                        height: captionSpace * 0.17,
                      ),
                      SizedBox(height: captionSpace * 0.06),
                      SmPlayerSkeletonBlock(
                        width: math.min(32.0, size * 0.18),
                        height: captionSpace * 0.13,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
