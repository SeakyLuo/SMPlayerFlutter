part of 'music_library_page.dart';

class _QuickJumpRail extends StatelessWidget {
  const _QuickJumpRail({
    required this.activeKey,
    required this.keys,
    required this.enabledKeys,
    required this.i18n,
    required this.onJump,
  });

  final String activeKey;
  final List<String> keys;
  final Set<String> enabledKeys;
  final SmPlayerI18n i18n;
  final ValueChanged<String> onJump;

  @override
  Widget build(BuildContext context) {
    final colors = _LibraryPalette.of(context);
    return Container(
      width: 58,
      padding: const EdgeInsets.fromLTRB(10, 42, 16, 16),
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border(right: BorderSide(color: colors.quickJumpBorder)),
      ),
      child: QuickJumpRailColumn(
        keys: keys,
        enabledKeys: enabledKeys,
        itemBuilder: (key) {
          final enabled = enabledKeys.contains(key);
          final active = activeKey == key;
          return Expanded(
            child: Center(
              child: SizedBox(
                width: 22,
                child: Tooltip(
                  message: getQuickJumpTooltip(
                    key: key,
                    enabled: enabled,
                    i18n: i18n,
                  ),
                  child: TextButton(
                    key: ValueKey('MusicLibrary.QuickJumpRail.$key'),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(22, 0),
                      foregroundColor:
                          enabled
                              ? active
                                  ? colors.accentStrong
                                  : colors.textMuted
                              : colors.disabled,
                      backgroundColor:
                          active ? colors.accentSoft : Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    onPressed:
                        enabled
                            ? () {
                              onJump(key);
                            }
                            : null,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        key,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

List<String> _quickJumpKeysForDirection(
  MusicLibrarySortDirection direction, {
  required LibraryIndex libraryIndex,
}) {
  final keys = libraryQuickJumpKeys(index: libraryIndex);
  return direction == MusicLibrarySortDirection.descending
      ? keys.reversed.toList()
      : keys;
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = _LibraryPalette.of(context);
    return DecoratedBox(
      key: const ValueKey('MusicLibrary.EmptyState'),
      decoration: BoxDecoration(
        color: colors.emptyStateSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.emptyStateBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: colors.textStrong,
                fontSize: 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (message.isNotEmpty) ...[
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Text(
                  message,
                  style: TextStyle(
                    color: colors.textMuted,
                    fontSize: 14,
                    height: 1.65,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
