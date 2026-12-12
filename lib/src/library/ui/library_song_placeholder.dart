import 'package:flutter/material.dart';

import '../../app/loading_state.dart';

class LibrarySongPlaceholder extends StatelessWidget {
  const LibrarySongPlaceholder({super.key, this.height});
  final double? height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height ?? (MediaQuery.sizeOf(context).width <= 720 ? 78 : 82),
    child: const Padding(
      padding: EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: SmPlayerSkeletonShimmer(
        child: Row(
          children: [
            SmPlayerSkeletonBlock(
              width: 56,
              height: double.infinity,
              radius: 8,
            ),
            SizedBox(width: 14),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: SmPlayerSkeletonBlock(height: 12, width: 180, radius: 0),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
