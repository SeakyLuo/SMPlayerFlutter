part of 'artists_page.dart';

class _ArtistsDetailLoadingState extends StatelessWidget {
  const _ArtistsDetailLoadingState({
    required this.i18n,
    this.header,
    this.headerHeight = 108,
    this.albumListTopPadding = 22,
    this.albumCount = 2,
    this.songCount = 4,
  });

  final SmPlayerI18n i18n;
  final Widget? header;
  final double headerHeight;
  final double albumListTopPadding;
  final int albumCount;
  final int songCount;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width <= 720;
    return ColoredBox(
      key: const ValueKey('Artists.DetailSurface'),
      color: _ArtistsColors.detailBackground(brightness),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (headerHeight > 0)
            SizedBox(
              height: headerHeight,
              child:
                  header ??
                  DecoratedBox(
                    decoration: _ArtistsColors.detailHeaderDecoration(
                      brightness,
                    ),
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(28, 22, 28, 18),
                      child: SmPlayerSkeletonShimmer(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SmPlayerSkeletonBlock(width: 156, height: 28),
                            SizedBox(height: 10),
                            SmPlayerSkeletonBlock(width: 104, height: 14),
                          ],
                        ),
                      ),
                    ),
                  ),
            ),
          Expanded(
            child: Semantics(
              container: true,
              label: i18n.t('nowPlaying.loading'),
              child: ExcludeSemantics(
                child: IgnorePointer(
                  child: ListView(
                    primary: false,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      18,
                      albumListTopPadding,
                      18,
                      0,
                    ),
                    children: [
                      for (var index = 0; index < min(2, albumCount); index++)
                        _ArtistAlbumLoadingCard(
                          compact: compact,
                          artworkSize: width <= 860 ? 64 : 80,
                          rowCount: min(2, (songCount / albumCount).ceil()),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ArtistAlbumLoadingCard extends StatelessWidget {
  const _ArtistAlbumLoadingCard({
    required this.compact,
    required this.artworkSize,
    required this.rowCount,
  });

  final bool compact;
  final double artworkSize;
  final int rowCount;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final border = _ArtistsColors.panelBorder(brightness);
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 12 : 22),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _ArtistsColors.albumSection(brightness),
          borderRadius: BorderRadius.circular(compact ? 8 : 10),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: compact ? 88 : 112,
              padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 18),
              child: SmPlayerSkeletonShimmer(
                child: LayoutBuilder(
                  builder:
                      (context, constraints) => Row(
                        children: [
                          if (constraints.maxWidth >= (compact ? 88 : 94)) ...[
                            SmPlayerSkeletonBlock(
                              width: artworkSize,
                              height: artworkSize,
                              radius: 8,
                            ),
                            SizedBox(width: compact ? 14 : 16),
                          ],
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SmPlayerSkeletonBlock(width: 150, height: 20),
                                SizedBox(height: 8),
                                SmPlayerSkeletonBlock(width: 92, height: 14),
                              ],
                            ),
                          ),
                        ],
                      ),
                ),
              ),
            ),
            Divider(
              height: 1,
              color: _ArtistsColors.artistSongListBorder(brightness),
            ),
            for (var index = 0; index < rowCount; index++)
              const LibrarySongPlaceholder(),
          ],
        ),
      ),
    );
  }
}
