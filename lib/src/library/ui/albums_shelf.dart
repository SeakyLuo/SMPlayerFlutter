part of 'albums_page.dart';

const _albumSectionHeaderHeight = 40.0;

Map<String, double> _albumSectionOffsets(
  Map<String, List<AlbumView>> sections, {
  required int columns,
  required double rowHeight,
  required double topPadding,
}) {
  final offsets = <String, double>{};
  var offset = topPadding;
  for (final section in sections.entries) {
    offsets[section.key] = offset;
    final rows = (section.value.length + columns - 1) ~/ columns;
    offset += _albumSectionHeaderHeight + rows * rowHeight;
  }
  return offsets;
}

class _AlbumShelfMetrics {
  _AlbumShelfMetrics({
    required double width,
    required this.columns,
    required double caseSizeLimit,
    required TextScaler textScaler,
  }) : pitch = width / columns,
       caseSize = min(caseSizeLimit, width / columns * 0.91),
       labelHeight =
           (textScaler.scale(titleSize) + textScaler.scale(artistSize)) *
               lineHeight +
           lineGap;

  static const titleSize = 15.0;
  static const artistSize = 12.0;
  static const lineHeight = 1.35;
  static const lineGap = 3.0;
  static const captionGap = 12.0;

  final int columns;
  final double pitch;
  final double caseSize;
  final double labelHeight;
  double get baseline => caseSize + 18;
  double get rowHeight => baseline + captionGap + labelHeight + 12;
}

class _AlbumsShelf extends StatelessWidget {
  const _AlbumsShelf({
    required this.controller,
    required this.i18n,
    required this.albums,
    required this.sections,
    required this.metrics,
    required this.padding,
    required this.multiSelect,
    required this.isSelected,
    required this.onSelect,
    required this.onPlay,
    required this.onAdd,
    required this.onContextMenu,
  });

  final ScrollController controller;
  final SmPlayerI18n i18n;
  final List<AlbumView> albums;
  final Map<String, List<AlbumView>> sections;
  final _AlbumShelfMetrics metrics;
  final EdgeInsets padding;
  final bool multiSelect;
  final bool Function(AlbumView) isSelected;
  final ValueChanged<AlbumView> onSelect;
  final ValueChanged<AlbumView> onPlay;
  final Future<void> Function(AlbumView, Offset) onAdd;
  final void Function(AlbumView, Offset) onContextMenu;

  Widget _buildRows(List<AlbumView> group) {
    final columns = metrics.columns;
    final rowCount = (group.length + columns - 1) ~/ columns;
    final groupExtent = rowCount * metrics.rowHeight;
    final rows = SliverFixedExtentList.builder(
      itemExtent: metrics.rowHeight,
      itemCount: rowCount,
      itemBuilder: (context, rowIndex) {
        final first = rowIndex * columns;
        final last = min(first + columns, group.length);
        final row = group.sublist(first, last);
        final positions = row.asMap().entries;
        return CustomPaint(
          painter: _AlbumShelfLedge(
            Theme.of(context).colorScheme,
            baseline: metrics.baseline,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final entry in positions) _buildCase(context, entry),
            ],
          ),
        );
      },
    );
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final cacheStart = constraints.scrollOffset + constraints.cacheOrigin;
        if (cacheStart >= groupExtent ||
            (constraints.remainingCacheExtent == 0 &&
                constraints.remainingPaintExtent == 0)) {
          // Keep the group's scroll extent without laying out an offscreen row.
          return SliverToBoxAdapter(child: SizedBox(height: groupExtent));
        }
        return rows;
      },
    );
  }

  Widget _buildCase(BuildContext context, MapEntry<int, AlbumView> entry) {
    final album = entry.value;
    final cover = album.coverTransition;
    final checked = multiSelect && isSelected(album);
    return Positioned(
      key: ValueKey(album.selectionKey),
      left: entry.key * metrics.pitch,
      width: metrics.pitch,
      top: 0,
      height: metrics.rowHeight - 8,
      child: Semantics(
        label: '${album.name} · ${album.artist}',
        selected: multiSelect ? checked : null,
        child: _AlbumShelfItemSurface(
          coverTop: metrics.baseline - metrics.caseSize,
          coverHeight: metrics.caseSize,
          multiSelect: multiSelect,
          onPlay: () => onPlay(album),
          onAdd: (position) => onAdd(album, position),
          buildChild:
              (frontFacing, pointerDelta) => GestureDetector(
                onSecondaryTapDown:
                    (details) => onContextMenu(album, details.globalPosition),
                onLongPressStart:
                    mobileControls(context) && multiSelect
                        ? null
                        : (details) =>
                            onContextMenu(album, details.globalPosition),
                child: InkWell(
                  onTap: () => onSelect(album),
                  splashFactory: NoSplash.splashFactory,
                  borderRadius: BorderRadius.circular(8),
                  child: Stack(
                    fit: StackFit.expand,
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: (metrics.pitch - metrics.caseSize) / 2,
                        top: metrics.baseline - metrics.caseSize,
                        width: metrics.caseSize,
                        height: metrics.caseSize,
                        child: AlbumCoverHero(
                          transition: cover,
                          child: AlbumShelfCase(
                            album: GalleryAlbum(
                              key: album.selectionKey,
                              selection:
                                  multiSelect
                                      ? (
                                        checked: checked,
                                        onToggle: () => onSelect(album),
                                      )
                                      : null,
                              artworkPath: cover.artworkPath,
                              title: album.name,
                              trackTitle: album.name,
                              artist: album.artist,
                            ),
                            size: metrics.caseSize,
                            frontFacing: frontFacing,
                            pointerDelta: pointerDelta,
                          ),
                        ),
                      ),
                      Positioned(
                        top: metrics.baseline + _AlbumShelfMetrics.captionGap,
                        left: (metrics.pitch - metrics.caseSize) / 2,
                        width: metrics.caseSize,
                        child: ExcludeSemantics(
                          child: _AlbumShelfCaption(
                            title: album.name,
                            artist: album.artist,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shellColors = ShellThemeColors.of(context);
    final headingSurface =
        WorkspaceNavigationAppBarScope.of(context)
            ? shellColors.workspaceSolidSurface
            : shellColors.workspaceSurface;
    return SmPlayerAutoHideScrollbar(
      controller: controller,
      trailingGutter: padding.right,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: CustomScrollView(
          controller: controller,
          slivers: [
            SliverPadding(
              padding: padding,
              sliver: SliverMainAxisGroup(
                slivers: [
                  if (sections.isEmpty) _buildRows(albums),
                  for (final section in sections.entries)
                    SliverMainAxisGroup(
                      key: ValueKey('Albums.ShelfSection.${section.key}'),
                      slivers: [
                        PinnedHeaderSliver(
                          child: ColoredBox(
                            color: headingSurface,
                            child: _AlbumSectionHeading(
                              label: section.key,
                              count: section.value.length,
                              i18n: i18n,
                            ),
                          ),
                        ),
                        _buildRows(section.value),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlbumShelfItemSurface extends StatefulWidget {
  const _AlbumShelfItemSurface({
    required this.buildChild,
    required this.multiSelect,
    required this.onPlay,
    required this.onAdd,
    required this.coverTop,
    required this.coverHeight,
  });

  final Widget Function(bool frontFacing, ValueNotifier<Offset> pointerDelta)
  buildChild;
  final bool multiSelect;
  final VoidCallback onPlay;
  final Future<void> Function(Offset) onAdd;
  final double coverTop;
  final double coverHeight;

  @override
  State<_AlbumShelfItemSurface> createState() => _AlbumShelfItemSurfaceState();
}

class _AlbumShelfItemSurfaceState extends State<_AlbumShelfItemSurface> {
  bool _hovered = false;
  bool _hasFocus = false;
  bool _addMenuOpen = false;
  final _pointerDelta = ValueNotifier(Offset.zero);

  @override
  void dispose() {
    _pointerDelta.dispose();
    super.dispose();
  }

  Future<void> _openAddMenu(Offset position) async {
    if (_addMenuOpen) return;
    setState(() => _addMenuOpen = true);
    try {
      await widget.onAdd(position);
    } finally {
      if (mounted) {
        setState(() => _addMenuOpen = false);
        if (!_hovered) _pointerDelta.value = Offset.zero;
      }
    }
  }

  void _updateTilt(Offset position, Rect cover) {
    if (_addMenuOpen) return;
    _pointerDelta.value =
        cover.contains(position) && !MediaQuery.disableAnimationsOf(context)
            ? (position - cover.center) / (cover.width / 2)
            : Offset.zero;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.multiSelect) return widget.buildChild(false, _pointerDelta);

    final showActions = _hovered || _hasFocus || _addMenuOpen;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Use a fixed hit area so the cover does not tilt out from under the mouse.
        final cover = Rect.fromLTWH(
          (constraints.maxWidth - widget.coverHeight) / 2,
          widget.coverTop - AlbumShelfCase.hoverLift(widget.coverHeight),
          widget.coverHeight,
          widget.coverHeight,
        );
        return MouseRegion(
          onEnter: (event) {
            setState(() => _hovered = true);
            _updateTilt(event.localPosition, cover);
          },
          onHover: (event) => _updateTilt(event.localPosition, cover),
          onExit: (_) {
            setState(() => _hovered = false);
            if (!_addMenuOpen) _pointerDelta.value = Offset.zero;
          },
          child: Focus(
            canRequestFocus: false,
            onFocusChange: (value) => setState(() => _hasFocus = value),
            child: Stack(
              fit: StackFit.expand,
              children: [
                widget.buildChild(showActions, _pointerDelta),
                if (mobileControls(context) && !showActions)
                  Positioned(
                    left: cover.right - 51,
                    top: widget.coverTop + widget.coverHeight - 51,
                    child: ArtworkFloatingActionButton(
                      tooltip: context.smPlayerI18n.t('detail.playAlbum'),
                      showTooltip: false,
                      icon: const SmPlayerPlayIcon(
                        size: 20,
                        color: Colors.white,
                      ),
                      size: 44,
                      onPressed: widget.onPlay,
                    ),
                  ),
                AnimatedPositioned(
                  left: 0,
                  right: 0,
                  top:
                      widget.coverTop -
                      (showActions
                          ? AlbumShelfCase.hoverLift(widget.coverHeight)
                          : 0),
                  height: widget.coverHeight,
                  duration: AlbumShelfCase.hoverDuration(context),
                  curve: AlbumShelfCase.hoverCurve,
                  child: Center(
                    child: IgnorePointer(
                      ignoring: !showActions,
                      child: Opacity(
                        opacity: showActions ? 1 : 0,
                        alwaysIncludeSemantics: true,
                        child: AlbumArtworkActions(
                          onPlay: widget.onPlay,
                          onAdd:
                              (position) => unawaited(_openAddMenu(position)),
                          showTooltip: false,
                          glassVisible: showActions,
                        ),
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
  }
}

class _AlbumShelfCaption extends StatelessWidget {
  const _AlbumShelfCaption({required this.title, required this.artist});

  final String title;
  final String artist;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: _AlbumShelfMetrics.titleSize,
            height: _AlbumShelfMetrics.lineHeight,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: _AlbumShelfMetrics.lineGap),
        Text(
          artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: _AlbumShelfMetrics.artistSize,
            height: _AlbumShelfMetrics.lineHeight,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _AlbumShelfLedge extends CustomPainter {
  const _AlbumShelfLedge(this.scheme, {required this.baseline});

  final ColorScheme scheme;
  final double baseline;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = RRect.fromLTRBR(
      0,
      baseline + 1,
      size.width,
      baseline + 4,
      const Radius.circular(1),
    );
    canvas.drawRRect(
      edge.shift(const Offset(0, 2)),
      Paint()
        ..color = scheme.shadow.withValues(alpha: 0.12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    final top =
        Path()
          ..moveTo(0, baseline + 1)
          ..lineTo(8, baseline - 5)
          ..lineTo(size.width - 8, baseline - 5)
          ..lineTo(size.width, baseline + 1)
          ..close();
    canvas.drawPath(
      top,
      Paint()
        ..color = Color.alphaBlend(
          scheme.outline.withValues(alpha: 0.09),
          scheme.surface,
        ),
    );
    canvas.drawRRect(
      edge,
      Paint()
        ..color = Color.alphaBlend(
          scheme.outline.withValues(alpha: 0.15),
          scheme.surface,
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _AlbumShelfLedge oldDelegate) =>
      oldDelegate.scheme != scheme || oldDelegate.baseline != baseline;
}

class _AlbumSectionHeading extends StatelessWidget {
  const _AlbumSectionHeading({
    required this.label,
    required this.count,
    required this.i18n,
  });

  final String label;
  final int? count;
  final SmPlayerI18n i18n;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: _albumSectionHeaderHeight,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 7, end: 7),
        child: Semantics(
          header: true,
          child: Row(
            children: [
              Text(
                label,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 10),
              if (count case final albumCount?)
                Flexible(
                  child: Text(
                    i18n.t('cards.albumCount', {'count': albumCount}),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                const Flexible(
                  child: SmPlayerSkeletonBlock(width: 64, height: 12),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
