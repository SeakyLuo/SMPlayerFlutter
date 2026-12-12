part of 'playlists_page.dart';

const _playlistScrollbarGutter = 18.0;

({
  EdgeInsets padding,
  SliverGridDelegateWithFixedCrossAxisCount delegate,
  Size cardSize,
})
_playlistGridLayout(BuildContext context, double width, bool workspaceAppBar) {
  final mobile = Platform.isAndroid || Platform.isIOS;
  final padding = EdgeInsets.fromLTRB(
    mobile ? 8 : 38,
    workspaceAppBar ? 20 : 8,
    mobile ? 8 : 14,
    116,
  );
  final contentWidth = width - padding.horizontal - _playlistScrollbarGutter;
  final columns = collectionGridColumns(context, contentWidth);
  final spacing = collectionGridSpacing(columns);
  final cardWidth = (contentWidth - spacing * (columns - 1)) / columns;
  final cardHeight = cardWidth + gridViewHolderHeight - gridViewHolderWidth;
  return (
    padding: padding,
    cardSize: Size(cardWidth, cardHeight),
    delegate: SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: columns,
      mainAxisExtent: cardHeight,
      crossAxisSpacing: spacing,
      mainAxisSpacing: spacing,
    ),
  );
}

class _PlaylistGridLoadingState extends StatelessWidget {
  const _PlaylistGridLoadingState({required this.useWorkspaceAppBar});
  final bool useWorkspaceAppBar;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.smPlayerI18n.t('nowPlaying.loading'),
    child: ExcludeSemantics(
      child: IgnorePointer(
        child: SmPlayerSkeletonShimmer(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final grid = _playlistGridLayout(
                context,
                constraints.maxWidth,
                useWorkspaceAppBar,
              );
              final rows =
                  (constraints.maxHeight /
                          (grid.cardSize.height +
                              grid.delegate.mainAxisSpacing))
                      .ceil();
              return Padding(
                padding: const EdgeInsets.only(right: _playlistScrollbarGutter),
                child: GridView.builder(
                  primary: false,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: grid.padding,
                  gridDelegate: grid.delegate,
                  itemCount: grid.delegate.crossAxisCount * rows,
                  itemBuilder:
                      (_, _) => const Padding(
                        padding: EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AspectRatio(
                              aspectRatio: 1,
                              child: SmPlayerSkeletonBlock(
                                height: 1,
                                radius: 8,
                              ),
                            ),
                            SizedBox(height: 12),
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
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}
