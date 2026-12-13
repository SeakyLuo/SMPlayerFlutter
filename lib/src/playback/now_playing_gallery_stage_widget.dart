part of 'now_playing_gallery_stage.dart';

class NowPlayingGalleryStage extends StatefulWidget {
  const NowPlayingGalleryStage({
    super.key,
    required this.albums,
    required this.onFocusWindow,
    required this.playingAlbumKey,
    required this.i18n,
    this.quickJumpOffsets,
    this.onOpenAlbum,
    this.onCoverMenu,
    this.buildCoverActions,
    this.buildSubtitle,
    this.onDismissCover,
    this.locateRevision = 0,
    this.initialDropKey,
  });

  final GalleryAlbums albums;
  final ValueChanged<int> onFocusWindow;
  final Object? playingAlbumKey;
  final SmPlayerI18n i18n;
  final Map<String, int>? quickJumpOffsets;
  final ValueChanged<GalleryAlbum>? onOpenAlbum;
  final Future<void> Function(GalleryAlbum album, Offset position)? onCoverMenu;
  final Widget Function(GalleryAlbum album, ValueListenable<bool> hovered)?
  buildCoverActions;
  final Widget Function(GalleryAlbum album)? buildSubtitle;
  final ValueChanged<GalleryAlbum>? onDismissCover;
  final int locateRevision;
  final Object? initialDropKey;

  @override
  State<NowPlayingGalleryStage> createState() => _NowPlayingGalleryStageState();
}

extension _GalleryNavigation on _NowPlayingGalleryStageState {
  void _handleWheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        event.kind != PointerDeviceKind.mouse ||
        event.scrollDelta.dx != 0 ||
        event.scrollDelta.dy == 0) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final step = event.scrollDelta.dy > 0 ? 1 : -1;
      _focusAlbum((_targetIndex ?? _focusedIndex) + step);
    });
  }

  Widget _buildQuickJump(Map<String, int> offsets) {
    final keys = libraryQuickJumpKeys(index: widget.i18n.libraryIndex);
    final focusedKey =
        offsets.entries.lastWhere((entry) => entry.value <= _focusedIndex).key;
    return LayoutBuilder(
      builder: (context, constraints) {
        final keyWidth = (constraints.maxWidth / keys.length).clamp(24.0, 32.0);
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final key in keys)
                  SizedBox(
                    width: keyWidth,
                    height: 32,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor:
                            key == focusedKey
                                ? Theme.of(context).colorScheme.primaryContainer
                                : null,
                      ),
                      onPressed:
                          offsets.containsKey(key)
                              ? () {
                                _setAlbumOpen(false);
                                _pages.jumpToPage(offsets[key]!);
                              }
                              : null,
                      child: Text(key),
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

// Keep queue identity available for navigation without building offscreen covers.
class GalleryAlbums {
  GalleryAlbums({
    required this.keys,
    required this.indexOf,
    required this.buildAlbum,
  });

  final List<Object> keys;
  final int Function(Object? key) indexOf;
  final GalleryAlbum Function(Object key) buildAlbum;
  final _visible = <int, GalleryAlbum>{};

  int get length => keys.length;
  GalleryAlbum operator [](int index) =>
      _visible.putIfAbsent(index, () => buildAlbum(keys[index]));

  void retainRange(int first, int last) {
    _visible.removeWhere((index, _) => index < first || index > last);
  }
}

// Scoped to one layout. During spine hover only the cases changing depth
// need new projections and action layers.
class _GallerySideCache {
  (double, double)? _camera;
  final _resting = <int, List<_GalleryCaseFace>>{};
  final _layers = <_GalleryCaseFace, Widget>{};
  Widget? _foreground;
  List<_GalleryCaseFace> front = const [];
  List<_GalleryCaseFace> sides = const [];
  late Offset Function(int) offset;

  void begin(double page, double opening) {
    final camera = (page, opening);
    if (_camera != camera) {
      _camera = camera;
      _resting.clear();
      _layers.clear();
      _foreground = null;
      front = const [];
    }
  }

  List<_GalleryCaseFace> project(
    int index,
    double depth,
    List<_GalleryCaseFace> Function(int) build,
  ) {
    if (depth != 0) return build(index);
    return _resting.putIfAbsent(index, () => build(index));
  }

  Widget foreground(double depth, Widget Function() build) {
    if (depth != 0) {
      _foreground = null;
      return build();
    }
    return _foreground ??= build();
  }

  Widget layer(_GalleryCaseFace face, Widget Function() build) {
    if (_resting[face.albumIndex]?.contains(face) != true) return build();
    return _layers.putIfAbsent(face, build);
  }

  _GalleryCaseFace? hit(Offset position) =>
      _hitGalleryFace(position, front, offset) ??
      _hitGalleryFace(position, sides, offset);
}
