part of 'library_page_actions.dart';

Future<void> playSongNextWithUndo({
  required BuildContext context,
  required WidgetRef ref,
  required SmPlayerI18n i18n,
  required List<int> persistedSongIds,
  required int songId,
  required String songTitle,
}) => runMusicShareAction(context, () async {
  final previousSongIds = effectiveNowPlayingSongIds(ref, persistedSongIds);
  final controller = ref.read(mediaControlControllerProvider);
  final currentIndex = currentQueueIndexForPlaybackOccurrence(
    controller.state,
    previousSongIds,
  );
  final nextIndex = currentIndex + 1;
  if ((currentIndex >= 0 && previousSongIds[currentIndex] == songId) ||
      (nextIndex < previousSongIds.length &&
          previousSongIds[nextIndex] == songId)) {
    return;
  }

  final nextSongIds = previousSongIds.toList();
  final existingIndex = nextSongIds.indexOf(songId);
  if (existingIndex >= 0) nextSongIds.removeAt(existingIndex);
  nextSongIds.insert(
    existingIndex >= 0 && existingIndex < nextIndex ? nextIndex - 1 : nextIndex,
    songId,
  );
  final save = setNowPlayingQueue(ref, nextSongIds);
  syncMediaControlForQueueChange(
    mediaController: controller,
    currentSongIds: previousSongIds,
    nextSongIds: nextSongIds,
  );
  await save;
  if (!context.mounted ||
      !listEquals(
        effectiveNowPlayingSongIds(ref, persistedSongIds),
        nextSongIds,
      )) {
    return;
  }
  showUndoableNotification(
    context: context,
    i18n: i18n,
    message: i18n.t('notification.playNext', {'title': songTitle}),
    onUndo: () async {
      final currentSongIds = effectiveNowPlayingSongIds(ref, persistedSongIds);
      if (!listEquals(currentSongIds, nextSongIds)) return;
      final save = setNowPlayingQueue(ref, previousSongIds);
      syncMediaControlForQueueChange(
        mediaController: controller,
        currentSongIds: currentSongIds,
        nextSongIds: previousSongIds,
      );
      await save;
    },
  );
});

List<int> _newQueueSongIds(List<int> currentSongIds, List<int> songIds) {
  final seen = currentSongIds.toSet();
  return songIds.where(seen.add).toList();
}

Future<void> addSongsToNowPlaying(WidgetRef ref, List<int> songIds) async {
  final snapshot = await _readLibraryContentData(ref);
  final currentSongIds = currentNowPlayingSongIds(ref, snapshot);
  final addedSongIds = _newQueueSongIds(currentSongIds, songIds);
  if (addedSongIds.isEmpty) return;
  await setNowPlayingQueue(ref, [...currentSongIds, ...addedSongIds]);
}

Future<void> addSongsToNowPlayingWithUndo({
  required BuildContext context,
  required WidgetRef ref,
  required SmPlayerI18n i18n,
  required List<int> songIds,
}) => runMusicShareAction(context, () async {
  if (songIds.isEmpty) {
    return;
  }
  final snapshot = await _readLibraryContentData(ref);
  final currentSongIds = currentNowPlayingSongIds(ref, snapshot);
  final addedSongIds = _newQueueSongIds(currentSongIds, songIds);
  if (addedSongIds.isEmpty) return;
  final queueAfterAdd = [...currentSongIds, ...addedSongIds];
  await setNowPlayingQueue(ref, queueAfterAdd);
  if (!context.mounted) return;
  final songsById = await _notificationSongMap(ref, snapshot, addedSongIds);
  if (!context.mounted) {
    return;
  }
  showUndoableNotification(
    context: context,
    i18n: i18n,
    message: songsAddedUndoMessage(
      i18n: i18n,
      songIds: addedSongIds,
      songsById: songsById,
      target: i18n.t('common.nowPlaying'),
    ),
    onUndo: () async {
      try {
        final currentSongIds = effectiveNowPlayingSongIds(ref, queueAfterAdd);
        final added = addedSongIds.toSet();
        final restoredSongIds =
            currentSongIds.where((songId) => !added.contains(songId)).toList();
        final save = setNowPlayingQueue(ref, restoredSongIds);
        syncMediaControlForQueueChange(
          mediaController: ref.read(mediaControlControllerProvider),
          currentSongIds: currentSongIds,
          nextSongIds: restoredSongIds,
        );
        await save;
      } catch (error) {
        if (context.mounted) {
          showAppNotification(
            context: context,
            message: context.smPlayerI18n.t(
              error is MusicShareException
                  ? error.messageKey
                  : 'song.updateFailed',
            ),
          );
        }
      }
    },
  );
});
