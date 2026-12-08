part of 'immersive_mode_page.dart';

Future<void> showImmersiveModeQueueSheet(
  BuildContext context, {
  VoidCallback? onLeaveImmersiveMode,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final i18n = context.smPlayerI18n;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder:
        (sheetContext) => UncontrolledProviderScope(
          container: container,
          child: SmPlayerI18nScope(
            i18n: i18n,
            child: SizedBox(
              height: double.infinity,
              child: ImmersiveModePage.queueSheet(
                onClose: () => Navigator.of(sheetContext).pop(),
                onLeaveImmersiveMode: onLeaveImmersiveMode,
              ),
            ),
          ),
        ),
  );
}

Widget _immersiveQueueSheetBody(
  BuildContext context, {
  required bool night,
  required Widget queue,
  required Widget? dialog,
}) {
  final theme = Theme.of(context);
  return Theme(
    data: theme.copyWith(
      extensions: [
        ...theme.extensions.values,
        ImmersiveModeThemeColors.of(context, night: night),
      ],
    ),
    child: SafeArea(
      top: false,
      child: Stack(
        fit: StackFit.expand,
        children: [queue, if (dialog != null) dialog],
      ),
    ),
  );
}

extension _ImmersiveModeQueueSongDialog on _ImmersiveModePageState {
  Widget _buildImmersiveSongDialog(
    LibrarySong currentSong,
    Map<int, LibrarySong> songsById,
    List<int> queueSongIds,
  ) {
    final controller = ref.read(mediaControlControllerProvider);
    final mediaState = controller.state;
    return MusicDialog(
      song: currentSong,
      initialMode: _dialogMode!,
      currentTrackId: mediaState.track.id,
      isPlaying: mediaState.isPlaying,
      queueSongIds: queueSongIds,
      canPause: mediaState.isPlaying && mediaState.track.id == currentSong.id,
      onPlay: controller.onTogglePlayPause,
      onPlayTrack: (trackId, nextQueueSongIds) {
        final song = songsById[trackId] ?? currentSong;
        controller.playTrack(
          mediaControlTrackForSong(song, context.smPlayerI18n),
          durationSeconds: song.duration.toDouble(),
          queueIndex: nextQueueSongIds.indexOf(trackId),
        );
        _replaceQueue(nextQueueSongIds);
      },
      onReveal: _revealPath,
      onClose: () => _updateImmersiveState(() => _dialogMode = null),
      onSaved: () => _handleMusicDialogSaved(currentSong),
    );
  }
}
