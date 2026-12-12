part of 'albums_page.dart';

const _albumMobileColumnGap = 12.0;
const _albumMobileGridPadding = EdgeInsets.fromLTRB(4, 8, 4, 28);

double _mobileAlbumRowHeight(double gridWidth, int columns) =>
    (gridWidth -
            _albumMobileGridPadding.horizontal -
            _albumMobileColumnGap * (columns - 1)) /
        columns +
    60;

SliverGridDelegate _mobileAlbumGridDelegate(int columns, double rowHeight) =>
    SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: columns,
      crossAxisSpacing: _albumMobileColumnGap,
      mainAxisExtent: rowHeight,
    );

class _AlbumsLoadingGrid extends StatelessWidget {
  const _AlbumsLoadingGrid();

  @override
  Widget build(BuildContext context) {
    final columns = _mobileAlbumColumns(context);
    if (columns == null) {
      return const SmPlayerLoadingState(layout: SmPlayerLoadingLayout.grid);
    }
    return Semantics(
      liveRegion: true,
      label: context.maybeSmPlayerI18n?.t('nowPlaying.loading'),
      child: IgnorePointer(
        child: SmPlayerSkeletonShimmer(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final rowHeight = _mobileAlbumRowHeight(
                constraints.maxWidth,
                columns,
              );
              return GridView.builder(
                primary: false,
                physics: const NeverScrollableScrollPhysics(),
                padding: _albumMobileGridPadding,
                gridDelegate: _mobileAlbumGridDelegate(columns, rowHeight),
                itemCount: (constraints.maxHeight / rowHeight).ceil() * columns,
                itemBuilder:
                    (_, _) => const Padding(
                      padding: EdgeInsets.all(7),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                            aspectRatio: 1,
                            child: SmPlayerSkeletonBlock(height: 1, radius: 8),
                          ),
                          SizedBox(height: 16),
                          FractionallySizedBox(
                            widthFactor: 0.72,
                            child: SmPlayerSkeletonBlock(height: 14),
                          ),
                          SizedBox(height: 9),
                          FractionallySizedBox(
                            widthFactor: 0.48,
                            child: SmPlayerSkeletonBlock(height: 10),
                          ),
                        ],
                      ),
                    ),
              );
            },
          ),
        ),
      ),
    );
  }
}
