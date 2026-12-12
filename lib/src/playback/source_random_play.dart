import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../platform/system_log.dart';

import '../app/undoable_notification.dart';
import '../i18n/app_i18n.dart';
import '../library/data/library_providers.dart';
import '../library/ui/menu_flyout.dart';
import '../remote/music_share_models.dart';
import '../remote/music_source_providers.dart';

Future<List<MenuFlyoutItem>> loadSourceShuffleMenu(
  BuildContext context,
  SmPlayerI18n i18n,
  ValueChanged<List<int>> onPlaySongs,
  int limit, {
  bool notifyWhenEmpty = true,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final source = container.read(selectedLibraryDataSourceProvider);
  final notificationContext =
      Navigator.of(context, rootNavigator: true).context;
  final route = GoRouter.of(context).routeInformationProvider.value.uri.path;
  final elapsed = Stopwatch()..start();
  SystemLog.info(
    'Random playback menu requested: route=$route; source=${source.source.deviceId}; limit=$limit',
  );
  final Set<LibrarySelectionKind> modes;
  try {
    modes = (await source.selectionModes(limit)).toSet();
  } catch (error, stack) {
    SystemLog.error(
      'Random playback menu failed: route=$route; source=${source.source.deviceId}; '
      'elapsedMs=${elapsed.elapsedMilliseconds}',
      error,
      stack,
    );
    rethrow;
  }
  const labels = {
    LibrarySelectionKind.library: 'random.musicLibrary',
    LibrarySelectionKind.artist: 'common.artist',
    LibrarySelectionKind.album: 'common.album',
    LibrarySelectionKind.folder: 'random.localFolder',
    LibrarySelectionKind.recentAdded: 'common.recentAdded',
    LibrarySelectionKind.recentPlayed: 'random.recentPlayed',
    LibrarySelectionKind.mostPlayed: 'random.mostPlayed',
    LibrarySelectionKind.leastPlayed: 'random.leastPlayed',
    LibrarySelectionKind.favorites: 'common.myFavorites',
    LibrarySelectionKind.playlist: 'common.playlist',
  };
  if (notifyWhenEmpty && modes.isEmpty && notificationContext.mounted) {
    showAppNotification(
      context: notificationContext,
      message: i18n.t('app.libraryEmpty'),
    );
  }
  var selectionRevision = 0;
  return [
    for (final entry in labels.entries)
      if (modes.contains(entry.key))
        MenuFlyoutItem(
          key: entry.key.name,
          text: i18n.t(entry.value),
          icon: switch (entry.key) {
            LibrarySelectionKind.library => FluentIcons.library_24_regular,
            LibrarySelectionKind.artist => FluentIcons.people_24_regular,
            LibrarySelectionKind.folder => FluentIcons.hard_drive_24_regular,
            LibrarySelectionKind.favorites => FluentIcons.heart_24_regular,
            LibrarySelectionKind.album || LibrarySelectionKind.playlist => null,
            _ => FluentIcons.clock_24_regular,
          },
          useAlbumIcon: entry.key == LibrarySelectionKind.album,
          usePlaylistIcon: entry.key == LibrarySelectionKind.playlist,
          keepOpen: true,
          pendingText: i18n.t('nowPlaying.loading'),
          onPressed: () async {
            final revision = ++selectionRevision;
            try {
              final ids = await source.selectSongIds(
                LibrarySelectionRequest(entry.key, limit: limit),
              );
              if (revision != selectionRevision ||
                  !notificationContext.mounted ||
                  container.read(selectedLibraryDataSourceProvider).source !=
                      source.source) {
                return;
              }
              if (ids.isEmpty) {
                showAppNotification(
                  context: notificationContext,
                  message: i18n.t('random.noPlayableSongs'),
                );
                return;
              }
              closeOpenMenuFlyouts();
              onPlaySongs(ids);
            } catch (error) {
              if (revision == selectionRevision &&
                  notificationContext.mounted) {
                showAppNotification(
                  context: notificationContext,
                  message: i18n.t(
                    error is MusicShareException
                        ? error.messageKey
                        : 'share.connectionFailed',
                  ),
                );
              }
            }
          },
        ),
  ];
}
