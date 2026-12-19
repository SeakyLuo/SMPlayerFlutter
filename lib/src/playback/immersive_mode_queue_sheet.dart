part of 'immersive_mode_page.dart';

Future<void> showImmersiveModeQueueSheet(
  BuildContext context, {
  VoidCallback? onLeaveImmersiveMode,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  final i18n = context.smPlayerI18n;
  final mobile = mobileControls(context);
  const corners = BorderRadius.vertical(top: Radius.circular(18));
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: mobile,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: mobile ? Colors.transparent : null,
    elevation: mobile ? 0 : null,
    clipBehavior: mobile ? Clip.none : Clip.antiAlias,
    shape: const RoundedRectangleBorder(borderRadius: corners),
    builder: (sheetContext) {
      final content = UncontrolledProviderScope(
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
      );
      if (!mobile) return content;
      return ClipRRect(
        borderRadius: corners,
        child: ColoredBox(
          color: Theme.of(sheetContext).colorScheme.surfaceContainerLow,
          child: content,
        ),
      );
    },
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
  ValueChanged<int>? _queueLocateSongAction(
    VoidCallback? leaveQueue,
    ValueChanged<String>? navigate,
  ) {
    if (leaveQueue == null || navigate == null) return null;
    return (songId) => locateSongInLocal(
      context,
      songId,
      onNavigate: (location) {
        leaveQueue();
        widget.onLeaveImmersiveMode?.call();
        navigate(location);
      },
    );
  }

  Widget _buildImmersiveSongDialog(LibrarySong currentSong) {
    final controller = ref.read(mediaControlControllerProvider);
    final mediaState = controller.state;
    return MusicDialog(
      onPlaySong: (songId) => playMusicDialogSong(ref, songId),
      song: currentSong,
      initialMode: _dialogMode!,
      currentTrackId: mediaState.track.id,
      isPlaying: mediaState.isPlaying,
      canPause: mediaState.isPlaying && mediaState.track.id == currentSong.id,
      onPlay: controller.onTogglePlayPause,
      onReveal: _revealPath,
      onClose: () => _updateImmersiveState(() => _dialogMode = null),
      onSaved: () => _handleMusicDialogSaved(currentSong),
    );
  }
}
