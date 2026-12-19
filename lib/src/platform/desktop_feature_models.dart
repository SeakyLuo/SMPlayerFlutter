part of 'desktop_feature_service.dart';

enum DesktopFeatureCommand {
  toggleWindowVisibility,
  showWindow,
  play,
  pause,
  playPause,
  previous,
  next,
  stop,
  quickPlay,
  toggleDesktopLyrics,
  disableDesktopLyrics,
  toggleDesktopLyricsLock,
  desktopLyricsOffsetBackward,
  desktopLyricsOffsetForward,
  resetDesktopLyricsOffset,
  openSettings,
  openNowPlaying,
  quit,
  playRecentSong,
  openExternalAudioFiles,
  windowVisibilityChanged,
  windowFullScreenChanged,
  windowMaximizedChanged,
  desktopLyricsBoundsChanged,
  mediaSessionSeekTo,
  voiceCommand,
}

class DesktopFeatureAction {
  const DesktopFeatureAction(
    this.command, {
    this.songId,
    this.filePaths = const [],
    this.isWindowVisible,
    this.isWindowFullScreen,
    this.isWindowMaximized,
    this.desktopLyricsBounds,
    this.seekSeconds,
    this.voiceCommandText,
  });

  final DesktopFeatureCommand command;
  final int? songId;
  final List<String> filePaths;
  final bool? isWindowVisible;
  final bool? isWindowFullScreen;
  final bool? isWindowMaximized;
  final String? desktopLyricsBounds;
  final double? seekSeconds;
  final String? voiceCommandText;
}

class DesktopRecentSong {
  const DesktopRecentSong({
    required this.id,
    required this.title,
    required this.path,
    required this.artworkPath,
  });

  factory DesktopRecentSong.fromLibrarySong(LibrarySong song) {
    return DesktopRecentSong(
      id: song.id,
      title: song.title,
      path: song.path,
      artworkPath: song.thumbnailPath,
    );
  }

  final int id;
  final String title;
  final String path;
  final String artworkPath;
}

class DesktopTrayState {
  const DesktopTrayState({
    required this.appTitle,
    required this.isPlaying,
    required this.isWindowVisible,
    required this.quitOnClose,
    required this.recentSongs,
    required this.labels,
  });

  final String appTitle;
  final bool isPlaying;
  final bool isWindowVisible;
  final bool quitOnClose;
  final List<DesktopRecentSong> recentSongs;
  final DesktopTrayLabels labels;

  Map<String, Object> get macMenuPayload => {
    'items':
        buildDesktopTrayMenuEntries(
          this,
          includeQuit: false,
        ).map((entry) => entry.toNativeMenuItem()).toList(),
    'playbackTitle': labels.play,
    'viewTitle': labels.view,
    'nowPlayingTitle': labels.nowPlaying,
  };

  String get signature {
    final recentSignature = recentSongs
        .take(desktopRecentSongLimit)
        .map(
          (song) => '${song.id}:${song.title}:${song.path}:${song.artworkPath}',
        )
        .join('|');
    return [
      appTitle,
      isPlaying,
      isWindowVisible,
      quitOnClose,
      labels.signature,
      recentSignature,
    ].join('\n');
  }
}

class DesktopTrayLabels {
  const DesktopTrayLabels({
    required this.showWindow,
    required this.hideWindow,
    required this.play,
    required this.pause,
    required this.previous,
    required this.next,
    required this.quickPlay,
    required this.desktopLyrics,
    required this.nowPlaying,
    required this.view,
    required this.recent,
    required this.settings,
    required this.quit,
    required this.trayRunningTitle,
    required this.trayRunningBody,
  });

  factory DesktopTrayLabels.fromI18n(SmPlayerI18n i18n) {
    return DesktopTrayLabels(
      showWindow: i18n.t('tray.showWindow'),
      hideWindow: i18n.t('tray.hideWindow'),
      play: i18n.t('player.play'),
      pause: i18n.t('player.pause'),
      previous: i18n.t('player.previous'),
      next: i18n.t('player.next'),
      quickPlay: i18n.t('nowPlaying.quickPlay'),
      desktopLyrics: i18n.t('player.desktopLyrics'),
      nowPlaying: i18n.t('common.nowPlaying'),
      view: i18n.t('context.view'),
      recent: i18n.t('common.recent'),
      settings: i18n.t('common.settings'),
      quit: i18n.t('tray.quit'),
      trayRunningTitle: i18n.t('app.trayRunningTitle'),
      trayRunningBody: i18n.t('app.trayRunningBody'),
    );
  }

  final String showWindow;
  final String hideWindow;
  final String play;
  final String pause;
  final String previous;
  final String next;
  final String quickPlay;
  final String desktopLyrics;
  final String nowPlaying;
  final String view;
  final String recent;
  final String settings;
  final String quit;
  final String trayRunningTitle;
  final String trayRunningBody;

  String get signature {
    return [
      showWindow,
      hideWindow,
      play,
      pause,
      previous,
      next,
      quickPlay,
      desktopLyrics,
      nowPlaying,
      view,
      recent,
      settings,
      quit,
      trayRunningTitle,
      trayRunningBody,
    ].join('\n');
  }
}

class DesktopTrayMenuEntry {
  const DesktopTrayMenuEntry({
    required this.label,
    required this.action,
    this.songId,
    this.children = const [],
  }) : separator = false;

  const DesktopTrayMenuEntry.separator()
    : label = '',
      action = null,
      songId = null,
      children = const [],
      separator = true;

  final String label;
  final DesktopFeatureCommand? action;
  final int? songId;
  final List<DesktopTrayMenuEntry> children;
  final bool separator;

  Map<String, Object> toNativeMenuItem() => {
    'label': label,
    'separator': separator,
    if (action case final command?) 'command': command.name,
    if (songId case final id?) 'songId': id,
    if (children.isNotEmpty)
      'children': children.map((entry) => entry.toNativeMenuItem()).toList(),
  };
}

List<DesktopTrayMenuEntry> buildDesktopTrayMenuEntries(
  DesktopTrayState state, {
  bool includeQuit = true,
}) {
  final labels = state.labels;
  return [
    DesktopTrayMenuEntry(
      label: state.isWindowVisible ? labels.hideWindow : labels.showWindow,
      action: DesktopFeatureCommand.toggleWindowVisibility,
    ),
    const DesktopTrayMenuEntry.separator(),
    DesktopTrayMenuEntry(
      label: state.isPlaying ? labels.pause : labels.play,
      action: DesktopFeatureCommand.playPause,
    ),
    DesktopTrayMenuEntry(
      label: labels.previous,
      action: DesktopFeatureCommand.previous,
    ),
    DesktopTrayMenuEntry(
      label: labels.next,
      action: DesktopFeatureCommand.next,
    ),
    DesktopTrayMenuEntry(
      label: labels.quickPlay,
      action: DesktopFeatureCommand.quickPlay,
    ),
    DesktopTrayMenuEntry(
      label: labels.desktopLyrics,
      action: DesktopFeatureCommand.toggleDesktopLyrics,
    ),
    if (state.recentSongs.isNotEmpty)
      DesktopTrayMenuEntry(
        label: labels.recent,
        action: null,
        children: [
          for (final song in state.recentSongs.take(desktopRecentSongLimit))
            DesktopTrayMenuEntry(
              label: song.title,
              action: DesktopFeatureCommand.playRecentSong,
              songId: song.id,
            ),
        ],
      ),
    const DesktopTrayMenuEntry.separator(),
    DesktopTrayMenuEntry(
      label: labels.settings,
      action: DesktopFeatureCommand.openSettings,
    ),
    if (includeQuit) ...[
      const DesktopTrayMenuEntry.separator(),
      DesktopTrayMenuEntry(
        label: labels.quit,
        action: DesktopFeatureCommand.quit,
      ),
    ],
  ];
}

class TrackNotificationPayload {
  const TrackNotificationPayload({
    required this.songId,
    required this.title,
    required this.artist,
    required this.album,
    required this.artworkPath,
    this.silent = false,
  });

  final int songId;
  final String title;
  final String artist;
  final String album;
  final String artworkPath;
  final bool silent;
}

class MediaSessionDisplayState {
  const MediaSessionDisplayState({
    required this.active,
    required this.title,
    required this.artist,
    required this.album,
    required this.artworkPath,
    required this.playing,
    required this.durationSeconds,
    required this.progressSeconds,
    required this.previousLabel,
    required this.playLabel,
    required this.pauseLabel,
    required this.nextLabel,
  });

  factory MediaSessionDisplayState.fromShell({
    required LibrarySong? currentSong,
    LyricsSnapshot? lyrics,
    required SmPlayerI18n i18n,
    required bool isPlaying,
    required double durationSeconds,
    required double progressSeconds,
  }) {
    if (currentSong == null) {
      return MediaSessionDisplayState(
        active: false,
        title: '',
        artist: '',
        album: '',
        artworkPath: '',
        playing: false,
        durationSeconds: 0,
        progressSeconds: 0,
        previousLabel: i18n.t('player.previous'),
        playLabel: i18n.t('player.play'),
        pauseLabel: i18n.t('player.pause'),
        nextLabel: i18n.t('player.next'),
      );
    }
    final artist = desktopNotificationArtist(currentSong, i18n);
    final line = _playbackLyric(
      lyrics,
      currentSong,
      progressSeconds,
      durationSeconds,
    );
    return MediaSessionDisplayState(
      active: true,
      title:
          line.isEmpty ? currentSong.title : '${currentSong.title} · $artist',
      artist: line.isEmpty ? artist : line,
      album: desktopNotificationAlbum(currentSong, i18n),
      artworkPath: currentSong.thumbnailPath,
      playing: isPlaying,
      durationSeconds: durationSeconds,
      progressSeconds: progressSeconds.clamp(0, max(0, durationSeconds)),
      previousLabel: i18n.t('player.previous'),
      playLabel: i18n.t('player.play'),
      pauseLabel: i18n.t('player.pause'),
      nextLabel: i18n.t('player.next'),
    );
  }

  final bool active;
  final String title;
  final String artist;
  final String album;
  final String artworkPath;
  final bool playing;
  final double durationSeconds;
  final double progressSeconds;
  final String previousLabel;
  final String playLabel;
  final String pauseLabel;
  final String nextLabel;

  String get signature {
    return [
      active,
      title,
      artist,
      album,
      artworkPath,
      playing,
      durationSeconds.round(),
      progressSeconds.round(),
      previousLabel,
      playLabel,
      pauseLabel,
      nextLabel,
    ].join('\n');
  }

  Map<String, Object?> toPlatformMap() {
    return {
      'active': active,
      'title': title,
      'artist': artist,
      'album': album,
      'artworkPath': artworkPath,
      'playing': playing,
      'durationSeconds': durationSeconds,
      'progressSeconds': progressSeconds,
      'previousLabel': previousLabel,
      'playLabel': playLabel,
      'pauseLabel': pauseLabel,
      'nextLabel': nextLabel,
    };
  }
}

class DesktopLyricsDisplayState {
  const DesktopLyricsDisplayState({
    required this.visible,
    required this.loading,
    required this.playing,
    required this.locked,
    required this.nightMode,
    required this.opacity,
    required this.fontSize,
    required this.fontFamily,
    required this.textColor,
    required this.strokeColor,
    this.lyricIndex = -1,
    this.songKey = '',
    this.doubleLine = false,
    this.nextLyricText = '',
    required this.lyricText,
    required this.fallbackText,
    required this.songTitle,
    required this.artist,
    required this.progressSeconds,
    required this.offsetMs,
    required this.bounds,
    required this.labels,
  });

  factory DesktopLyricsDisplayState.fromShell({
    required SettingsSnapshot settings,
    required LibrarySong? currentSong,
    LyricsSnapshot? lyrics,
    required bool lyricsLoading,
    required bool isPlaying,
    required double progressSeconds,
    required double durationSeconds,
    required SmPlayerI18n i18n,
  }) {
    final artists =
        currentSong == null
            ? const <String>[]
            : artists_model.getSongArtists(currentSong);
    final artist = artists.join(i18n.t('common.artistSeparator'));
    final fallbackText =
        currentSong == null
            ? ''
            : artist.isEmpty
            ? currentSong.title
            : '${currentSong.title} - $artist';
    final offsetMs = currentSong?.lyricsOffsetMs ?? 0;
    final adjustedProgressSeconds = max(0.0, progressSeconds + offsetMs / 1000);
    final lyricDuration =
        durationSeconds > 0
            ? durationSeconds
            : (currentSong?.duration.toDouble() ?? 0);
    return DesktopLyricsDisplayState(
      visible: settings.desktopLyricsEnabled && currentSong != null,
      loading: lyricsLoading,
      playing: isPlaying,
      locked: settings.desktopLyricsLocked,
      nightMode: isAppNightMode(settings),
      opacity: settings.desktopLyricsOpacity,
      fontSize: settings.desktopLyricsFontSize,
      fontFamily: settings.desktopLyricsFontFamily,
      textColor: settings.desktopLyricsColor,
      strokeColor: settings.desktopLyricsStrokeColor,
      songKey: currentSong?.path ?? '',
      lyricIndex: desktopLyricsLineIndex(
        lyrics: lyrics,
        progressSeconds: adjustedProgressSeconds,
        progressRatio:
            lyricDuration > 0 ? adjustedProgressSeconds / lyricDuration : 0,
      ),
      doubleLine: settings.desktopLyricsDoubleLine,
      nextLyricText:
          settings.desktopLyricsDoubleLine
              ? _playbackLyric(
                lyrics,
                currentSong,
                progressSeconds,
                durationSeconds,
                nextLine: true,
              )
              : '',
      lyricText: _playbackLyric(
        lyrics,
        currentSong,
        progressSeconds,
        durationSeconds,
      ),
      fallbackText: fallbackText,
      songTitle: currentSong?.title ?? '',
      artist: artist,
      progressSeconds: adjustedProgressSeconds,
      offsetMs: offsetMs,
      bounds: settings.desktopLyricsBounds,
      labels: DesktopLyricsLabels.fromI18n(i18n, isPlaying),
    );
  }

  final bool visible;
  final bool loading;
  final bool playing;
  final bool locked;
  final bool nightMode;
  final int opacity;
  final int fontSize;
  final String fontFamily;
  final String textColor;
  final String strokeColor;
  final int lyricIndex;
  final String songKey;
  final bool doubleLine;
  final String nextLyricText;
  final String lyricText;
  final String fallbackText;
  final String songTitle;
  final String artist;
  final double progressSeconds;
  final int offsetMs;
  final String bounds;
  final DesktopLyricsLabels labels;

  String get signature {
    return [
      visible,
      loading,
      playing,
      locked,
      nightMode,
      opacity,
      fontSize,
      fontFamily,
      textColor,
      strokeColor,
      lyricIndex,
      songKey,
      doubleLine,
      nextLyricText,
      lyricText,
      fallbackText,
      songTitle,
      artist,
      offsetMs,
      bounds,
      labels.signature,
    ].join('\n');
  }

  Map<String, Object?> toPlatformMap() {
    return {
      'visible': visible,
      'loading': loading,
      'playing': playing,
      'locked': locked,
      'nightMode': nightMode,
      'opacity': opacity,
      'fontSize': fontSize,
      'fontFamily': fontFamily,
      'textColor': textColor,
      'strokeColor': strokeColor,
      'lyricIndex': lyricIndex,
      'songKey': songKey,
      'doubleLine': doubleLine,
      'nextLyricText': nextLyricText,
      'lyricText': lyricText,
      'fallbackText': fallbackText,
      'songTitle': songTitle,
      'artist': artist,
      'progressSeconds': progressSeconds,
      'offsetMs': offsetMs,
      'bounds': bounds,
      'labelTitle': labels.title,
      'labelPrevious': labels.previous,
      'labelNext': labels.next,
      'labelPlayPause': labels.playPause,
      'labelResetOffset': labels.resetOffset,
      'labelDelay': labels.delay,
      'labelAdvance': labels.advance,
      'labelLock': labels.lock,
      'labelUnlock': labels.unlock,
      'labelSettings': labels.settings,
      'labelClose': labels.close,
    };
  }
}

class DesktopLyricsLabels {
  const DesktopLyricsLabels({
    required this.title,
    required this.previous,
    required this.next,
    required this.playPause,
    required this.resetOffset,
    required this.delay,
    required this.advance,
    required this.lock,
    required this.unlock,
    required this.settings,
    required this.close,
  });

  factory DesktopLyricsLabels.fromI18n(SmPlayerI18n i18n, bool isPlaying) {
    return DesktopLyricsLabels(
      title: i18n.t('settings.desktopLyrics'),
      previous: i18n.t('player.previous'),
      next: i18n.t('player.next'),
      playPause: isPlaying ? i18n.t('player.pause') : i18n.t('player.play'),
      resetOffset: i18n.t('settings.desktopLyricsResetOffset'),
      delay: i18n.t('settings.desktopLyricsDelay'),
      advance: i18n.t('settings.desktopLyricsAdvance'),
      lock: i18n.t('settings.desktopLyricsLockAction'),
      unlock: i18n.t('settings.desktopLyricsUnlockAction'),
      settings: i18n.t('common.settings'),
      close: i18n.t('common.close'),
    );
  }

  final String title;
  final String previous;
  final String next;
  final String playPause;
  final String resetOffset;
  final String delay;
  final String advance;
  final String lock;
  final String unlock;
  final String settings;
  final String close;

  String get signature {
    return [
      title,
      previous,
      next,
      playPause,
      resetOffset,
      delay,
      advance,
      lock,
      unlock,
      settings,
      close,
    ].join('\n');
  }
}

String _playbackLyric(
  LyricsSnapshot? lyrics,
  LibrarySong? song,
  double progressSeconds,
  double durationSeconds, {
  bool nextLine = false,
}) {
  if (lyrics == null || song == null) return '';
  final position = max(0.0, progressSeconds + song.lyricsOffsetMs / 1000);
  final duration =
      durationSeconds > 0 ? durationSeconds : song.duration.toDouble();
  return desktopLyricsText(
    lyrics: lyrics,
    progressSeconds: position,
    nextLine: nextLine,
    progressRatio: duration > 0 ? position / duration : 0,
  );
}

String desktopLyricsText({
  required LyricsSnapshot? lyrics,
  required double progressSeconds,
  required double progressRatio,
  bool nextLine = false,
}) {
  if (lyrics == null || lyrics.lines.isEmpty) return '';
  final timed = lyrics.lines.where((line) => line.timestampMs != null).toList();
  final lines = timed.isEmpty ? lyrics.lines : timed;
  var index = desktopLyricsLineIndex(
    lyrics: lyrics,
    progressSeconds: progressSeconds,
    progressRatio: progressRatio,
  );
  if (nextLine) index++;
  if (index < 0 || index >= lines.length) return '';
  return _singleDisplayLyricLine(lines[index].text);
}

int desktopLyricsLineIndex({
  required LyricsSnapshot? lyrics,
  required double progressSeconds,
  required double progressRatio,
}) {
  if (lyrics == null || lyrics.lines.isEmpty) return -1;
  final timed = lyrics.lines.where((line) => line.timestampMs != null).toList();
  final lines = timed.isEmpty ? lyrics.lines : timed;
  var index =
      timed.isEmpty
          ? min(
            lines.length - 1,
            (lines.length * progressRatio.clamp(0, 1)).floor(),
          )
          : -1;
  if (timed.isNotEmpty) {
    final progressMs = max(0, (progressSeconds * 1000).floor());
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].timestampMs! > progressMs) break;
      index = i;
    }
  }
  return index;
}

String _singleDisplayLyricLine(String text) {
  final normalizedText = text
      .replaceAll(RegExp(r'\\r\\n|\\n|\\r'), '\n')
      .replaceAll(RegExp(r'\r\n|[\n\r\u2028\u2029]'), '\n');
  for (final segment in normalizedText.split('\n')) {
    final candidate = segment.trim();
    if (candidate.isNotEmpty) {
      return candidate;
    }
  }
  return '';
}

int currentDesktopLyricIndex(
  LyricsSnapshot lyrics,
  double progressSeconds,
  int offsetMs,
) {
  final targetMs = (progressSeconds * 1000).round() + offsetMs;
  var currentIndex = 0;
  for (var index = 0; index < lyrics.lines.length; index += 1) {
    final timestamp = lyrics.lines[index].timestampMs;
    if (timestamp == null || timestamp > targetMs) {
      break;
    }
    currentIndex = index;
  }
  return currentIndex;
}
