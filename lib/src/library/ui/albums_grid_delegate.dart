part of 'albums_page.dart';

(_AlbumShelfMetrics, EdgeInsets, double) _albumShelfLayout(
  BuildContext context,
  double width, {
  required bool showQuickJumpRail,
  required bool compact,
  bool multiSelect = false,
}) {
  final mobileColumns = _mobileAlbumColumns(context);
  final railGap =
      mobileColumns != null || compact
          ? _albumCompactGridShellGap
          : _albumGridShellGap;
  final padding = EdgeInsets.fromLTRB(
    12,
    8,
    12,
    mobileColumns == null && multiSelect
        ? multiSelectCommandBarScrollSpacer
        : 28,
  );
  final shelfWidth =
      width -
      (showQuickJumpRail ? _albumQuickJumpWidth + railGap : 0) -
      padding.horizontal;
  return (
    _AlbumShelfMetrics(
      width: shelfWidth,
      columns:
          mobileColumns ??
          (shelfWidth / _albumTileTrackWidth).floor().clamp(1, 12),
      caseSizeLimit:
          mobileColumns == null ? _albumTileTrackWidth : double.infinity,
      textScaler: MediaQuery.textScalerOf(context),
    ),
    padding,
    railGap,
  );
}

class _AlbumsLoadingGrid extends StatelessWidget {
  const _AlbumsLoadingGrid();

  @override
  Widget build(BuildContext context) {
    final i18n =
        context.maybeSmPlayerI18n ??
        const SmPlayerI18n(locale: smPlayerFallbackLocale, messages: {});
    final compactIndex =
        WorkspaceNavigationAppBarScope.of(context) ||
        _useAlbumQuickJumpPanel(MediaQuery.sizeOf(context).width);
    return Semantics(
      liveRegion: true,
      label: i18n.t('nowPlaying.loading'),
      child: IgnorePointer(
        child: SmPlayerSkeletonShimmer(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final (metrics, padding, railGap) = _albumShelfLayout(
                context,
                constraints.maxWidth,
                showQuickJumpRail: !compactIndex,
                compact:
                    constraints.maxWidth +
                        _albumsPagePadding(context).horizontal <
                    720,
              );
              return Row(
                children: [
                  if (!compactIndex) ...[
                    _AlbumsQuickJump(
                      activeKey: '',
                      keys: libraryQuickJumpKeys(index: i18n.libraryIndex),
                      enabledKeys: const {},
                      i18n: i18n,
                    ),
                    SizedBox(width: railGap),
                  ],
                  Expanded(
                    child: CustomScrollView(
                      primary: false,
                      physics: const NeverScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: padding,
                          sliver: SliverMainAxisGroup(
                            slivers: [
                              SliverToBoxAdapter(
                                child: _AlbumSectionHeading(
                                  label: '#',
                                  count: null,
                                  i18n: i18n,
                                ),
                              ),
                              SliverFixedExtentList.builder(
                                itemExtent: metrics.rowHeight,
                                itemCount:
                                    (constraints.maxHeight / metrics.rowHeight)
                                        .ceil(),
                                itemBuilder:
                                    (context, _) => CustomPaint(
                                      painter: _AlbumShelfLedge(
                                        Theme.of(context).colorScheme,
                                        baseline: metrics.baseline,
                                      ),
                                      child: Row(
                                        children: [
                                          for (
                                            var column = 0;
                                            column < metrics.columns;
                                            column++
                                          )
                                            Expanded(
                                              child: _AlbumShelfPlaceholder(
                                                metrics,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AlbumShelfPlaceholder extends StatelessWidget {
  const _AlbumShelfPlaceholder(this.metrics);

  final _AlbumShelfMetrics metrics;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: SizedBox(
      width: metrics.caseSize,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: metrics.baseline - metrics.caseSize),
          SmPlayerSkeletonBlock(height: metrics.caseSize, radius: 2),
          const SizedBox(height: _AlbumShelfMetrics.captionGap),
          const FractionallySizedBox(
            widthFactor: 0.72,
            child: SmPlayerSkeletonBlock(height: 14),
          ),
          const SizedBox(height: 9),
          const FractionallySizedBox(
            widthFactor: 0.48,
            child: SmPlayerSkeletonBlock(height: 10),
          ),
        ],
      ),
    ),
  );
}
