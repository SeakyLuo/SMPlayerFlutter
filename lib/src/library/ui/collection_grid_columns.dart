import 'dart:math' as math;
import 'dart:ui' show DisplayFeatureType;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;

int collectionGridColumns(BuildContext context, double width) {
  if (width < 600) return 2;
  final hasFold = MediaQuery.displayFeaturesOf(context).any(
    (feature) =>
        feature.type == DisplayFeatureType.fold ||
        feature.type == DisplayFeatureType.hinge,
  );
  return hasFold || width < 744 ? 3 : 4;
}

double collectionGridSpacing(int columns) => columns == 2 ? 12 : 26;

bool get usesMobileCollectionGrid =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

({double itemWidth, double spacing, int columns}) collectionCardLayout(
  BuildContext context,
  double width,
) {
  if (usesMobileCollectionGrid) {
    final columns = collectionGridColumns(context, width);
    final spacing = collectionGridSpacing(columns);
    return (
      itemWidth: ((width - spacing * (columns - 1)) / columns).floorToDouble(),
      spacing: spacing,
      columns: columns,
    );
  }
  const widthPerCard = 180.0;
  const spacing = 30.0;
  return (
    itemWidth: math.min(width, widthPerCard),
    spacing: spacing,
    columns: math.max(
      1,
      ((width + spacing) / (widthPerCard + spacing)).floor(),
    ),
  );
}

({
  EdgeInsets padding,
  SliverGridDelegateWithFixedCrossAxisCount delegate,
  Size cardSize,
})
collectionSliverGridLayout(
  BuildContext context,
  double width,
  EdgeInsets padding, {
  required double captionExtent,
  bool centerGrid = true,
}) {
  final contentWidth = width - padding.horizontal;
  final layout = collectionCardLayout(context, contentWidth);
  final gridWidth =
      layout.columns * layout.itemWidth + (layout.columns - 1) * layout.spacing;
  final remaining = contentWidth - gridWidth;
  final leftInset = centerGrid ? remaining / 2 : 0.0;
  final height = layout.itemWidth + captionExtent;
  return (
    padding: padding.copyWith(
      left: padding.left + leftInset,
      right: padding.right + remaining - leftInset,
    ),
    cardSize: Size(layout.itemWidth, height),
    delegate: SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: layout.columns,
      crossAxisSpacing: layout.spacing,
      mainAxisExtent: height,
      mainAxisSpacing: layout.spacing,
    ),
  );
}
