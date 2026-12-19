part of 'shell_page.dart';

extension _SmPlayerShellAudioSource on _SmPlayerShellPageState {
  AudioPlayer _createAudioPlayer() => AudioPlayer(
    audioLoadConfiguration: const AudioLoadConfiguration(
      androidLoadControl: AndroidLoadControl(
        minBufferDuration: Duration(seconds: 65),
        maxBufferDuration: Duration(minutes: 5),
      ),
      darwinLoadControl: DarwinLoadControl(
        preferredForwardBufferDuration: Duration(seconds: 90),
      ),
    ),
  );

  void _updateAudioPrefetch(Duration buffered) {
    if (_loadingAudioTrackId != null ||
        !_audioPlayer.playing ||
        _audioPlayer.processingState != ProcessingState.ready)
      return;
    final duration = _audioPlayer.duration;
    ref
        .read(musicShareProvider)
        .updateAudioPrefetch(
          _loadedAudioPath,
          buffered - _audioPlayer.position,
          duration != null &&
              duration > Duration.zero &&
              buffered >= duration - const Duration(milliseconds: 250),
        );
  }

  void _watchPlaybackNetwork() {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    final connectivity = Connectivity();
    _playbackNetworkSubscription = connectivity.onConnectivityChanged
        .map(
          (networks) =>
              networks.contains(ConnectivityResult.wifi)
                  ? ConnectivityResult.wifi
                  : networks.contains(ConnectivityResult.mobile)
                  ? ConnectivityResult.mobile
                  : ConnectivityResult.none,
        )
        .distinct()
        .map((network) {
          ref
              .read(musicShareProvider)
              .setPrefetchNetwork(
                wifi: network == ConnectivityResult.wifi,
                connected: network != ConnectivityResult.none,
              );
          return network;
        })
        .skip(1)
        .listen((network) {
          SystemLog.playback('network=${network.name}');
          if (network == ConnectivityResult.none) return;
          ref.read(musicShareRelayClientsProvider).resetConnections();
          final recovery = ref
              .read(musicShareProvider)
              .reconnectAfterNetworkChange()
              .catchError((Object error, StackTrace stack) {
                SystemLog.error('Remote network recovery failed', error, stack);
              });
          _playbackNetworkRecovery = recovery;
          unawaited(
            recovery.whenComplete(() {
              if (identical(_playbackNetworkRecovery, recovery)) {
                _playbackNetworkRecovery = null;
              }
            }),
          );
          // Let buffered playback continue while the connection recovers.
          // A stream error or stall will reload only if playback needs it.
        });
  }

  void _listenToAudioPlayer() {
    final equalizer = ref.read(equalizerProvider);
    equalizer.onFailure = (message) {
      if (mounted) {
        showAppNotification(
          context: context,
          message: context.smPlayerI18n.t(message),
        );
      }
    };
    _audioSubscriptions = [
      if (Platform.isAndroid)
        _audioPlayer.androidAudioSessionIdStream.listen(
          equalizer.sessionChanged,
        ),
      _audioPlayer.bufferedPositionStream.listen(_updateAudioPrefetch),
      _audioPlayer.positionStream.listen(_handleAudioPositionChanged),
      _audioPlayer.durationStream.listen(_handleAudioDurationChanged),
      _audioPlayer.playerStateStream.listen(_handleAudioPlayerStateChanged),
      _audioPlayer.errorStream.listen(_handleAudioPlaybackError),
    ];
  }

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

  bool _retryRemoteAudio(LibrarySong song, String reason) {
    final state = _mediaControlController.state;
    if (!state.isPlaying ||
        state.track.id != song.id ||
        !isRemoteMusicPath(song.path) ||
        _remoteRetryCount >= 3) {
      return false;
    }
    _stopPlaybackStallTimer();
    _loadedAudioPath = null;
    _loadedAudioTrackId = null;
    _pendingAudioSeekSeconds = null;
    final delay = Duration(seconds: 1 << _remoteRetryCount);
    _remoteRetryCount++;
    _remoteRetryPosition = state.progressSeconds;
    SystemLog.playback(
      'remote retry attempt=$_remoteRetryCount reason=$reason position=$_remoteRetryPosition',
    );
    unawaited(_loadAudioSong(song, state, retryDelay: delay));
    return true;
  }

  bool _retryPlayingRemote(String reason) {
    final path = _loadedAudioPath;
    if (path == null ||
        !isRemoteMusicPath(path) ||
        _loadingAudioTrackId != null) {
      return false;
    }
    final song = _resolvePlayerSong(
      _mediaControlController.state,
      ref.read(libraryContentDataProvider).valueOrNull,
    );
    return song != null && song.path == path && _retryRemoteAudio(song, reason);
  }

  Future<void> _loadAudioSong(
    LibrarySong song,
    MediaControlState state, {
    Duration? retryDelay,
  }) async {
    if (retryDelay == null) _remoteRetryCount = 0;
    ref.read(musicShareProvider).pauseAudioPrefetch();
    final notifyOnFailure = !_restoringPlaybackTrack && state.isPlaying;
    final reloadingMovedFile = _hasRelocatedLocalAudio(song);
    final loadTimer = Stopwatch()..start();
    final loadSerial = ++_audioLoadSerial;
    SystemLog.playback(
      'load request=$loadSerial remote=${isRemoteMusicPath(song.path)} autoplay=${state.isPlaying}',
    );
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
      if (retryDelay != null) {
        stage = 'retry';
        await _runAudioSourceOperation('stop failed stream', _audioPlayer.stop);
        if (!_isCurrentAudioLoad(loadSerial)) return;
        await Future<void>.delayed(retryDelay);
        if (!_isCurrentAudioLoad(loadSerial)) return;
        state = _mediaControlController.state;
        if (!state.isPlaying || state.track.id != song.id) {
          _setAudioTrackLoadFailed();
          return;
        }
        stage = 'resolveSource';
      }
      final Uri uri;
      if (isRemoteMusicPath(song.path)) {
        if (_playbackNetworkRecovery case final recovery?
            when !ref.read(musicShareProvider).hasCachedAudio(song.path)) {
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
              reloadingMovedFile || retryDelay != null
                  ? Duration(
                    milliseconds: (state.progressSeconds * 1000).round(),
                  )
                  : null,
        );
      });
      if (_skipStaleAudioLoad(loadSerial, 'beforeApplyingLoadedSource')) return;
      await ref.read(equalizerProvider).sourceLoaded();
      if (_skipStaleAudioLoad(loadSerial, 'equalizer')) return;
      SystemLog.playback(
        'loaded request=$loadSerial ms=${loadTimer.elapsedMilliseconds}',
      );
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
        retryDelay == null
            ? state.progressSeconds
            : _mediaControlController.state.progressSeconds,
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
      SystemLog.playback(
        'load failed request=$loadSerial stage=$stage ms=${loadTimer.elapsedMilliseconds}',
        error: error,
      );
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
      final permanent =
          error is MusicShareException &&
          (error.messageKey == 'share.authorizationRequired' ||
              error.messageKey == 'share.songRemoved' ||
              const {401, 403, 404}.contains(error.httpStatusCode));
      if (notifyOnFailure &&
          mounted &&
          _mediaControlController.state.isPlaying &&
          isRemoteMusicPath(song.path)) {
        if (!permanent &&
            (stage == 'resolveSource' ||
                stage == 'setAudioSource' ||
                stage == 'retry') &&
            _retryRemoteAudio(song, stage)) {
          return;
        }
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
      SystemLog.playback('play request=$loadSerial');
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
