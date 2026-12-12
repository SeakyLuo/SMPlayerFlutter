part of 'popup_dialog.dart';

class _PopupDialogBackdrop extends StatelessWidget {
  const _PopupDialogBackdrop({required this.colors, required this.child});

  final PopupDialogResolvedColors colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final backdrop = ColoredBox(color: colors.overlay, child: child);
    return SizedBox.expand(
      key: const ValueKey('popup-dialog-overlay'),
      child: ClipRect(
        // AppKit views split the Flutter scene into separate backdrop layers.
        child:
            Platform.isMacOS && NativeGlassSurface.isSupported
                ? NativeGlassSurface(borderRadius: 0, child: backdrop)
                : BackdropFilter(
                  key: const ValueKey('popup-dialog-overlay-blur'),
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: backdrop,
                ),
      ),
    );
  }
}
