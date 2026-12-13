part of 'headered_playlist_control.dart';

const _compactPlaylistListGutter = 10.0;
const _widePlaylistListGutter = 40.0;
const _playlistScrollTrackWidth = 10.0;

class _HeaderedPlaylistListSliver extends StatelessWidget {
  const _HeaderedPlaylistListSliver({
    required this.showAlbum,
    required this.entries,
    this.totalCount,
    this.entryBuilder,
    required this.bottomPadding,
  });

  final bool showAlbum;
  final List<PlaylistControlEntry> entries;
  final int? totalCount;
  final PlaylistControlEntry? Function(int)? entryBuilder;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width <= 720;
    final colors = HeaderedPlaylistThemeColors.of(context);
    final listSurface =
        compact ? colors.compactListSurface : colors.listSurface;
    final listBorder = compact ? colors.compactListBorder : colors.listBorder;
    final listShadows =
        compact
            ? colors.compactListShadows
            : [
              BoxShadow(
                color: colors.listShadow,
                offset: const Offset(0, 14),
                blurRadius: 34,
              ),
            ];
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(
        compact ? _compactPlaylistListGutter : _widePlaylistListGutter,
        compact ? 0 : 18,
        compact ? _compactPlaylistListGutter : _widePlaylistListGutter,
        bottomPadding,
      ),
      sliver: DecoratedSliver(
        decoration: BoxDecoration(
          color: listSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: listBorder),
          boxShadow: listShadows,
        ),
        sliver: SliverMainAxisGroup(
          slivers: [
            if (!compact)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: _HeaderedPlaylistListHeader(showAlbum: showAlbum),
                ),
              ),
            SliverPadding(
              key: const ValueKey('HeaderedPlaylist.PlaylistPadding'),
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 0 : 10,
                vertical: 0,
              ),
              sliver: PlaylistControlSliver(
                entries: entries,
                totalCount: totalCount,
                entryBuilder: entryBuilder,
                itemShellBuilder: (context, index, item) {
                  if (!compact) {
                    return item;
                  }
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: index == entries.length - 1 ? 0 : 2,
                    ),
                    child: item,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderedPlaylistListHeader extends StatelessWidget {
  const _HeaderedPlaylistListHeader({required this.showAlbum});

  final bool showAlbum;

  @override
  Widget build(BuildContext context) {
    final i18n = context.smPlayerI18n;
    final colors = HeaderedPlaylistThemeColors.of(context);
    final textStyle = TextStyle(
      color: colors.textMuted,
      fontSize: 14,
      fontWeight: FontWeight.w600,
      fontVariations: const [FontVariation.weight(750)],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = PlaylistControlItemMetrics.isCompactRow(
          constraints.maxWidth,
        );
        return SizedBox(
          key: const ValueKey('HeaderedPlaylist.ListHeader'),
          height: 42,
          child: Padding(
            padding:
                narrow
                    ? const EdgeInsets.all(10)
                    : const EdgeInsets.fromLTRB(18, 10, 22, 10),
            child: Row(
              children: [
                const SizedBox(width: 56),
                const SizedBox(width: 14),
                Expanded(
                  flex: showAlbum && !narrow ? 12 : 1,
                  child: Text(
                    i18n.t('headeredPlaylist.songArtist'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textStyle,
                  ),
                ),
                if (!narrow) ...[
                  const SizedBox(width: 14),
                  const SizedBox(width: 170),
                ],
                if (showAlbum && !narrow) ...[
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 7,
                    child: Text(
                      i18n.t('table.album'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textStyle,
                    ),
                  ),
                ],
                SizedBox(width: narrow ? 12 : 18),
                SizedBox(
                  key: const ValueKey('HeaderedPlaylist.DurationHeaderSlot'),
                  width:
                      narrow
                          ? PlaylistControlItemMetrics
                              .nowPlayingCompactDurationWidth
                          : 74,
                  child: OverflowBox(
                    alignment: Alignment.centerRight,
                    minWidth: 0,
                    maxWidth: double.infinity,
                    child: Text(
                      i18n.t('table.duration'),
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: textStyle,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HeaderedPlaylistScrollbar extends StatefulWidget {
  const _HeaderedPlaylistScrollbar({
    required this.controller,
    required this.collapseProgress,
    required this.bottomOffset,
  });

  final ScrollController controller;
  final double collapseProgress;
  final double bottomOffset;

  @override
  State<_HeaderedPlaylistScrollbar> createState() =>
      _HeaderedPlaylistScrollbarState();
}

class _HeaderedPlaylistScrollbarState extends State<_HeaderedPlaylistScrollbar>
    with AutoHideScrollbarVisibility {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleScroll);
  }

  @override
  void didUpdateWidget(_HeaderedPlaylistScrollbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) {
      return;
    }
    oldWidget.controller.removeListener(_handleScroll);
    widget.controller.addListener(_handleScroll);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width <= 720;
    final colors = HeaderedPlaylistThemeColors.of(context);
    return Positioned(
      key: const ValueKey('HeaderedPlaylist.Scrollbar'),
      top:
          lerpDouble(
            compact ? 324 : 358,
            compact ? 142 : 130,
            widget.collapseProgress,
          )! +
          4,
      right:
          DuoWorkspaceInset.of(context) +
          ((compact ? _compactPlaylistListGutter : _widePlaylistListGutter) -
                  _playlistScrollTrackWidth) /
              2,
      bottom: widget.bottomOffset,
      width: _playlistScrollTrackWidth,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return AnimatedBuilder(
            animation: widget.controller,
            builder: (context, _) {
              if (!widget.controller.hasClients) {
                return const SizedBox.shrink();
              }
              final position = widget.controller.position;
              final maxScrollExtent = position.maxScrollExtent;
              if (maxScrollExtent <= 0) {
                return const IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: 0,
                    duration: Duration(milliseconds: 140),
                    curve: Curves.easeOut,
                    child: SizedBox.expand(),
                  ),
                );
              }

              final scrollbarHeight = max(48.0, constraints.maxHeight);
              final contentHeight = scrollbarHeight + maxScrollExtent;
              final thumbHeight = max(
                38.0,
                (scrollbarHeight / contentHeight) * scrollbarHeight,
              );
              final thumbTop =
                  (position.pixels / maxScrollExtent) *
                  (scrollbarHeight - thumbHeight);
              final thumbColor =
                  autoHideScrollbarExpanded
                      ? colors.scrollbarThumbHover
                      : colors.scrollbarThumb;

              return AnimatedOpacity(
                opacity: autoHideScrollbarVisible ? 1 : 0,
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOut,
                child: MouseRegion(
                  onEnter: (_) {
                    setAutoHideScrollbarHovered(true);
                  },
                  onExit: (_) {
                    setAutoHideScrollbarHovered(false);
                  },
                  child: Stack(
                    children: [
                      Positioned(
                        top: thumbTop.clamp(0.0, scrollbarHeight - thumbHeight),
                        right: autoHideScrollbarExpanded ? 2 : 3,
                        width: autoHideScrollbarExpanded ? 6 : 4,
                        height: thumbHeight,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragStart: (_) {
                            beginAutoHideScrollbarDrag();
                          },
                          onVerticalDragUpdate: (details) {
                            final trackDistance = scrollbarHeight - thumbHeight;
                            final scrollDelta =
                                details.delta.dy *
                                (maxScrollExtent / trackDistance);
                            widget.controller.jumpTo(
                              (position.pixels + scrollDelta).clamp(
                                0.0,
                                maxScrollExtent,
                              ),
                            );
                          },
                          onVerticalDragEnd: (_) {
                            endAutoHideScrollbarDrag();
                          },
                          onVerticalDragCancel: () {
                            endAutoHideScrollbarDrag();
                          },
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: thumbColor,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _handleScroll() {
    if (!mounted) {
      return;
    }
    showAutoHideScrollbar();
  }
}
