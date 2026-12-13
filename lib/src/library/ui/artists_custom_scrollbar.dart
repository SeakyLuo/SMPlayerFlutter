part of 'artists_page.dart';

class _ArtistsCustomScrollbar extends StatefulWidget {
  const _ArtistsCustomScrollbar({
    super.key,
    required this.positionKey,
    required this.thumbKey,
    required this.controller,
    required this.right,
  });

  final Key positionKey;
  final Key thumbKey;
  final ScrollController controller;
  final double right;

  @override
  State<_ArtistsCustomScrollbar> createState() =>
      _ArtistsCustomScrollbarState();
}

class _ArtistsCustomScrollbarState extends State<_ArtistsCustomScrollbar>
    with AutoHideScrollbarVisibility {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(showAutoHideScrollbar);
  }

  @override
  void didUpdateWidget(_ArtistsCustomScrollbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) {
      return;
    }
    oldWidget.controller.removeListener(showAutoHideScrollbar);
    widget.controller.addListener(showAutoHideScrollbar);
  }

  @override
  void dispose() {
    widget.controller.removeListener(showAutoHideScrollbar);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      key: widget.positionKey,
      top: 0,
      right: widget.right,
      bottom: 0,
      width: _artistsScrollbarWidth,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return AnimatedBuilder(
            animation: widget.controller,
            builder: (context, _) {
              if (!widget.controller.hasClients) {
                return const SizedBox.shrink();
              }
              if (widget.controller.positions.length != 1) {
                return const SizedBox.shrink();
              }

              final position = widget.controller.position;
              final maxScrollTop = position.maxScrollExtent;
              if (maxScrollTop <= 1) {
                return const SizedBox.shrink();
              }

              final trackHeight = constraints.maxHeight;
              final scrollHeight = trackHeight + maxScrollTop;
              final thumbHeight = max(
                38.0,
                (trackHeight / scrollHeight) * trackHeight,
              );
              final trackRange = trackHeight - thumbHeight;
              if (trackRange <= 0) {
                return const SizedBox.shrink();
              }
              final thumbTop = (position.pixels / maxScrollTop) * trackRange;
              final expanded = autoHideScrollbarExpanded;
              final brightness = Theme.of(context).brightness;
              final thumbColor =
                  expanded
                      ? _ArtistsColors.scrollbarThumbHover(brightness)
                      : _ArtistsColors.scrollbarThumb(brightness);

              return MouseRegion(
                onEnter: (_) {
                  setAutoHideScrollbarHovered(true);
                },
                onExit: (_) {
                  setAutoHideScrollbarHovered(false);
                },
                child: Stack(
                  children: [
                    const Positioned.fill(child: SizedBox.expand()),
                    AnimatedOpacity(
                      opacity: autoHideScrollbarVisible ? 1 : 0,
                      duration: const Duration(milliseconds: 140),
                      curve: Curves.easeOut,
                      child: Stack(
                        children: [
                          Positioned(
                            top: thumbTop.clamp(0.0, trackRange),
                            right: expanded ? 1 : 2,
                            left: expanded ? 1 : 2,
                            height: thumbHeight,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onVerticalDragStart: (_) {
                                beginAutoHideScrollbarDrag();
                              },
                              onVerticalDragUpdate: (details) {
                                final scrollDelta =
                                    details.delta.dy *
                                    (maxScrollTop / trackRange);
                                widget.controller.jumpTo(
                                  (position.pixels + scrollDelta).clamp(
                                    0.0,
                                    maxScrollTop,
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
                                key: widget.thumbKey,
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
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
