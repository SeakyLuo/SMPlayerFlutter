part of 'desktop_feature_service.dart';

abstract class DesktopFeatureService {
  Future<void> initialize(ValueChanged<DesktopFeatureAction> onAction);

  Future<List<String>> getSystemFonts();

  Future<void> updateTray(DesktopTrayState state);

  Future<void> showTrackNotification(TrackNotificationPayload payload);

  Future<void> updateMediaSession(MediaSessionDisplayState state);

  Future<bool> updateDesktopLyricsState(DesktopLyricsDisplayState state);

  Future<void> enterMiniMode();
  Future<void> exitMiniMode();
  Future<MiniModePanelLayout?> setMiniModePanel(MiniModePanel? panel);
  Future<void> startWindowDrag();
  Future<void> stopWindowDrag();

  Future<void> setWindowFullScreen(bool fullScreen);

  Future<void> setWindowControlsLight(bool light);

  Future<bool> getWindowFullScreen();

  Future<bool> getWindowMaximized();

  Future<bool> getWindowVisible();

  Future<void> showWindow();

  Future<void> toggleWindowVisibility();

  Future<void> minimizeWindow();

  Future<void> toggleWindowMaximized();

  Future<void> closeWindow();

  Future<void> quit();

  void dispose();
}

DesktopFeatureService createDesktopFeatureService({
  LibraryRepository? settingsRepository,
}) {
  if (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
    return TrayWindowDesktopFeatureService(
      settingsRepository: settingsRepository ?? const LibraryRepository(),
    );
  }
  if (!kIsWeb && Platform.isAndroid) {
    return MobileExternalOpenFeatureService();
  }
  return const NoopDesktopFeatureService();
}

class NoopDesktopFeatureService implements DesktopFeatureService {
  const NoopDesktopFeatureService();

  @override
  Future<void> initialize(ValueChanged<DesktopFeatureAction> onAction) async {}

  @override
  Future<List<String>> getSystemFonts() async {
    return const [];
  }

  @override
  Future<void> updateTray(DesktopTrayState state) async {}

  @override
  Future<void> showTrackNotification(TrackNotificationPayload payload) async {}

  @override
  Future<void> updateMediaSession(MediaSessionDisplayState state) async {}

  @override
  Future<bool> updateDesktopLyricsState(DesktopLyricsDisplayState state) async {
    return true;
  }

  @override
  Future<void> enterMiniMode() async {}

  @override
  Future<void> exitMiniMode() async {}

  @override
  Future<MiniModePanelLayout?> setMiniModePanel(MiniModePanel? panel) async =>
      null;

  @override
  Future<void> startWindowDrag() async {}

  @override
  Future<void> stopWindowDrag() async {}

  @override
  Future<void> setWindowFullScreen(bool fullScreen) async {}

  @override
  Future<void> setWindowControlsLight(bool light) async {}

  @override
  Future<bool> getWindowFullScreen() async {
    return false;
  }

  @override
  Future<bool> getWindowMaximized() async {
    return false;
  }

  @override
  Future<bool> getWindowVisible() async {
    return true;
  }

  @override
  Future<void> showWindow() async {}

  @override
  Future<void> toggleWindowVisibility() async {}

  @override
  Future<void> minimizeWindow() async {}

  @override
  Future<void> toggleWindowMaximized() async {}

  @override
  Future<void> closeWindow() async {}

  @override
  Future<void> quit() async {}

  @override
  void dispose() {}
}

class MobileExternalOpenFeatureService extends NoopDesktopFeatureService {
  MobileExternalOpenFeatureService();

  ValueChanged<DesktopFeatureAction>? _onAction;

  @override
  Future<void> initialize(ValueChanged<DesktopFeatureAction> onAction) async {
    _onAction = onAction;
    _desktopFeatureChannel.setMethodCallHandler(_handlePlatformMethodCall);
    final arguments = await _desktopFeatureChannel.invokeMethod<List<dynamic>>(
      'takeInitialExternalArguments',
    );
    if (arguments == null || arguments.isEmpty) {
      return;
    }
    _handleExternalArguments(arguments.whereType<String>().toList());
  }

  Future<void> _handlePlatformMethodCall(MethodCall call) async {
    if (call.method != 'openExternalArguments') {
      return;
    }
    _handleExternalArguments(
      (call.arguments as List).whereType<String>().toList(growable: false),
    );
  }

  void _handleExternalArguments(List<String> arguments) {
    _emitOpenExternalAudioFiles(externalAudioPathsFromArgs(arguments));
    for (final command in externalAppCommandsFromArgs(arguments)) {
      _emit(_desktopFeatureActionFromExternal(command));
    }
  }

  void _emitOpenExternalAudioFiles(List<String> paths) {
    if (paths.isEmpty) {
      return;
    }
    _emit(
      DesktopFeatureAction(
        DesktopFeatureCommand.openExternalAudioFiles,
        filePaths: paths,
      ),
    );
  }

  void _emit(DesktopFeatureAction action) {
    _onAction?.call(action);
  }

  @override
  void dispose() {
    _desktopFeatureChannel.setMethodCallHandler(null);
  }
}

class TrayWindowDesktopFeatureService
    with tray.TrayListener, WindowListener, screen.ScreenListener
    implements DesktopFeatureService {
  TrayWindowDesktopFeatureService({LibraryRepository? settingsRepository})
    : _settingsRepository = settingsRepository ?? const LibraryRepository();

  static const _mainWindowStateSaveDelay = Duration(milliseconds: 350);

  final LibraryRepository _settingsRepository;
  ValueChanged<DesktopFeatureAction>? _onAction;
  DesktopTrayState? _lastTrayState;
  List<String>? _cachedSystemFonts;
  Rect? _boundsBeforeMiniMode;
  MiniModePanelLayout? _miniModePanelLayout;
  Offset _miniModePanelShift = Offset.zero;
  Timer? _mainWindowStateSaveDebounce;
  Future<void> _mainWindowStateWriteQueue = Future.value();
  var _wasMaximizedBeforeMiniMode = false;
  var _initialized = false;
  var _quitting = false;
  var _shownTrayHint = false;
  var _miniModeActive = false;
  var _windowMinimized = false;
  bool? _windowControlsLight;

  @override
  Future<void> initialize(ValueChanged<DesktopFeatureAction> onAction) async {
    _onAction = onAction;
    if (_initialized) {
      return;
    }
    _initialized = true;
    WidgetsFlutterBinding.ensureInitialized();
    await _ignorePlatformErrors(windowManager.ensureInitialized());
    await _ignorePlatformErrors(windowManager.setPreventClose(true));
    windowManager.addListener(this);
    screen.screenRetriever.addListener(this);
    tray.trayManager.addListener(this);
    await _ignorePlatformErrors(
      tray.trayManager.setIcon('assets/branding/monotone_no_bg.png'),
    );
    _desktopFeatureChannel.setMethodCallHandler(_handlePlatformMethodCall);
    await _takeInitialExternalArguments();
  }

  Future<void> _takeInitialExternalArguments() async {
    try {
      final arguments = await _desktopFeatureChannel
          .invokeMethod<List<dynamic>>('takeInitialExternalArguments');
      if (arguments == null || arguments.isEmpty) {
        return;
      }
      _handleExternalArguments(arguments.whereType<String>().toList());
    } on Object {
      // Native argument handoff is only implemented where the platform shell
      // supports live file/protocol open events.
    }
  }

  @override
  Future<List<String>> getSystemFonts() async {
    final cached = _cachedSystemFonts;
    if (cached != null) {
      return cached;
    }
    final fonts = await loadDesktopSystemFonts();
    _cachedSystemFonts = fonts;
    return fonts;
  }

  @override
  Future<void> updateTray(DesktopTrayState state) async {
    _lastTrayState = state;
    if (Platform.isMacOS) await _updateDockMenu(state);
    final entries = buildDesktopTrayMenuEntries(state);
    final menu = tray.Menu(items: entries.map(_toTrayMenuItem).toList());
    await _ignorePlatformErrors(windowManager.setTitle(state.appTitle));
    await _ignorePlatformErrors(tray.trayManager.setToolTip(state.appTitle));
    await _ignorePlatformErrors(tray.trayManager.setContextMenu(menu));
    if (Platform.isWindows) {
      final recentItems = await Future.wait(
        state.recentSongs.take(desktopRecentSongLimit).map((song) async {
          return {
            'path': song.path,
            'iconPath': await _prepareWindowsJumpListArtworkIcon(song),
          };
        }),
      );
      await _ignorePlatformErrors(
        _desktopFeatureChannel.invokeMethod<void>('setRecentDocuments', {
          'appTitle': state.appTitle,
          'label': state.labels.recent,
          'items': recentItems,
        }),
      );
    }
  }

  Future<void> _updateDockMenu(DesktopTrayState state) => _ignorePlatformErrors(
    _desktopFeatureChannel.invokeMethod<void>(
      'updateDockMenu',
      buildDesktopTrayMenuEntries(
        state,
        includeQuit: false,
      ).map((entry) => entry.toNativeMenuItem()).toList(),
    ),
  );

  Future<String> _prepareWindowsJumpListArtworkIcon(
    DesktopRecentSong song,
  ) async {
    if (song.artworkPath.isEmpty) {
      return '';
    }
    final artworkFile = File(song.artworkPath);
    if (!artworkFile.existsSync()) {
      return '';
    }

    final iconDirectory = Directory(
      path.join(artworkFile.parent.path, 'JumpListIcons'),
    );
    if (!iconDirectory.existsSync()) {
      iconDirectory.createSync();
    }
    final iconFile = File(
      path.join(
        iconDirectory.path,
        '${path.basenameWithoutExtension(artworkFile.path)}_${song.id}.ico',
      ),
    );
    if (iconFile.existsSync()) {
      return iconFile.path;
    }

    final codec = await ui.instantiateImageCodec(
      await artworkFile.readAsBytes(),
      targetWidth: 64,
      targetHeight: 64,
    );
    final frame = await codec.getNextFrame();
    final pngData = await frame.image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    final pngBytes = pngData!.buffer.asUint8List();
    final header =
        ByteData(22)
          ..setUint16(0, 0, Endian.little)
          ..setUint16(2, 1, Endian.little)
          ..setUint16(4, 1, Endian.little)
          ..setUint8(6, 64)
          ..setUint8(7, 64)
          ..setUint8(8, 0)
          ..setUint8(9, 0)
          ..setUint16(10, 1, Endian.little)
          ..setUint16(12, 32, Endian.little)
          ..setUint32(14, pngBytes.length, Endian.little)
          ..setUint32(18, 22, Endian.little);
    await iconFile.writeAsBytes([...header.buffer.asUint8List(), ...pngBytes]);
    frame.image.dispose();
    codec.dispose();
    return iconFile.path;
  }

  @override
  Future<void> showTrackNotification(TrackNotificationPayload payload) async {
    final body = desktopNotificationBody(payload);
    if (Platform.isMacOS) {
      await _desktopFeatureChannel.invokeMethod<void>('showTrackNotification', {
        'title': payload.title,
        'body': body,
        'songId': payload.songId,
        'silent': payload.silent,
        'artworkPath': await desktopNotificationArtworkPath(
          payload.artworkPath,
        ),
      });
      return;
    }

    if (Platform.isWindows) {
      final result = await Process.run('powershell.exe', [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        windowsToastPowerShellCommand(payload),
      ]);
      if (result.exitCode != 0) {
        throw ProcessException(
          'powershell.exe',
          const [],
          'Windows notification failed: ${result.stderr}',
          result.exitCode,
        );
      }
      return;
    }

    if (Platform.isLinux) {
      await _ignorePlatformErrors(
        _desktopFeatureChannel.invokeMethod<void>('showTrackNotification', {
          'title': payload.title,
          'body': body,
          'songId': payload.songId,
          'silent': payload.silent,
        }),
      );
    }
  }

  @override
  Future<void> updateMediaSession(MediaSessionDisplayState state) async {
    await _ignorePlatformErrors(
      _desktopFeatureChannel.invokeMethod<void>(
        'updateMediaSession',
        state.toPlatformMap(),
      ),
    );
  }

  @override
  Future<bool> updateDesktopLyricsState(DesktopLyricsDisplayState state) async {
    try {
      await _desktopFeatureChannel.invokeMethod<void>(
        'updateDesktopLyricsWindow',
        state.toPlatformMap(),
      );
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> enterMiniMode() async {
    await _ignorePlatformErrors(_enterMiniMode());
  }

  @override
  Future<void> exitMiniMode() async {
    await _ignorePlatformErrors(_exitMiniMode());
  }

  @override
  Future<MiniModePanelLayout?> setMiniModePanel(MiniModePanel? panel) =>
      _setMiniModePanel(panel);

  @override
  Future<void> startWindowDrag() async {
    await _ignorePlatformErrors(windowManager.startDragging());
  }

  @override
  Future<void> stopWindowDrag() async {}

  @override
  Future<void> setWindowFullScreen(bool fullScreen) async {
    await _ignorePlatformErrors(_setWindowFullScreen(fullScreen));
  }

  @override
  Future<void> setWindowControlsLight(bool light) async {
    if (_windowControlsLight == light) {
      return;
    }
    _windowControlsLight = light;
    await _ignorePlatformErrors(
      _desktopFeatureChannel.invokeMethod<void>('setWindowControlsLight', {
        'light': light,
      }),
    );
  }

  @override
  Future<bool> getWindowFullScreen() async {
    try {
      return await windowManager.isFullScreen();
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> getWindowMaximized() async {
    return await windowManager.isMaximized();
  }

  @override
  Future<bool> getWindowVisible() async {
    try {
      return await windowManager.isVisible();
    } on Object {
      return true;
    }
  }

  @override
  Future<void> showWindow() async {
    await windowManager.show();
    await _ensureMainWindowVisible();
    await windowManager.focus();
    _emit(
      const DesktopFeatureAction(
        DesktopFeatureCommand.windowVisibilityChanged,
        isWindowVisible: true,
      ),
    );
  }

  @override
  Future<void> toggleWindowVisibility() async {
    final visible = await windowManager.isVisible();
    if (visible) {
      await windowManager.hide();
      _emit(
        const DesktopFeatureAction(
          DesktopFeatureCommand.windowVisibilityChanged,
          isWindowVisible: false,
        ),
      );
    } else {
      await windowManager.show();
      await _ensureMainWindowVisible();
      await windowManager.focus();
      _emit(
        const DesktopFeatureAction(
          DesktopFeatureCommand.windowVisibilityChanged,
          isWindowVisible: true,
        ),
      );
    }
  }

  @override
  Future<void> minimizeWindow() async {
    await _ignorePlatformErrors(windowManager.minimize());
  }

  @override
  Future<void> toggleWindowMaximized() async {
    final isMaximized = await windowManager.isMaximized();
    if (isMaximized) {
      await _ignorePlatformErrors(windowManager.unmaximize());
    } else {
      await _ignorePlatformErrors(windowManager.maximize());
    }
  }

  @override
  Future<void> closeWindow() async {
    await _ignorePlatformErrors(windowManager.close());
  }

  @override
  Future<void> quit() async {
    _quitting = true;
    await _ignorePlatformErrors(tray.trayManager.destroy());
    await _ignorePlatformErrors(windowManager.destroy());
  }

  @override
  void onTrayIconMouseDown() {
    if (Platform.isMacOS) {
      unawaited(tray.trayManager.popUpContextMenu());
      return;
    }
    _emit(
      const DesktopFeatureAction(DesktopFeatureCommand.toggleWindowVisibility),
    );
  }

  @override
  void onTrayIconRightMouseDown() {
    unawaited(tray.trayManager.popUpContextMenu());
  }

  @override
  void onWindowClose() {
    unawaited(_handleWindowClose());
  }

  Future<void> _handleWindowClose() async {
    await _saveMainWindowState(immediate: true);
    final state = _lastTrayState;
    if (_quitting || state?.quitOnClose == true) {
      _emit(const DesktopFeatureAction(DesktopFeatureCommand.quit));
      return;
    }
    await windowManager.hide();
    _emit(
      const DesktopFeatureAction(
        DesktopFeatureCommand.windowVisibilityChanged,
        isWindowVisible: false,
      ),
    );
    if (!_shownTrayHint && state != null) {
      _shownTrayHint = true;
      unawaited(
        _ignorePlatformErrors(
          showTrackNotification(
            TrackNotificationPayload(
              songId: 0,
              title: state.labels.trayRunningTitle,
              artist: state.labels.trayRunningBody,
              album: '',
              artworkPath: '',
              silent: true,
            ),
          ),
        ),
      );
    }
  }

  @override
  void onWindowMoved() {
    unawaited(_saveMainWindowState());
  }

  @override
  void onWindowResized() {
    unawaited(_saveMainWindowState());
  }

  @override
  void onWindowMinimize() {
    _windowMinimized = true;
    _mainWindowStateSaveDebounce?.cancel();
  }

  @override
  void onWindowRestore() {
    _windowMinimized = false;
    unawaited(_ensureMainWindowVisible());
  }

  @override
  void onScreenEvent(String eventName) {
    unawaited(_ensureMainWindowVisible());
  }

  @override
  void onWindowMaximize() {
    _emit(
      const DesktopFeatureAction(
        DesktopFeatureCommand.windowMaximizedChanged,
        isWindowMaximized: true,
      ),
    );
    unawaited(_saveMainWindowState(immediate: true));
  }

  @override
  void onWindowUnmaximize() {
    _emit(
      const DesktopFeatureAction(
        DesktopFeatureCommand.windowMaximizedChanged,
        isWindowMaximized: false,
      ),
    );
    unawaited(_handleWindowUnmaximize());
  }

  @override
  void onWindowEnterFullScreen() {
    _emit(
      const DesktopFeatureAction(
        DesktopFeatureCommand.windowFullScreenChanged,
        isWindowFullScreen: true,
      ),
    );
  }

  @override
  void onWindowLeaveFullScreen() {
    _emit(
      const DesktopFeatureAction(
        DesktopFeatureCommand.windowFullScreenChanged,
        isWindowFullScreen: false,
      ),
    );
  }

  @override
  void dispose() {
    _mainWindowStateSaveDebounce?.cancel();
    tray.trayManager.removeListener(this);
    windowManager.removeListener(this);
    screen.screenRetriever.removeListener(this);
    _desktopFeatureChannel.setMethodCallHandler(null);
  }

  Future<void> _handlePlatformMethodCall(MethodCall call) async {
    if (call.method == 'openFiles') {
      _emitOpenExternalAudioFiles(
        (call.arguments as List).whereType<String>().toList(growable: false),
      );
      return;
    }

    if (call.method == 'openExternalArguments') {
      _handleExternalArguments(
        (call.arguments as List).whereType<String>().toList(growable: false),
      );
      return;
    }

    if (call.method == 'desktopLyricsBoundsChanged') {
      final bounds = call.arguments as String;
      _emit(
        DesktopFeatureAction(
          DesktopFeatureCommand.desktopLyricsBoundsChanged,
          desktopLyricsBounds: bounds,
        ),
      );
      return;
    }

    if (call.method == 'dockMenuAction') {
      final item = call.arguments as Map;
      _emit(
        DesktopFeatureAction(
          DesktopFeatureCommand.values.byName(item['command'] as String),
          songId: item['songId'] as int?,
        ),
      );
      return;
    }

    if (call.method != 'desktopCommand') {
      return;
    }
    final command = call.arguments as String;
    if (command.startsWith('seek-to:')) {
      final seconds = double.tryParse(command.substring('seek-to:'.length));
      if (seconds != null) {
        _emit(
          DesktopFeatureAction(
            DesktopFeatureCommand.mediaSessionSeekTo,
            seekSeconds: seconds,
          ),
        );
      }
      return;
    }
    _emit(DesktopFeatureAction(_desktopFeatureCommandFromPlatform(command)));
  }

  void _handleExternalArguments(List<String> arguments) {
    _emitOpenExternalAudioFiles(externalAudioPathsFromArgs(arguments));
    for (final command in externalAppCommandsFromArgs(arguments)) {
      _emit(_desktopFeatureActionFromExternal(command));
    }
  }

  void _emitOpenExternalAudioFiles(List<String> paths) {
    if (paths.isEmpty) {
      return;
    }
    _emit(
      DesktopFeatureAction(
        DesktopFeatureCommand.openExternalAudioFiles,
        filePaths: paths,
      ),
    );
  }

  tray.MenuItem _toTrayMenuItem(DesktopTrayMenuEntry entry) {
    if (entry.separator) {
      return tray.MenuItem.separator();
    }
    if (entry.children.isNotEmpty) {
      return tray.MenuItem.submenu(
        key: _menuKey(entry),
        label: entry.label,
        submenu: tray.Menu(items: entry.children.map(_toTrayMenuItem).toList()),
      );
    }
    return tray.MenuItem(
      key: _menuKey(entry),
      label: entry.label,
      onClick: (_) {
        final action = entry.action;
        if (action != null) {
          _emit(DesktopFeatureAction(action, songId: entry.songId));
        }
      },
    );
  }

  String _menuKey(DesktopTrayMenuEntry entry) {
    final action = entry.action?.name ?? 'submenu';
    return entry.songId == null ? action : '$action-${entry.songId}';
  }

  void _emit(DesktopFeatureAction action) {
    _onAction?.call(action);
  }
}
