import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:smplayer_flutter/src/library/data/library_repository.dart';
import 'package:smplayer_flutter/src/settings/settings_model.dart';

SettingsSnapshot _globalSettingsSnapshot = const SettingsSnapshot.defaults();

SettingsSnapshot get smPlayerGlobalSettingsSnapshot => _globalSettingsSnapshot;

void setSmPlayerGlobalSettingsSnapshot(SettingsSnapshot snapshot) {
  _globalSettingsSnapshot = snapshot;
}

void resetSmPlayerGlobalSettingsSnapshot() {
  _globalSettingsSnapshot = const SettingsSnapshot.defaults();
}

enum SettingsDataAction { importData, exportData }

class SettingsController extends ChangeNotifier {
  SettingsController([SettingsSnapshot? initialSnapshot, this.repository])
    : _snapshot = initialSnapshot ?? smPlayerGlobalSettingsSnapshot;

  final LibraryRepository? repository;
  final pendingDataAction = ValueNotifier<SettingsDataAction?>(null);

  @override
  void dispose() {
    pendingDataAction.dispose();
    super.dispose();
  }

  SettingsSnapshot _snapshot;
  Future<void> _playbackSettingsWriteQueue = Future.value();
  Future<void> _viewStateWriteQueue = Future.value();
  Future<void> _displayModeStateWriteQueue = Future.value();

  SettingsSnapshot get snapshot => _snapshot;
  bool suppressAutoPlayOnRestore = false;
  bool _persistenceSuspended = false;

  Future<void> suspendPersistenceForImport() async {
    _persistenceSuspended = true;
    await Future.wait([
      _playbackSettingsWriteQueue,
      _viewStateWriteQueue,
      _displayModeStateWriteQueue,
    ]);
  }

  void resumePersistenceAfterImport() {
    _persistenceSuspended = false;
  }

  void restoreSnapshot(SettingsSnapshot snapshot) {
    _snapshot = snapshot;
    setSmPlayerGlobalSettingsSnapshot(_snapshot);
    notifyListeners();
  }

  Future<void> refresh() async {
    final databaseSnapshot = await repository?.getSettingsSnapshot();
    if (databaseSnapshot != null) {
      _snapshot = databaseSnapshot;
      setSmPlayerGlobalSettingsSnapshot(_snapshot);
      notifyListeners();
      return;
    }

    _snapshot = smPlayerGlobalSettingsSnapshot;
    notifyListeners();
  }

  Future<void> updateSettings(AppSettingsUpdate update) async {
    if (_persistenceSuspended) return;
    if (update.rootPath != null) {
      await repository?.updateSettings(update);
      _snapshot = _snapshot.apply(update);
      setSmPlayerGlobalSettingsSnapshot(_snapshot);
      notifyListeners();
      return;
    }
    _snapshot = _snapshot.apply(update);
    setSmPlayerGlobalSettingsSnapshot(_snapshot);
    notifyListeners();
    await repository?.updateSettings(update);
  }

  Future<void> savePlaybackSettings(PlaybackSettingsUpdate update) async {
    if (_persistenceSuspended) return;
    savePlaybackSettingsImmediate(update);
    await _playbackSettingsWriteQueue;
  }

  PlaybackRuntimeSettings getPlaybackSettingsImmediate() {
    return _snapshot.playbackRuntimeSettings;
  }

  void savePlaybackSettingsImmediate(PlaybackSettingsUpdate update) {
    if (_persistenceSuspended) return;
    _snapshot = _snapshot.applyPlaybackSettings(update);
    setSmPlayerGlobalSettingsSnapshot(_snapshot);
    notifyListeners();
    _playbackSettingsWriteQueue = _playbackSettingsWriteQueue
        .catchError((_) {})
        .then((_) => repository?.savePlaybackSettings(update));
  }

  Future<void> waitForPendingPlaybackSettings() async {
    await _playbackSettingsWriteQueue;
  }

  Future<void> saveViewState({
    String? lastPage,
    int? lastPlaylistId,
    NowPlayingDisplayMode? nowPlayingDisplayMode,
  }) async {
    if (_persistenceSuspended) return;
    _snapshot = _snapshot.copyWith(
      lastPage: lastPage,
      lastPlaylistId: lastPlaylistId,
      nowPlayingDisplayMode: nowPlayingDisplayMode,
    );
    setSmPlayerGlobalSettingsSnapshot(_snapshot);
    final snapshot = _snapshot;
    _viewStateWriteQueue = _viewStateWriteQueue
        .catchError((_) {})
        .then(
          (_) => _persistViewState(
            lastPage: lastPage == null ? null : snapshot.lastPage,
            lastPlaylistId:
                lastPlaylistId == null ? null : snapshot.lastPlaylistId,
            nowPlayingDisplayMode: nowPlayingDisplayMode,
          ),
        );
    await _viewStateWriteQueue;
  }

  Future<void> waitForPendingViewState() async {
    await _viewStateWriteQueue;
  }

  Future<void> saveDisplayModeState({
    required SmPlayerDisplayMode lastDisplayMode,
  }) async {
    if (_persistenceSuspended) return;
    _snapshot = _snapshot.copyWith(lastDisplayMode: lastDisplayMode);
    setSmPlayerGlobalSettingsSnapshot(_snapshot);
    final snapshot = _snapshot;
    notifyListeners();
    _displayModeStateWriteQueue = _displayModeStateWriteQueue
        .catchError((_) {})
        .then((_) => _persistDisplayModeState(snapshot.lastDisplayMode));
    await _displayModeStateWriteQueue;
  }

  Future<void> waitForPendingDisplayModeState() async {
    await _displayModeStateWriteQueue;
  }

  Future<void> _persistViewState({
    required String? lastPage,
    required int? lastPlaylistId,
    required NowPlayingDisplayMode? nowPlayingDisplayMode,
  }) async {
    await repository?.saveViewState(
      lastPage: lastPage,
      lastPlaylistId: lastPlaylistId,
      nowPlayingDisplayMode: nowPlayingDisplayMode,
    );
  }

  Future<void> _persistDisplayModeState(
    SmPlayerDisplayMode lastDisplayMode,
  ) async {
    await repository?.saveDisplayModeState(lastDisplayMode: lastDisplayMode);
  }
}
