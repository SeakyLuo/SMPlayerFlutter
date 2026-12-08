part of 'albums_page.dart';

bool _useAlbumQuickJumpPanel(double width) =>
    width < 720 || Platform.isAndroid || Platform.isIOS;

int? _mobileAlbumColumns(BuildContext context) {
  if (!Platform.isAndroid && !Platform.isIOS) return null;
  return collectionGridColumns(context, MediaQuery.sizeOf(context).width);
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
