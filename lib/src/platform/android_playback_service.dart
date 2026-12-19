import 'dart:async';
import 'package:flutter/services.dart';
import '../remote/music_share_models.dart';
import 'package:audio_service/audio_service.dart';
import '../playback/media_control_model.dart';

final androidPlayback = AndroidPlaybackService();

class AndroidPlaybackService extends BaseAudioHandler {
  static const _wifi = MethodChannel('smplayer_flutter/playback_wifi');
  bool _remotePlaying = false;

  void _setRemotePlaying(bool value) {
    if (_remotePlaying == value) return;
    _remotePlaying = value;
    unawaited(_wifi.invokeMethod<void>('setActive', value));
  }

  MediaControlController? _controller;
  late Future<void> Function(bool) _skip;

  Future<void> initialize() async {
    await AudioService.init(
      builder: () => this,
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.seaky.smplayer_flutter.playback',
        androidNotificationChannelName: 'Simple Melody Player',
        androidNotificationIcon: 'drawable/ic_playback',
      ),
    );
  }

  void attach(
    MediaControlController controller,
    Future<void> Function(bool) skip,
  ) {
    _controller = controller;
    _skip = skip;
    controller.addListener(_sync);
    _sync();
  }

  void detach() {
    _controller!.removeListener(_sync);
    _setRemotePlaying(false);
    _controller = null;
    playbackState.add(PlaybackState());
  }

  void _sync() {
    final state = _controller!.state;
    final path = state.track.song?.path;
    _setRemotePlaying(
      state.isPlaying && path != null && isRemoteMusicPath(path),
    );
    final id = state.track.id;
    if (id == null) {
      if (mediaItem.value != null) {
        mediaItem.add(null);
        playbackState.add(PlaybackState());
      }
      return;
    }
    final duration = Duration(
      milliseconds: (state.durationSeconds * 1000).round(),
    );
    final current = mediaItem.value;
    final changed = current?.id != '$id';
    if (changed ||
        current?.title != state.track.title ||
        current?.artist != state.track.artist ||
        current?.duration != duration) {
      mediaItem.add(
        MediaItem(
          id: '$id',
          title: state.track.title,
          artist: state.track.artist,
          duration: duration,
        ),
      );
    }
    final phase = switch (state.playbackStatus) {
      PlaybackStatus.loading => AudioProcessingState.loading,
      PlaybackStatus.buffering => AudioProcessingState.buffering,
      _ => AudioProcessingState.ready,
    };
    final position = Duration(
      milliseconds: (state.progressSeconds * 1000).round(),
    );
    final previous = playbackState.value;
    if (!changed &&
        previous.playing == state.isPlaying &&
        previous.processingState == phase &&
        (previous.position - position).abs() <
            const Duration(milliseconds: 500)) {
      return;
    }
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          state.isPlaying ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {MediaAction.seek},
        playing: state.isPlaying,
        processingState: phase,
        updatePosition: position,
      ),
    );
  }

  @override
  Future<void> play() async {
    if (_controller?.state.isPlaying == false) _controller!.onTogglePlayPause();
  }

  @override
  Future<void> pause() async {
    if (_controller?.state.isPlaying == true) _controller!.onTogglePlayPause();
  }

  @override
  Future<void> seek(Duration position) async {
    _controller?.onSeek(position.inMilliseconds / 1000);
  }

  @override
  Future<void> skipToNext() async {
    if (_controller != null) await _skip(true);
  }

  @override
  Future<void> skipToPrevious() async {
    if (_controller != null) await _skip(false);
  }

  @override
  Future<void> stop() async {
    await pause();
    await super.stop();
  }
}
