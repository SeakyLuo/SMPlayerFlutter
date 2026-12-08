import 'dart:ui' show DisplayFeatureType;

import 'package:flutter/material.dart';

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
