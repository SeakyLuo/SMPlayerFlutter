part of 'now_playing_gallery_stage.dart';

class _GalleryCaption extends StatelessWidget {
  const _GalleryCaption({
    required this.album,
    required this.subtitle,
    required this.openLabel,
    required this.onOpenAlbum,
  });

  final GalleryAlbum album;
  final Widget? subtitle;
  final String openLabel;
  final ValueChanged<GalleryAlbum>? onOpenAlbum;

  @override
  Widget build(BuildContext context) {
    if (album.isLoading) {
      return const SizedBox(
        height: 80,
        child: Column(
          children: [
            SmPlayerSkeletonBlock(width: 142, height: 24),
            SizedBox(height: 10),
            SmPlayerSkeletonBlock(width: 104, height: 16),
          ],
        ),
      );
    }
    final theme = Theme.of(context);
    final title = Text(
      album.title,
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    );
    final onOpen = onOpenAlbum;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              if (onOpen == null)
                title
              else
                Tooltip(
                  message: openLabel,
                  child: TextButton(
                    onPressed: () => onOpen(album),
                    child: title,
                  ),
                ),
              const SizedBox(height: 3),
              subtitle ??
                  Text(
                    album.artist,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
