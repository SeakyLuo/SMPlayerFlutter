import 'package:flutter/material.dart';

import 'collection_grid_columns.dart';

class CollectionCardGrid extends StatelessWidget {
  const CollectionCardGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final layout = collectionCardLayout(context, constraints.maxWidth);
      return Wrap(
        spacing: layout.spacing,
        runSpacing: layout.spacing,
        children: [
          for (final child in children)
            SizedBox(width: layout.itemWidth, child: child),
        ],
      );
    },
  );
}
