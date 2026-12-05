part of 'albums_page.dart';

int? _mobileAlbumColumns(BuildContext context) {
  if (!Platform.isAndroid && !Platform.isIOS) return null;
  final width = MediaQuery.sizeOf(context).width;
  if (width < 600) return 2;
  final hasFold = MediaQuery.displayFeaturesOf(context).any(
    (feature) =>
        feature.type == DisplayFeatureType.fold ||
        feature.type == DisplayFeatureType.hinge,
  );
  return hasFold || width < 744 ? 3 : 4;
}

EdgeInsets _albumsPagePadding(BuildContext context) {
  if (Platform.isAndroid || Platform.isIOS) {
    return const EdgeInsets.symmetric(horizontal: 10);
  }
  final compact = MediaQuery.sizeOf(context).width < 720;
  return EdgeInsets.fromLTRB(compact ? 10 : 24, 0, 24, 0);
}

class _AlbumsPagePanel extends StatelessWidget {
  const _AlbumsPagePanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: _albumsPagePadding(context),
      child: SizedBox.expand(child: child),
    );
  }
}
