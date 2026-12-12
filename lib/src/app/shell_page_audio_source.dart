part of 'shell_page.dart';

extension _SmPlayerShellAudioSource on _SmPlayerShellPageState {
  Future<T> _runAudioSourceOperation<T>(
    String operation,
    Future<T> Function() run,
  ) {
    final request = _audioLoadSerial;
    final queued = Stopwatch()..start();
    SystemLog.info(
      'Audio source queued: operation=$operation; request=$request',
    );
    final result = _pendingAudioSourceOperation.then((_) async {
      final waitMs = queued.elapsedMilliseconds;
      SystemLog.info(
        'Audio source started: operation=$operation; request=$request; waitMs=$waitMs',
      );
      try {
        final result = await run();
        SystemLog.info(
          'Audio source settled: operation=$operation; request=$request; '
          'currentRequest=$_audioLoadSerial; waitMs=$waitMs; '
          'runMs=${queued.elapsedMilliseconds - waitMs}',
        );
        return result;
      } on Object catch (error, stackTrace) {
        SystemLog.error(
          'Audio source operation failed: operation=$operation; request=$request; '
          'currentRequest=$_audioLoadSerial; waitMs=$waitMs; '
          'runMs=${queued.elapsedMilliseconds - waitMs}',
          error,
          stackTrace,
        );
        rethrow;
      }
    });
    _pendingAudioSourceOperation = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return result;
  }

  bool _isCurrentAudioLoad(int serial) => mounted && serial == _audioLoadSerial;

  bool _hasRelocatedLocalAudio(LibrarySong song) =>
      _loadedAudioTrackId == song.id &&
      _loadedAudioPath != song.path &&
      !isRemoteMusicPath(song.path);

  bool _reloadRelocatedMacTrack(MediaControlState state) {
    if (!Platform.isMacOS || state.track.id != _loadedAudioTrackId) {
      return false;
    }
    final song = _resolvePlayerSong(
      state,
      ref.read(libraryContentDataProvider).valueOrNull,
    );
    if (song == null || !_hasRelocatedLocalAudio(song)) return false;
    _stopPlaybackStallTimer();
    unawaited(_loadAudioSong(song, state));
    return true;
  }

  bool _skipStaleAudioLoad(int serial, String stage) {
    if (_isCurrentAudioLoad(serial)) return false;
    SystemLog.info(
      'Discarded audio load: request=$serial; currentRequest=$_audioLoadSerial; '
      'stage=$stage; mounted=$mounted',
    );
    return true;
  }

  Future<void> _loadAudioSong(LibrarySong song, MediaControlState state) async {
    final notifyOnFailure = !_restoringPlaybackTrack && state.isPlaying;
    final reloadingMovedFile = _hasRelocatedLocalAudio(song);
    final loadTimer = Stopwatch()..start();
    final loadSerial = ++_audioLoadSerial;
    SystemLog.info(
      'Loading audio: path=${song.path}; '
      'request=$loadSerial; autoplay=${state.isPlaying}; '
      'progress=${state.progressSeconds}',
    );
    _loadingAudioTrackId = song.id;
    _loadingAudioPath = song.path;
    _pendingAudioAutoplay = state.isPlaying;
    _syncingAudioPlayer = true;
    _mediaControlController.setTrackLoading(true);
    _syncingAudioPlayer = false;
    var stage = 'resolveSource';
    try {
      final Uri uri;
      if (isRemoteMusicPath(song.path)) {
        if (_playbackNetworkRecovery case final recovery?) {
          await recovery;
          if (_skipStaleAudioLoad(loadSerial, stage)) return;
        }
        uri = await activeMusicShareAccess!.audioUri(song.path);
      } else {
        await verifyAudioFileReadable(song.path);
        uri = Uri.file(song.path);
      }
      if (_skipStaleAudioLoad(loadSerial, stage)) return;
      stage = 'waitingForSourceQueue';
      final duration = await _runAudioSourceOperation('load', () async {
        if (_skipStaleAudioLoad(loadSerial, stage)) return null;
        // Pause the outgoing source so a superseded load cannot autoplay.
        if (!reloadingMovedFile || !state.isPlaying) {
          stage = 'pauseOutgoingSource';
          await _audioPlayer.pause();
          if (_skipStaleAudioLoad(loadSerial, stage)) return null;
        }
        stage = 'setAudioSource';
        return _audioPlayer.setAudioSource(
          AudioSource.uri(uri),
          initialPosition:
              reloadingMovedFile
                  ? Duration(
                    milliseconds: (state.progressSeconds * 1000).round(),
                  )
                  : null,
        );
      });
      if (_skipStaleAudioLoad(loadSerial, 'beforeApplyingLoadedSource')) return;
      _loadedAudioTrackId = song.id;
      _loadedAudioPath = song.path;
      SystemLog.info(
        'Audio loaded: path=${song.path}; request=$loadSerial; duration=$duration; '
        'elapsedMs=${loadTimer.elapsedMilliseconds}; '
        'autoplay=${_mediaControlController.state.isPlaying}',
      );
      if (duration != null) {
        _persistResolvedAudioDuration(song.id, duration);
      }
      _syncingAudioPlayer = true;
      _mediaControlController.syncPlaybackProgress(
        state.progressSeconds,
        durationSeconds:
            duration?.inMilliseconds == null
                ? state.durationSeconds
                : duration!.inMilliseconds / 1000,
      );
      _mediaControlController.setTrackLoading(false);
      final playbackState = _mediaControlController.state;
      _loadingAudioTrackId = null;
      _loadingAudioPath = null;
      _pendingAudioAutoplay = false;
      _syncingAudioPlayer = false;
      stage = 'applyPlaybackState';
      await _applyAudioPlaybackState(playbackState);
    } on PlayerInterruptedException catch (error, stackTrace) {
      _logAudioInterruption(stage, loadSerial, error, stackTrace);
      if (_isCurrentAudioLoad(loadSerial)) {
        _setAudioTrackLoadFailed();
      }
    } on Object catch (error, stackTrace) {
      if (!_isCurrentAudioLoad(loadSerial)) return;
      SystemLog.error(
        'Audio load failed: path=${song.path}; request=$loadSerial; stage=$stage; '
        'elapsedMs=${loadTimer.elapsedMilliseconds}',
        error,
        stackTrace,
      );
      debugPrint(
        'Simple Melody Player failed to load audio file: ${song.path}\n'
        '$error\n'
        '$stackTrace',
      );
      if (notifyOnFailure && isRemoteMusicPath(song.path) && mounted) {
        showAppNotification(
          context: context,
          message: context.smPlayerI18n.t(
            error is MusicShareException
                ? error.messageKey
                : 'share.playbackFailed',
          ),
        );
      }
      if (notifyOnFailure && isAudioFilePermissionDenied(error) && mounted) {
        _showAudioFileAccessNotification();
      }
      _setAudioTrackLoadFailed();
    }
  }

  void _logAudioInterruption(
    String stage,
    int request,
    PlayerInterruptedException error,
    StackTrace stackTrace,
  ) {
    SystemLog.error(
      'Audio interrupted: stage=$stage; request=$request; '
      'currentRequest=$_audioLoadSerial; mounted=$mounted',
      error,
      stackTrace,
    );
  }

  void _setAudioTrackLoadFailed() {
    _stopPlaybackStallTimer();
    _loadedAudioTrackId = null;
    _loadedAudioPath = null;
    _loadingAudioTrackId = null;
    _loadingAudioPath = null;
    _pendingAudioAutoplay = false;
    _pendingAudioSeekSeconds = null;
    _syncingAudioPlayer = true;
    _mediaControlController.setPlaybackLoadFailed();
    _syncingAudioPlayer = false;
  }

  Future<void> _resumeAudioPlayer(int loadSerial) async {
    if (!_isCurrentAudioLoad(loadSerial)) return;
    try {
      await _audioPlayer.play();
    } on PlayerInterruptedException catch (error, stackTrace) {
      _logAudioInterruption('play', loadSerial, error, stackTrace);
      if (_isCurrentAudioLoad(loadSerial)) _setAudioTrackLoadFailed();
    }
  }

  Future<void> _applyAudioPlaybackState(MediaControlState state) async {
    final loadSerial = _audioLoadSerial;
    var stage = 'seek';
    try {
      final targetPosition = Duration(
        milliseconds: (state.progressSeconds * 1000).round(),
      );
      if (!state.isProgressSeeking &&
          (_audioPlayer.position - targetPosition).abs() >
              const Duration(milliseconds: 850)) {
        _pendingAudioSeekSeconds = state.progressSeconds;
        await _audioPlayer.seek(targetPosition);
      }
      if (!_isCurrentAudioLoad(loadSerial)) return;
      stage = 'setVolume';
      await _audioPlayer.setVolume(state.isMuted ? 0 : state.volume / 100);
      final current = _mediaControlController.state;
      if (!_isCurrentAudioLoad(loadSerial) ||
          current.track.id != state.track.id) {
        return;
      }
      if (current.isPlaying) {
        _startPlaybackStallTimer();
        await _resumeAudioPlayer(loadSerial);
      } else {
        stage = 'pause';
        await _audioPlayer.pause();
        _stopPlaybackStallTimer();
      }
    } on PlayerInterruptedException catch (error, stackTrace) {
      _logAudioInterruption(stage, loadSerial, error, stackTrace);
      if (_isCurrentAudioLoad(loadSerial)) _setAudioTrackLoadFailed();
    }
  }
}
