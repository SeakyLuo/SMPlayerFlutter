import 'dart:async';
import 'dart:io';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../i18n/app_i18n.dart';
import '../library/data/library_local_scan_service.dart';
import '../library/data/library_models.dart';
import '../library/data/library_providers.dart';
import '../library/data/library_scan_task_coordinator.dart';
import '../settings/settings_controller.dart';
import 'input_dialog.dart';
import 'undoable_notification.dart';

typedef _Change = ({String label, String? from});
typedef _Report = Map<String, _Change>;

class FolderWatchHost extends ConsumerStatefulWidget {
  const FolderWatchHost(this.settings, this.playerHeight, {super.key});
  final SettingsController settings;
  final double? playerHeight;
  @override
  ConsumerState<FolderWatchHost> createState() => _FolderWatchHostState();
}

class _FolderWatchHostState extends ConsumerState<FolderWatchHost> {
  static const missing = 'local.updateFolderProgressMissing';
  final report = ValueNotifier<_Report>({});
  final busy = ValueNotifier(false);
  StreamSubscription<FileSystemEvent>? subscription;
  Timer? debounce;
  Timer? reconnect;
  LocalFolderScanCancellation? cancellation;
  String root = '';
  String? pending;
  final moves = <String, String>{};
  final sidecars = <String>{};
  int generation = 0;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(configure);
    configure();
  }

  void stop() {
    generation++;
    subscription?.cancel();
    reconnect?.cancel();
    debounce?.cancel();
    cancellation?.cancel();
    pending = null;
    sidecars.clear();
    moves.clear();
    failed = false;
  }

  @override
  void dispose() {
    widget.settings.removeListener(configure);
    stop();
    report.dispose();
    busy.dispose();
    super.dispose();
  }

  void configure() {
    final settings = widget.settings.snapshot;
    final next = settings.watchMusicFolder ? settings.rootPath : '';
    if (root == next) return;
    stop();
    root = next;
    report.value = {};
    if (root.isNotEmpty) listen(generation);
  }

  void listen(int token) {
    void disconnected() {
      if (token != generation) return;
      subscription?.cancel();
      debounce?.cancel();
      cancellation?.cancel();
      moves.clear();
      notifyFailure();
      reconnect?.cancel();
      reconnect = Timer(const Duration(seconds: 30), () => listen(token));
    }

    try {
      subscription = Directory(root)
          .watch(recursive: true)
          .listen(
            (event) {
              if (token != generation) return;
              final path = event.path;
              final dest =
                  event is FileSystemMoveEvent ? event.destination : null;
              final lyrics =
                  !event.isDirectory &&
                  p.extension(path).toLowerCase() == '.lrc';
              final lyricsDest =
                  dest != null && p.extension(dest).toLowerCase() == '.lrc';
              if (lyrics) sidecars.add(path);
              if (lyricsDest && p.isWithin(root, dest)) sidecars.add(dest);
              if (!event.isDirectory &&
                  !lyrics &&
                  !lyricsDest &&
                  !isScannableAudioFile(path) &&
                  !(dest != null && isScannableAudioFile(dest))) {
                return;
              }
              if (dest != null && p.isWithin(root, dest)) {
                moves[path] = dest;
                include(p.dirname(dest));
              }
              include(p.equals(path, root) ? root : p.dirname(path));
              schedule();
            },
            onError: (Object error) => disconnected(),
            onDone: disconnected,
            cancelOnError: true,
          );
      include(root);
      schedule();
    } on FileSystemException {
      disconnected();
    }
  }

  void include(String folder) {
    if (!p.equals(root, folder) && !p.isWithin(root, folder)) {
      pending = root;
      return;
    }
    var ancestor = pending ?? folder;
    while (!p.equals(ancestor, folder) && !p.isWithin(ancestor, folder)) {
      ancestor = p.dirname(ancestor);
    }
    pending = ancestor;
  }

  void schedule() {
    debounce?.cancel();
    debounce = Timer(const Duration(seconds: 2), scan);
  }

  void notifyFailure() {
    if (failed) return;
    failed = true;
    unawaited(
      showAppNotification(
        context: context,
        message: context.smPlayerI18n.t('settings.watchFailed'),
      ),
    );
  }

  Future<void> scan([Set<String> confirmed = const {}]) async {
    if (busy.value || libraryScanTaskCoordinator.busy) {
      schedule();
      return;
    }
    final folder = pending!;
    pending = null;
    final token = generation;
    final lyrics = Set.of(sidecars);
    sidecars.clear();
    final batch = WatchedFolderBatch(Map.of(moves), confirmed);
    moves.clear();
    final cancel = LocalFolderScanCancellation();
    cancellation = cancel;
    busy.value = true;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final repository = ref.read(libraryRepositoryProvider);
      final result = await repository.refreshLocalFolder(
        folder,
        watchBatch: batch,
        cancellation: cancel,
        onLibraryCommitted:
            (result) => updateLibraryAfterFolderScan(container, result),
      );
      if (!mounted || token != generation) return;
      if (lyrics.isNotEmpty && !result.libraryChanged) {
        await repository.indexMissingLocalLyrics(folderPath: folder);
        if (!mounted || token != generation) return;
      }
      failed = false;
      final entries = {...report.value};
      entries.removeWhere(
        (path, change) =>
            change.label == missing &&
            p.isWithin(folder, path) &&
            !batch.missing.contains(path),
      );
      final changes = <String, _Change>{};
      void record(Iterable<String> paths, String label) {
        for (final path in paths) {
          final old = batch.movedFrom[path];
          if (old != null) entries.remove(old);
          changes[path] = (label: label, from: old);
        }
      }

      record(result.filesAdded, 'local.updateFolderProgressAdded');
      record(result.filesUpdated, 'local.updateFolderProgressUpdated');
      record(result.filesMoved, 'settings.watchMoved');
      record(result.filesRemoved, 'settings.watchRemoved');
      record(batch.missing, missing);
      record(lyrics, 'settings.lyrics');
      final first = report.value.isEmpty && changes.length == 1;
      entries.addAll(changes);
      if (changes.isNotEmpty || entries.length != report.value.length) {
        report.value = entries;
      }
      if (first) {
        final item = changes.entries.single;
        unawaited(
          showAppNotification(
            context: context,
            message:
                '${context.smPlayerI18n.t(item.value.label)} · ${p.basename(item.key)}',
          ),
        );
      }
    } on LocalFolderScanCanceledException {
      if (token == generation && !cancel.isCanceled) {
        notifyFailure();
      }
    } on Object catch (error, stack) {
      developer.log(
        'Music folder sync failed',
        name: 'library.watch',
        error: error,
        stackTrace: stack,
      );
      if (token == generation) notifyFailure();
    } finally {
      if (mounted) busy.value = false;
    }
  }

  Future<void> confirm(BuildContext dialog, Set<String> paths) async {
    final token = generation;
    final i18n = context.smPlayerI18n;
    final ok = await showSmPlayerConfirmDialog(
      context: dialog,
      i18n: i18n,
      title: i18n.t('settings.watchRemove'),
      message: i18n.t('settings.watchConfirm', {'count': paths.length}),
      confirmText: i18n.t('common.confirm'),
    );
    if (!mounted || !ok || token != generation) return;
    if (busy.value || libraryScanTaskCoordinator.busy) {
      unawaited(
        showAppNotification(
          context: context,
          message: i18n.t('library.refreshing'),
        ),
      );
      return;
    }
    debounce?.cancel();
    include(root);
    await scan(paths);
  }

  void showReport() {
    final i18n = context.smPlayerI18n;
    showDialog<void>(
      context: context,
      builder:
          (dialog) => ValueListenableBuilder(
            valueListenable: report,
            builder: (context, entries, _) {
              final items = entries.entries.toList().reversed.toList();
              final absent = {
                for (final item in items)
                  if (item.value.label == missing) item.key,
              };
              String relative(String path) => p.relative(path, from: root);
              return AlertDialog(
                title: Text(i18n.t('settings.watchChanges')),
                content: SizedBox(
                  width: 480,
                  height: 340,
                  child:
                      items.isEmpty
                          ? Center(child: Text(i18n.t('settings.watchEmpty')))
                          : ListView.builder(
                            itemCount: items.length,
                            itemBuilder: (context, index) {
                              final item = items[index];
                              final old = item.value.from;
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(p.basename(item.key)),
                                subtitle: Text(
                                  [
                                    if (old != null) relative(old),
                                    relative(item.key),
                                  ].join(' → '),
                                ),
                                trailing: Text(
                                  i18n.t(item.value.label),
                                  style: TextStyle(
                                    color:
                                        item.value.label == missing
                                            ? Theme.of(
                                              context,
                                            ).colorScheme.error
                                            : Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                  ),
                                ),
                              );
                            },
                          ),
                ),
                actions: [
                  if (entries.length > absent.length)
                    TextButton(
                      onPressed:
                          () =>
                              report.value = {
                                for (final path in absent) path: entries[path]!,
                              },
                      child: Text(i18n.t('settings.watchClear')),
                    ),
                  if (absent.isNotEmpty)
                    ValueListenableBuilder(
                      valueListenable: busy,
                      builder:
                          (context, running, _) => TextButton(
                            onPressed:
                                running ? null : () => confirm(dialog, absent),
                            child: Text(i18n.t('settings.watchRemove')),
                          ),
                    ),
                  TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: Text(i18n.t('common.close')),
                  ),
                ],
              );
            },
          ),
    );
  }

  @override
  Widget build(BuildContext context) => Positioned(
    right: 24,
    bottom: (widget.playerHeight ?? 0) + 16,
    child: ValueListenableBuilder(
      valueListenable: report,
      builder:
          (context, entries, _) =>
              widget.playerHeight == null || entries.isEmpty
                  ? const SizedBox.shrink()
                  : Badge.count(
                    count: entries.length,
                    child: FloatingActionButton.small(
                      heroTag: null,
                      tooltip: context.smPlayerI18n.t('settings.watchChanges'),
                      onPressed: showReport,
                      child: const Icon(Icons.folder_copy_outlined),
                    ),
                  ),
    ),
  );
}
