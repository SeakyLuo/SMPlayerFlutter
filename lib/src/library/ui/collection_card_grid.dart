import 'package:flutter/material.dart';

import 'collection_grid_columns.dart';

class CollectionCardGrid extends StatelessWidget {
  const CollectionCardGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final columns = collectionGridColumns(context, width);
      final spacing = collectionGridSpacing(columns);
      final itemWidth =
          ((width - spacing * (columns - 1)) / columns).floorToDouble();
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final child in children)
            SizedBox(width: itemWidth, child: child),
        ],
      );
    },
  );
}
