import 'package:flutter/material.dart';

import 'song_artwork.dart';

String albumDetailLocation(String name, {String? unknownArtistGroup}) =>
    Uri(
      path: '/albums',
      queryParameters: {
        'album': name,
        if (unknownArtistGroup != null) 'artistGroup': unknownArtistGroup,
      },
    ).toString();

class AlbumCoverTransition {
  const AlbumCoverTransition(
    this.albumName,
    this.artworkPath, {
    this.unknownArtistGroup,
  });

  final String albumName;
  final String artworkPath;
  final String? unknownArtistGroup;
  String get location =>
      albumDetailLocation(albumName, unknownArtistGroup: unknownArtistGroup);
}

class AlbumCoverHero extends StatelessWidget {
  const AlbumCoverHero({
    super.key,
    required this.transition,
    required this.child,
  });

  final AlbumCoverTransition transition;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;

    return Hero(
      tag: (AlbumCoverTransition, transition.location),
      flightShuttleBuilder: (_, animation, direction, _, _) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SongArtwork(artworkPath: transition.artworkPath),
        );
      },
      child: child,
    );
  }
}
