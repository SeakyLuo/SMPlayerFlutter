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
  const _AlbumsLoadingGrid({this.hasQuickJumpRail = false});

  final bool hasQuickJumpRail;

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
        child: Padding(
          padding: EdgeInsets.only(
            left:
                _albumCompactGridShellGap +
                (hasQuickJumpRail ? 0 : _albumQuickJumpWidth),
          ),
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

class _AlbumGridDelegate extends SliverGridDelegate {
  const _AlbumGridDelegate({
    required this.crossAxisCount,
    required this.crossAxisExtent,
    required this.mainAxisExtent,
    required this.crossAxisSpacing,
  });

  final int crossAxisCount;
  final double crossAxisExtent;
  final double mainAxisExtent;
  final double crossAxisSpacing;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    return SliverGridRegularTileLayout(
      crossAxisCount: crossAxisCount,
      mainAxisStride: mainAxisExtent,
      crossAxisStride: crossAxisExtent + crossAxisSpacing,
      childMainAxisExtent: mainAxisExtent,
      childCrossAxisExtent: crossAxisExtent,
      reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(_AlbumGridDelegate oldDelegate) {
    return oldDelegate.crossAxisCount != crossAxisCount ||
        oldDelegate.crossAxisExtent != crossAxisExtent ||
        oldDelegate.mainAxisExtent != mainAxisExtent ||
        oldDelegate.crossAxisSpacing != crossAxisSpacing;
  }
}
