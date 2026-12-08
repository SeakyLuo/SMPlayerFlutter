part of 'media_control.dart';

class _DuoMediaControlLayout extends StatelessWidget {
  const _DuoMediaControlLayout({
    required this.bar,
    required this.navigation,
    required this.player,
    required this.playerHeight,
  });

  final DuoTrailingBar bar;
  final Widget navigation;
  final Widget player;
  final double playerHeight;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned(
        right: 0,
        top: bar.top,
        bottom: playerHeight + 6,
        width: bar.width,
        child: SingleChildScrollView(
          key: const PageStorageKey('DuoNavigation'),
          primary: false,
          padding: const EdgeInsets.only(right: DuoRailMetrics.rightInset * 2),
          child: navigation,
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: playerHeight,
        child: player,
      ),
    ],
  );
}
