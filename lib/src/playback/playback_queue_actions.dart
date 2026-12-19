import '../remote/music_share_controller.dart';
import 'dart:async';
import 'dart:io';

import '../platform/system_log.dart';
import '../library/data/library_repository.dart';
import '../remote/music_source_providers.dart';
import '../remote/music_share_models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show BuildContext;
import '../remote/music_share_access.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart' show SqlError, SqliteException;
import 'package:smplayer_flutter/src/app/undoable_notification.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/data/library_models.dart';
import 'package:smplayer_flutter/src/library/data/library_providers.dart';
import 'package:smplayer_flutter/src/playback/media_control_model.dart';
import 'package:smplayer_flutter/src/playback/media_control_provider.dart';
import 'package:smplayer_flutter/src/playback/media_control_track_factory.dart';

Future<AppNotificationClosedReason>? _queueNotification;
var _playMetadataRevision = 0;

enum QueuePlayResult { played, unavailable, superseded, failed }

List<int> currentNowPlayingSongIds(WidgetRef ref, LibraryContentData snapshot) {
  return effectiveNowPlayingSongIds(ref, snapshot.nowPlaying.songIds);
}

List<int> effectiveNowPlayingSongIds(
  WidgetRef ref,
  List<int> persistedSongIds,
) {
  return (ref.read(nowPlayingQueueOverrideProvider) ?? persistedSongIds)
      .toList();
}

Future<void> setNowPlayingQueue(WidgetRef ref, List<int> songIds) {
  final nextSongIds = songIds.toList();
  ref.read(nowPlayingQueueOverrideProvider.notifier).state = nextSongIds;
  return ref.read(libraryRepositoryProvider).replaceNowPlaying(nextSongIds);
}

void syncMediaControlForQueueChange({
  required MediaControlController mediaController,
  required List<int> currentSongIds,
  required List<int> nextSongIds,
}) {
  final mediaState = mediaController.state;
  final trackId = mediaState.track.id;
  if (trackId == null) {
    return;
  }

  final currentIndex =
      mediaState.selectedQueueIndex ??
      currentSongIds.indexWhere((songId) => songId == trackId);
  if (currentIndex < 0 || currentIndex >= currentSongIds.length) {
    final nextIndex = nextSongIds.indexWhere((songId) => songId == trackId);
    if (nextIndex > -1) {
      mediaController.setSelectedQueueIndex(nextIndex);
    } else {
      mediaController.clearTrack();
    }
    return;
  }

  final nextIndex = matchingQueueIndexByOccurrence(
    trackId,
    currentSongIds,
    currentIndex,
    nextSongIds,
  );
  if (nextIndex == null) {
    mediaController.clearTrack();
    return;
  }
  if (mediaState.selectedQueueIndex != nextIndex) {
    mediaController.setSelectedQueueIndex(nextIndex);
  }
}

Future<void> replaceNowPlayingQueueAndPlayIndex({
  required WidgetRef ref,
  required LibraryContentData snapshot,
  required SmPlayerI18n i18n,
  required List<int> songIds,
  bool forward = true,
  required int queueIndex,
  MediaControlController? mediaController,
  double progressSeconds = 0,
  bool autoplay = true,
  bool showQueueUpdatedNotification = true,
}) async {
  await replaceNowPlayingQueueAndPlayIndexFromSongs(
    ref: ref,
    songs: snapshot.songs,
    persistedSongIds: snapshot.nowPlaying.songIds,
    i18n: i18n,
    songIds: songIds,
    forward: forward,
    queueIndex: queueIndex,
    mediaController: mediaController,
    progressSeconds: progressSeconds,
    autoplay: autoplay,
    showQueueUpdatedNotification: showQueueUpdatedNotification,
  );
}

Future<void> replaceNowPlayingQueueAndPlayIndexFromSongs({
  required WidgetRef ref,
  required List<LibrarySong> songs,
  required List<int> persistedSongIds,
  required SmPlayerI18n i18n,
  required List<int> songIds,
  bool forward = true,
  required int queueIndex,
  MediaControlController? mediaController,
  double progressSeconds = 0,
  bool autoplay = true,
  bool showQueueUpdatedNotification = true,
}) async {
  if (queueIndex < 0 || queueIndex >= songIds.length) {
    showAppNotification(
      context: ref.context,
      message: i18n.t('random.noPlayableSongs'),
    );
    return;
  }
  final previousSongIds = effectiveNowPlayingSongIds(ref, persistedSongIds);
  final context = ref.context;
  final container = ProviderScope.containerOf(context, listen: false);
  final MediaControlController controller =
      mediaController ?? ref.read(mediaControlControllerProvider);
  final previousMediaState = controller.state;
  final queueOverrideController = ref.read(
    nowPlayingQueueOverrideProvider.notifier,
  );
  final repository = ref.read(libraryRepositoryProvider);
  final nextSongIds = songIds.toList();
  final queueChanged = !listEquals(previousSongIds, nextSongIds);
  Future<RecentNowPlayingSnapshot?>? persistQueue;
  if (queueChanged) {
    queueOverrideController.state = nextSongIds;
    persistQueue = repository.replaceNowPlaying(
      nextSongIds,
      recordHistory: true,
    );
  }
  final playback = playQueueIndexFromSongs(
    ref: ref,
    songs: songs,
    i18n: i18n,
    songIds: nextSongIds,
    forward: forward,
    queueIndex: queueIndex,
    mediaController: controller,
    progressSeconds: progressSeconds,
    autoplay: autoplay,
  );
  if (persistQueue == null) {
    await playback;
    return;
  }
  final revision = _playMetadataRevision;
  final history = await _updateRecentQueueHistory(
    container,
    context,
    i18n,
    persistQueue,
  );
  final result = await playback;
  if (history == null ||
      !context.mounted ||
      result != QueuePlayResult.played ||
      !showQueueUpdatedNotification ||
      previousSongIds.isEmpty ||
      previousMediaState.track.id == null ||
      revision != _playMetadataRevision ||
      !listEquals(queueOverrideController.state, nextSongIds)) {
    return;
  }

  _queueNotification = showUndoableAppNotification(
    i18n: i18n,
    message: i18n.t('notification.nowPlayingUpdated'),
    onUndo: () async {
      queueOverrideController.state = previousSongIds;
      final restoreQueue = repository.replaceNowPlaying(
        previousSongIds,
        recordHistory: true,
      );
      controller.playTrack(
        previousMediaState.track,
        durationSeconds: previousMediaState.durationSeconds,
        queueIndex: previousMediaState.selectedQueueIndex,
        progressSeconds: previousMediaState.progressSeconds,
        autoplay: previousMediaState.isPlaying,
      );
      await _updateRecentQueueHistory(container, context, i18n, restoreQueue);
    },
  );
}

Future<RecentNowPlayingSnapshot?> _updateRecentQueueHistory(
  ProviderContainer container,
  BuildContext context,
  SmPlayerI18n i18n,
  Future<RecentNowPlayingSnapshot?> pendingHistory,
) async {
  final RecentNowPlayingSnapshot? history;
  try {
    history = await pendingHistory;
  } on SqliteException catch (error, stack) {
    if (error.resultCode != SqlError.SQLITE_BUSY &&
        error.resultCode != SqlError.SQLITE_LOCKED) {
      rethrow;
    }
    SystemLog.error('Could not persist the playback queue', error, stack);
    if (context.mounted) {
      unawaited(
        showAppNotification(
          context: context,
          message: i18n.t('song.updateFailed'),
        ),
      );
    }
    return null;
  }
  if (history != null &&
      container.exists(recentPageDataProvider) &&
      container.read(selectedLibraryDataSourceProvider).source.deviceId ==
          'local') {
    await container
        .read(recentPageDataProvider.notifier)
        .updateQueueHistory(history);
  }
  return history;
}

Future<QueuePlayResult> playQueueIndex({
  required WidgetRef ref,
  required LibraryContentData snapshot,
  required SmPlayerI18n i18n,
  required List<int> songIds,
  bool forward = true,
  required int queueIndex,
  MediaControlController? mediaController,
  double progressSeconds = 0,
  bool autoplay = true,
  bool restoringSession = false,
}) {
  return playQueueIndexFromSongs(
    ref: ref,
    songs: snapshot.songs,
    i18n: i18n,
    songIds: songIds,
    forward: forward,
    queueIndex: queueIndex,
    mediaController: mediaController,
    progressSeconds: progressSeconds,
    autoplay: autoplay,
    restoringSession: restoringSession,
  );
}

Future<void> playNowPlayingOccurrence({
  required WidgetRef ref,
  required LibraryContentData snapshot,
  required SmPlayerI18n i18n,
  required int songId,
  required List<int> displayedSongIds,
  required int displayedIndex,
}) async {
  final songIds = currentNowPlayingSongIds(ref, snapshot);
  final queueIndex = matchingQueueIndexByOccurrence(
    songId,
    displayedSongIds,
    displayedIndex,
    songIds,
  );
  if (queueIndex == null) return;
  await playQueueIndex(
    ref: ref,
    snapshot: snapshot,
    i18n: i18n,
    songIds: songIds,
    queueIndex: queueIndex,
  );
}

Future<QueuePlayResult> playQueueIndexFromSongs({
  required WidgetRef ref,
  required List<LibrarySong> songs,
  required SmPlayerI18n i18n,
  required List<int> songIds,
  bool forward = true,
  required int queueIndex,
  MediaControlController? mediaController,
  double progressSeconds = 0,
  bool autoplay = true,
  bool restoringSession = false,
}) async {
  final revision = ++_playMetadataRevision;
  final notification = _queueNotification;
  if (notification != null) {
    hideAppNotification(notification);
    _queueNotification = null;
  }
  final context = ref.context;
  final container = ProviderScope.containerOf(context, listen: false);
  final MediaControlController controller =
      mediaController ?? container.read(mediaControlControllerProvider);
  try {
    final ids = [songIds[queueIndex]];
    var cursor = queueIndex;
    for (var count = 0; count < 5; count++) {
      final next = nextQueueIndexForPlayback(
        queueLength: songIds.length,
        currentIndex: cursor,
        mode: controller.state.mode,
        forward: true,
        automatic: true,
      );
      if (next == null || next == queueIndex || next == cursor) break;
      cursor = next;
      if (!ids.contains(songIds[next])) ids.add(songIds[next]);
    }
    final repository = container.read(libraryRepositoryProvider);
    final references = await repository.songReferences(
      ids,
      includeInactive: true,
    );
    if (revision != _playMetadataRevision || !context.mounted) {
      return QueuePlayResult.superseded;
    }
    final currentId = songIds[queueIndex];
    final currentPath = references[currentId];
    final remote = currentPath != null && isRemoteMusicPath(currentPath);
    final original = controller.state;
    var retries = 0;
    bool superseded() {
      if (revision != _playMetadataRevision || !context.mounted) return true;
      if (retries == 0) return false;
      final now = controller.state;
      return now.track.id != original.track.id ||
          now.isPlaying != original.isPlaying ||
          now.isProgressSeeking ||
          now.progressSeconds < original.progressSeconds;
    }

    late final List<LibrarySong> loaded;
    while (true) {
      try {
        final cached =
            remote &&
            container.read(musicShareProvider).hasCachedAudio(currentPath);
        if (remote && !cached) {
          final share = container.read(musicShareProvider);
          await share.initialConnection;
          if (superseded()) return QueuePlayResult.superseded;
          if (!restoringSession) {
            final peer = share.peerFor(currentPath);
            if (peer.status == MusicPeerStatus.offline) {
              await share.syncPeer(peer);
            }
          }
        }
        if (superseded()) return QueuePlayResult.superseded;
        loaded = await repository.resolveSongDetails(
          [currentId],
          references: {
            if (!cached && currentPath != null) currentId: currentPath,
          },
          refresh: false,
        );
        break;
      } catch (error) {
        final transient = switch (error) {
          SocketException() || HttpException() || TimeoutException() => true,
          MusicShareException(httpStatusCode: final code?) =>
            code >= 500 || code == 408,
          _ => false,
        };
        if (superseded()) return QueuePlayResult.superseded;
        if (!remote ||
            !transient ||
            !autoplay ||
            restoringSession ||
            retries == 3) {
          rethrow;
        }
        final delay = Duration(seconds: 1 << retries);
        retries++;
        SystemLog.playback(
          'metadata retry index=$queueIndex attempt=$retries',
          error: error,
        );
        await Future<void>.delayed(delay);
        if (superseded()) return QueuePlayResult.superseded;
      }
    }
    if (superseded()) return QueuePlayResult.superseded;
    await container.read(libraryLoadedDataProvider.notifier).addSongs(loaded);
    if (!context.mounted || superseded()) {
      return QueuePlayResult.superseded;
    }
    final song =
        loaded.where((song) => song.id == songIds[queueIndex]).firstOrNull;
    if (song == null || !song.isActive) {
      SystemLog.warning('Playback unavailable: song missing or removed');
      showAppNotification(
        context: context,
        message: i18n.t('share.songRemoved'),
      );
      return QueuePlayResult.unavailable;
    }
    if (isRemoteMusicPath(song.path) && !canPlayLibrarySong(song)) {
      final peer = container.read(musicShareProvider).peerFor(song.path);
      SystemLog.warning(
        'Playback unavailable: device=${peer.name}; address=${peer.address}; '
        'status=${peer.status.name}',
      );
      if (!restoringSession) {
        showAppNotification(
          context: context,
          message: i18n.t('share.playbackDeviceOffline', {'name': peer.name}),
        );
      }
      return QueuePlayResult.unavailable;
    }
    container.read(previousQueueTargetProvider.notifier).state =
        forward ? null : song.id;
    final following = <int, String>{
      for (final id in ids.skip(1))
        if (references[id] case final path? when isRemoteMusicPath(path))
          id: path,
    };
    container
        .read(musicShareProvider)
        .planAudioPrefetch(song.path, following.values);
    controller.playTrack(
      mediaControlTrackForSong(song, i18n),
      durationSeconds: song.duration.toDouble(),
      queueIndex: queueIndex,
      progressSeconds: progressSeconds,
      autoplay: autoplay,
    );
    if (autoplay && following.isNotEmpty) {
      unawaited(_prepareFollowingSongs(repository, following));
    }
    return QueuePlayResult.played;
  } catch (error, stack) {
    SystemLog.playback(
      'metadata failed index=$queueIndex http=${error is MusicShareException ? error.httpStatusCode : null}',
      error: error,
    );
    SystemLog.error('Playback metadata request failed', error, stack);
    if (revision == _playMetadataRevision && context.mounted) {
      final messageKey = switch (error) {
        MusicShareException(httpStatusCode: final status?) when status >= 500 =>
          'share.playbackMetadataFailed',
        MusicShareException(:final messageKey) => messageKey,
        TimeoutException() => 'share.requestTimedOut',
        HandshakeException() => 'share.playbackSecureConnectionFailed',
        SocketException() ||
        HttpException() => 'share.playbackConnectionFailed',
        _ => 'share.playbackMetadataFailed',
      };
      showAppNotification(context: context, message: i18n.t(messageKey));
    }
    return QueuePlayResult.failed;
  }
}

int currentQueueIndexForPlaybackOccurrence(
  MediaControlState mediaState,
  List<int> songIds,
) {
  return currentPlaybackQueueIndex(
    songIds,
    mediaState.track.id,
    mediaState.selectedQueueIndex ?? -1,
  );
}

int? matchingQueueIndexByOccurrence(
  int trackId,
  List<int> currentSongIds,
  int currentIndex,
  List<int> nextSongIds,
) {
  var occurrence = 0;
  for (var index = 0; index <= currentIndex; index += 1) {
    if (currentSongIds[index] == trackId) {
      occurrence += 1;
    }
  }
  if (occurrence == 0) {
    return null;
  }
  var nextOccurrence = 0;
  for (var index = 0; index < nextSongIds.length; index += 1) {
    if (nextSongIds[index] != trackId) {
      continue;
    }
    nextOccurrence += 1;
    if (nextOccurrence == occurrence) {
      return index;
    }
  }
  return null;
}

int insertIndexAfterCurrentOccurrence(
  MediaControlState mediaState,
  List<int> songIds,
) {
  final currentIndex = currentQueueIndexForPlaybackOccurrence(
    mediaState,
    songIds,
  );
  return currentIndex == -1 ? songIds.length : currentIndex + 1;
}

void insertOrPlayNowPlayingSong({
  required WidgetRef ref,
  required LibraryContentData snapshot,
  required SmPlayerI18n i18n,
  required int songId,
}) {
  final mediaState = ref.read(mediaControlControllerProvider).state;
  final queueSongIds = currentNowPlayingSongIds(ref, snapshot);
  var queueIndex = queueSongIds.indexOf(songId);
  if (queueIndex == -1) {
    queueIndex = insertIndexAfterCurrentOccurrence(mediaState, queueSongIds);
    queueSongIds.insert(queueIndex, songId);
  }
  replaceNowPlayingQueueAndPlayIndex(
    ref: ref,
    snapshot: snapshot,
    i18n: i18n,
    songIds: queueSongIds,
    queueIndex: queueIndex,
    showQueueUpdatedNotification: false,
  );
}

int? nextPlayableQueueIndex({
  required List<int> songIds,
  required List<LibrarySong> songs,
  required int currentIndex,
  required PlaybackMode mode,
  required bool forward,
  required bool automatic,
}) {
  final known = songs.map((song) => song.id).toSet();
  final playable = songs.where(canPlayLibrarySong).map((s) => s.id).toSet();
  var index = currentIndex;
  final effectiveMode =
      mode == PlaybackMode.repeatOne &&
              (currentIndex < 0 ||
                  (known.contains(songIds[currentIndex]) &&
                      !playable.contains(songIds[currentIndex])))
          ? PlaybackMode.once
          : mode;
  for (var checked = 0; checked < songIds.length; checked++) {
    final next = nextQueueIndexForPlayback(
      queueLength: songIds.length,
      currentIndex: index,
      mode: effectiveMode,
      forward: forward,
      automatic: automatic,
    );
    if (next == null) return null;
    if (!known.contains(songIds[next]) || playable.contains(songIds[next]))
      return next;
    index = next;
  }
  return null;
}

Future<void> _prepareFollowingSongs(
  LibraryRepository repository,
  Map<int, String> paths,
) async {
  try {
    await repository.loadRemoteSongDetails(paths, refresh: false);
  } catch (error, stack) {
    SystemLog.playback('metadata prefetch failed', error: error);
    SystemLog.error('Next track metadata prefetch failed', error, stack);
  }
}
