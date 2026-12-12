import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/undoable_notification.dart';
import '../../i18n/app_i18n.dart';
import '../data/library_providers.dart';
import '../data/library_repository.dart';
import '../../remote/music_source_providers.dart';
import '../../remote/music_share_models.dart';
import 'local_folder_model.dart';

class LocalSongLocation {
  const LocalSongLocation(this.songId, this.folderPath);

  final int songId;
  final String folderPath;
}

final localSongLocationProvider = StateProvider<LocalSongLocation?>(
  (ref) => null,
);

Future<bool> locateSongInLocal(
  BuildContext context,
  int songId, {
  ValueChanged<String>? onNavigate,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final snapshot = container.read(libraryContentDataProvider).valueOrNull;
  final repository = container.read(libraryRepositoryProvider);
  final i18n = context.smPlayerI18n;
  final share = container.read(musicShareProvider);
  final dismissLoading = showAppLoadingNotification(
    i18n.t('context.openingLocal'),
    delay: const Duration(milliseconds: 150),
  );
  late final String folderPath;
  try {
    final cachedSong =
        container.read(librarySongOverridesProvider)[songId] ??
        snapshot?.songs.where((song) => song.id == songId).firstOrNull;
    final songPath =
        cachedSong?.path ?? (await repository.songReferences([songId]))[songId];
    if (!context.mounted) return false;
    if (songPath == null) {
      throw const MusicShareException('local.cannotLocateSong');
    }
    final source = LibrarySource.fromPath(songPath);
    if (source is RemoteLibrarySource) {
      final data = await repository
          .dataSource(source)
          .query(LibraryDataQuery(LibraryQueryKind.songs, songIds: [songId]));
      if (!context.mounted) return false;
      final folder = data.songFolderPaths[songId];
      if (folder == null) {
        throw const MusicShareException('local.cannotLocateSong');
      }
      final remoteRoot = '$remoteMusicScheme://${source.deviceId}';
      folderPath =
          folder == remoteRoot ? '' : folder.substring(remoteRoot.length + 1);
    } else {
      if (snapshot == null ||
          !isLocalPathUnderRoot(songPath, snapshot.rootPath)) {
        throw const MusicShareException('local.cannotLocateSong');
      }
      folderPath = getSongFolderRelativePath(songPath, snapshot.rootPath);
    }
    if (share.selectedSource != source.deviceId) {
      await share.selectSource(source.deviceId);
    }
  } catch (error) {
    if (context.mounted) {
      showAppNotification(
        context: context,
        message: i18n.t(
          error is MusicShareException
              ? error.messageKey
              : 'share.connectionFailed',
        ),
      );
    }
    return false;
  } finally {
    dismissLoading();
  }
  if (!context.mounted) return false;
  container.read(localSongLocationProvider.notifier).state = LocalSongLocation(
    songId,
    folderPath,
  );
  final location =
      Uri(path: '/local', queryParameters: {'path': folderPath}).toString();
  if (onNavigate != null) {
    onNavigate(location);
  } else {
    context.go(location);
  }
  return true;
}

class LocalSongLocationHighlight extends StatelessWidget {
  const LocalSongLocationHighlight({
    super.key,
    required this.active,
    required this.child,
  });

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: active ? accent.withValues(alpha: 0.14) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      foregroundDecoration: BoxDecoration(
        border: Border.all(
          color: active ? accent : Colors.transparent,
          width: 2,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: child,
    );
  }
}
