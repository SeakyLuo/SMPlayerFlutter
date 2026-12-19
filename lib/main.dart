import 'package:smplayer_flutter/src/platform/android_playback_service.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:smplayer_flutter/src/platform/system_log.dart';
import 'package:smplayer_flutter/src/app/app_appearance_model.dart';
import 'package:smplayer_flutter/src/app/app_route_model.dart';
import 'package:smplayer_flutter/src/app/app_router.dart';
import 'package:smplayer_flutter/src/app/app_window_state_model.dart';
import 'package:smplayer_flutter/src/app/splash_screen.dart';
import 'package:smplayer_flutter/src/app/touch_context_menu.dart';
import 'package:smplayer_flutter/src/i18n/app_i18n.dart';
import 'package:smplayer_flutter/src/library/data/library_providers.dart';
import 'package:smplayer_flutter/src/library/data/library_repository.dart';
import 'package:smplayer_flutter/src/platform/desktop_feature_service.dart';
import 'package:smplayer_flutter/src/platform/app_center_crash_reporter.dart';
import 'package:smplayer_flutter/src/platform/external_open_model.dart';
import 'package:smplayer_flutter/src/remote/music_source_providers.dart';
import 'package:smplayer_flutter/src/remote/music_share_relay_host.dart';
import 'package:smplayer_flutter/src/settings/settings_controller.dart';
import 'package:smplayer_flutter/src/settings/settings_model.dart';
import 'package:screen_retriever/screen_retriever.dart' as screen;
import 'package:window_manager/window_manager.dart';

import 'src/remote/music_share_background_runtime.dart';

@pragma('vm:entry-point')
void backgroundSharingMain() {
  unawaited(musicSharingWorker());
}

void main(List<String> args) {
  if (args.contains('--sharing-worker')) {
    backgroundSharingMain();
    return;
  }
  final crashReporter = AppCenterCrashReporter();
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    crashReporter.register();
    if (Platform.isAndroid) {
      WidgetsBinding.instance.deferFirstFrame();
      await androidPlayback.initialize();
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    await SystemLog.initialize();
    SystemLog.info('Launch arguments: $args');
    if (Platform.isWindows) {
      WidgetsBinding.instance.deferFirstFrame();
      JustAudioMediaKit.ensureInitialized(windows: true, linux: false);
    }
    runApp(SmPlayerBootstrap(args: args));
  }, crashReporter.handleUncaughtError);
}

class SmPlayerBootstrap extends StatefulWidget {
  const SmPlayerBootstrap({super.key, required this.args});

  final List<String> args;

  @override
  State<SmPlayerBootstrap> createState() => _SmPlayerBootstrapState();
}

class _SmPlayerBootstrapState extends State<SmPlayerBootstrap> {
  _SmPlayerStartupState? _startupState;

  @override
  void initState() {
    super.initState();
    if (!Platform.isWindows) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(dismissNativeSplash());
      });
    }
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    const repository = LibraryRepository();
    final settingsSnapshot = await repository.initializeSettingsSnapshot();
    final settingsController = SettingsController(settingsSnapshot, repository);
    final settings = settingsController.snapshot;
    setSmPlayerGlobalSettingsSnapshot(settings);
    if (Platform.isWindows) {
      await showNativeSplash(nightMode: isAppNightMode(settings));
    }
    final initialLocation = resolveRestoredPage(settings.lastPage);
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      await _initializeDesktopWindow(settings);
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) {
      settingsController.dispose();
      return;
    }
    setState(() {
      _startupState = _SmPlayerStartupState(
        initialLocation: initialLocation,
        settingsController: settingsController,
      );
    });
    // CarPlay can launch the engine before a phone scene supplies frames.
    if (Platform.isIOS &&
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      WidgetsBinding.instance.scheduleWarmUpFrame();
    }
    if (Platform.isWindows) {
      WidgetsBinding.instance.allowFirstFrame();
    }
  }

  @override
  Widget build(BuildContext context) {
    final startupState = _startupState;
    if (startupState == null) {
      return const SmPlayerSplashScreen();
    }
    return SmPlayerRoot(
      initialLocation: startupState.initialLocation,
      initialSettingsController: startupState.settingsController,
      initialExternalFilePaths: externalAudioPathsFromArgs(widget.args),
      initialExternalCommands: externalAppCommandsFromArgs(widget.args),
    );
  }
}

class _SmPlayerStartupState {
  const _SmPlayerStartupState({
    required this.initialLocation,
    required this.settingsController,
  });

  final String initialLocation;
  final SettingsController settingsController;
}

class SmPlayerRoot extends StatefulWidget {
  const SmPlayerRoot({
    super.key,
    required this.initialLocation,
    required this.initialSettingsController,
    this.initialExternalFilePaths = const [],
    this.initialExternalCommands = const [],
  });

  final String initialLocation;
  final SettingsController initialSettingsController;
  final List<String> initialExternalFilePaths;
  final List<ExternalAppCommand> initialExternalCommands;

  @override
  State<SmPlayerRoot> createState() => _SmPlayerRootState();
}

class _SmPlayerRootState extends State<SmPlayerRoot> {
  late SettingsController _settingsController;
  late GoRouter _router;
  var _reloadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _settingsController = widget.initialSettingsController;
    _router = _createRouter(
      initialLocation: widget.initialLocation,
      initialExternalFilePaths: widget.initialExternalFilePaths,
      initialExternalCommands: widget.initialExternalCommands,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      key: ValueKey('SmPlayerRoot.ProviderScope.$_reloadGeneration'),
      child: SmPlayerApp(
        key: ValueKey('SmPlayerApp.$_reloadGeneration'),
        router: _router,
        settingsController: _settingsController,
      ),
    );
  }

  GoRouter _createRouter({
    required String initialLocation,
    List<String> initialExternalFilePaths = const [],
    List<ExternalAppCommand> initialExternalCommands = const [],
  }) {
    return createSmPlayerRouter(
      initialLocation: initialLocation,
      settingsController: _settingsController,
      initialExternalFilePaths: initialExternalFilePaths,
      initialExternalCommands: initialExternalCommands,
      onDataImported: _reloadAfterDataImport,
    );
  }

  Future<void> _reloadAfterDataImport() async {
    final nextSettingsController = SettingsController(
      null,
      const LibraryRepository(),
    );
    nextSettingsController.suppressAutoPlayOnRestore = true;
    await nextSettingsController.refresh();
    final nextLocation = resolveRestoredPage(
      nextSettingsController.snapshot.lastPage,
    );
    if (!mounted) {
      nextSettingsController.dispose();
      return;
    }
    setState(() {
      _settingsController = nextSettingsController;
      _router = _createRouter(initialLocation: nextLocation);
      _reloadGeneration += 1;
    });
  }
}

class SmPlayerApp extends ConsumerStatefulWidget {
  const SmPlayerApp({
    super.key,
    required this.router,
    required this.settingsController,
  });

  final GoRouter router;
  final SettingsController settingsController;

  @override
  ConsumerState<SmPlayerApp> createState() => _SmPlayerAppState();
}

class _SmPlayerAppState extends ConsumerState<SmPlayerApp>
    with WidgetsBindingObserver {
  Timer? _nightModeTimer;
  late PreferredLanguage _lastPreferredLanguage;
  var _initialDatabaseSnapshotLoaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastPreferredLanguage =
        widget.settingsController.snapshot.preferredLanguage;
    widget.settingsController.addListener(_handleSettingsChanged);
    _scheduleNightModeTimer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nightModeTimer?.cancel();
    widget.settingsController.removeListener(_handleSettingsChanged);
    widget.settingsController.dispose();
    super.dispose();
  }

  void _handleSettingsChanged() {
    final preferredLanguage =
        widget.settingsController.snapshot.preferredLanguage;
    if (_lastPreferredLanguage != preferredLanguage) {
      _lastPreferredLanguage = preferredLanguage;
      evictSmPlayerLocaleAssets();
      ref.invalidate(smPlayerI18nProvider);
    }
    setState(() {});
    _scheduleNightModeTimer();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (_lastPreferredLanguage == PreferredLanguage.system) {
      ref.invalidate(smPlayerI18nProvider);
    }
  }

  @override
  void reassemble() {
    evictSmPlayerLocaleAssets();
    ref.invalidate(smPlayerI18nProvider);
    super.reassemble();
  }

  void _scheduleNightModeTimer() {
    _nightModeTimer?.cancel();
    if (widget.settingsController.snapshot.nightMode != NightMode.auto) {
      return;
    }
    final now = DateTime.now();
    final nextMinute = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + 1,
    );
    _nightModeTimer = Timer(nextMinute.difference(now), () {
      if (!mounted) {
        return;
      }
      setState(() {});
      _scheduleNightModeTimer();
    });
  }

  @override
  Widget build(BuildContext context) {
    final i18nValue = ref.watch(smPlayerI18nProvider);
    final libraryValue = ref.watch(libraryContentDataProvider);
    final shareReady = ref.watch(musicShareReadyProvider);
    if (supportsMusicShareRelayHost) {
      ref.watch(musicShareRelayHostProvider.notifier);
    }
    if (!_initialDatabaseSnapshotLoaded &&
        (libraryValue.hasValue || libraryValue.hasError)) {
      _initialDatabaseSnapshotLoaded = true;
    }
    final settings = widget.settingsController.snapshot;
    final lightTheme = buildSmPlayerTheme(
      settings,
      brightness: Brightness.light,
    );
    final darkTheme = buildSmPlayerTheme(settings, brightness: Brightness.dark);
    final themeMode = resolveSmPlayerThemeMode(settings);
    final brightness =
        isAppNightMode(settings) ? Brightness.dark : lightTheme.brightness;
    final i18n = i18nValue.valueOrNull;

    if (i18n == null ||
        !_initialDatabaseSnapshotLoaded ||
        (!shareReady.hasValue && !shareReady.hasError)) {
      if (Platform.isIOS) {
        // A headless engine has no phone display to drive the next build.
        void advanceStartup(Object? previous, Object? next) {
          final binding = WidgetsBinding.instance;
          if (binding.lifecycleState != AppLifecycleState.resumed) {
            binding.scheduleWarmUpFrame();
          }
        }

        ref.listen(smPlayerI18nProvider, advanceStartup);
        ref.listen(libraryContentDataProvider, advanceStartup);
        ref.listen(musicShareReadyProvider, advanceStartup);
      }
      return SmPlayerSplashScreen(brightness: brightness);
    }

    if (Platform.isAndroid && !WidgetsBinding.instance.sendFramesToEngine) {
      WidgetsBinding.instance.allowFirstFrame();
    }

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: i18n.t('app.shell'),
      locale: smPlayerLocaleFromName(i18n.locale),
      supportedLocales: smPlayerSupportedLocales,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: themeMode,
      routerConfig: widget.router,
      builder: (context, child) {
        return SmPlayerI18nScope(
          i18n: i18n,
          child: TouchContextMenuAdapter(
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
    );
  }
}

Future<void> _initializeDesktopWindow(SettingsSnapshot settings) async {
  await windowManager.ensureInitialized();
  await Future.wait([
    windowManager.setTitleBarStyle(TitleBarStyle.hidden),
    windowManager.setPreventClose(true),
  ]);
  await _restoreMainWindowState(settings);
}

Future<void> _restoreMainWindowState(SettingsSnapshot settings) async {
  await windowManager.setMinimumSize(mainWindowMinimumSize);
  final savedBounds = parseMainWindowBounds(settings.mainWindowBounds);
  final bounds = resolveInitialMainWindowBounds(
    savedBounds,
    await _mainWindowWorkAreas(),
  );
  // AppKit restores the full-screen Space independently of the saved desktop frame.
  if (Platform.isMacOS && await windowManager.isFullScreen()) return;
  await windowManager.setBounds(bounds);
  await ensureMainWindowVisibleWithPlatformCoordinates();
  if (settings.mainWindowMaximized) {
    await windowManager.maximize();
  }
}

Future<List<Rect>> _mainWindowWorkAreas() async {
  final displays = await screen.screenRetriever.getAllDisplays();
  final primary = await screen.screenRetriever.getPrimaryDisplay();
  return [
    _workAreaForDisplay(primary),
    ...displays
        .where((display) => display.id != primary.id)
        .map(_workAreaForDisplay),
  ];
}

Rect _workAreaForDisplay(screen.Display display) {
  final visiblePosition = display.visiblePosition ?? Offset.zero;
  final visibleSize = display.visibleSize ?? display.size;
  return Rect.fromLTWH(
    visiblePosition.dx,
    visiblePosition.dy,
    visibleSize.width,
    visibleSize.height,
  );
}
