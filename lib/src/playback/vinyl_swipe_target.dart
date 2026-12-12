typedef VinylSwipeTarget =
    ({int songId, String artworkPath, Future<bool> Function() play});

typedef ResolveVinylSwipe = VinylSwipeTarget? Function(bool forward);
