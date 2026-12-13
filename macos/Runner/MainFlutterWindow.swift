import Cocoa
import Carbon.HIToolbox
import FlutterMacOS
import MediaPlayer
import UserNotifications

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private static let mainWindowFrameAutosaveName = "SMPlayerMainWindowFrame"
  private static let mainWindowMinimumSize = NSSize(width: 506, height: 698)
  private static let functionPlaybackHotKeySignature: OSType = 0x534D504C

  private lazy var trackNotifications = TrackNotifications(window: self)
  private let backgroundSharing = BackgroundSharing()
  private let macControls = SmPlayerMacControls()
  private var musicMenus: MacMusicMenus?
  private var desktopFeatureChannel: FlutterMethodChannel?
  private var functionPlaybackHotKeyHandler: EventHandlerRef?
  private var functionPlaybackHotKeyRefs: [EventHotKeyRef] = []
  private var externalOpenObserver: NSObjectProtocol?
  private var latestDesktopLyricsState: [String: Any]?
  private var changingFullScreenSpace = false
  private var desktopLyricsPanel: NSPanel?
  private var desktopLyricsView: DesktopLyricsNativeView?
  private var nativeSplashView: NativeSplashView?
  private var mediaSessionCommandsInstalled = false
  private var externalOpenChannelReady = false
  private var securityScopedResourceUrls: [URL] = []

  override func awakeFromNib() {
    configureIntegratedTitlebar()
    acceptsMouseMovedEvents = true
    minSize = Self.mainWindowMinimumSize
    setFrameAutosaveName(Self.mainWindowFrameAutosaveName)
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    installNativeSplash(on: flutterViewController.view)

    RegisterGeneratedPlugins(registry: flutterViewController)
    if #available(macOS 26.0, *) {
      flutterViewController.registrar(forPlugin: "SMPlayerNativeGlass").register(
        NativeGlassViewFactory(), withId: "smplayer_flutter/liquid_glass")
    }
    macControls.register(with: flutterViewController)
    backgroundSharing.register(with: flutterViewController.engine)
    musicMenus = MacMusicMenus(messenger: flutterViewController.engine.binaryMessenger)
    desktopFeatureChannel = FlutterMethodChannel(
      name: "smplayer_flutter/desktop_features",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    desktopFeatureChannel?.setMethodCallHandler(handleDesktopFeatureMethodCall)
    UNUserNotificationCenter.current().delegate = trackNotifications
    SmPlayerExternalFileAccessStore.shared.restoreAccess()
    restoreSecurityScopedDirectoryAccess()
    installMediaSessionCommandCenter()
    installFunctionPlaybackHotKeys()
    installExternalOpenObserver()
    for name in [NSWindow.willEnterFullScreenNotification, NSWindow.willExitFullScreenNotification] {
      NotificationCenter.default.addObserver(
        self, selector: #selector(fullScreenChangeStarted(_:)), name: name, object: self)
    }
    for name in [NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification] {
      NotificationCenter.default.addObserver(
        self, selector: #selector(fullScreenChangeFinished(_:)), name: name, object: self)
    }
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(desktopLyricsSpaceChanged(_:)),
      name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)

    super.awakeFromNib()
    DispatchQueue.main.async { [weak self] in
      guard let self else {
        return
      }
      self.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)
    }
  }

  private func configureIntegratedTitlebar() {
    title = ""
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    styleMask.insert(.fullSizeContentView)
  }

  deinit {
    for hotKeyRef in functionPlaybackHotKeyRefs {
      UnregisterEventHotKey(hotKeyRef)
    }
    if let functionPlaybackHotKeyHandler = functionPlaybackHotKeyHandler {
      RemoveEventHandler(functionPlaybackHotKeyHandler)
    }
    if let externalOpenObserver = externalOpenObserver {
      NotificationCenter.default.removeObserver(externalOpenObserver)
    }
    for url in securityScopedResourceUrls {
      url.stopAccessingSecurityScopedResource()
    }
  }

  private func installExternalOpenObserver() {
    externalOpenObserver = NotificationCenter.default.addObserver(
      forName: .smPlayerExternalOpenArguments,
      object: nil,
      queue: .main
    ) { [weak self] notification in
      self?.drainExternalOpenArguments()
    }
  }

  private func drainExternalOpenArguments() {
    if !externalOpenChannelReady {
      return
    }
    let arguments = SmPlayerExternalOpenArgumentsStore.shared.takePending()
    if arguments.isEmpty {
      return
    }
    desktopFeatureChannel?.invokeMethod(
      "openExternalArguments",
      arguments: arguments)
  }
  private func installFunctionPlaybackHotKeys() {
    var eventSpec = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard),
      eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, userData in
        guard let event, let userData else {
          return noErr
        }
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
          event,
          EventParamName(kEventParamDirectObject),
          EventParamType(typeEventHotKeyID),
          nil,
          MemoryLayout<EventHotKeyID>.size,
          nil,
          &hotKeyID)
        if status != noErr {
          return status
        }
        let window = Unmanaged<MainFlutterWindow>
          .fromOpaque(userData)
          .takeUnretainedValue()
        switch hotKeyID.id {
        case 1:
          window.sendDesktopCommand("previous")
        case 2:
          window.sendDesktopCommand("play-pause")
        case 3:
          window.sendDesktopCommand("next")
        default:
          break
        }
        return noErr
      },
      1,
      &eventSpec,
      Unmanaged.passUnretained(self).toOpaque(),
      &functionPlaybackHotKeyHandler)

    registerFunctionPlaybackHotKey(keyCode: UInt32(kVK_F7), id: 1)
    registerFunctionPlaybackHotKey(keyCode: UInt32(kVK_F8), id: 2)
    registerFunctionPlaybackHotKey(keyCode: UInt32(kVK_F9), id: 3)
  }

  private func registerFunctionPlaybackHotKey(keyCode: UInt32, id: UInt32) {
    var hotKeyRef: EventHotKeyRef?
    let hotKeyID = EventHotKeyID(signature: Self.functionPlaybackHotKeySignature, id: id)
    let status = RegisterEventHotKey(
      keyCode,
      0,
      hotKeyID,
      GetApplicationEventTarget(),
      0,
      &hotKeyRef)
    if status == noErr, let hotKeyRef {
      functionPlaybackHotKeyRefs.append(hotKeyRef)
    }
  }
  private func sendDesktopCommand(_ command: String) {
    desktopFeatureChannel?.invokeMethod("desktopCommand", arguments: command)
  }

  func sendDockMenuAction(_ entry: [String: Any]) {
    desktopFeatureChannel?.invokeMethod("dockMenuAction", arguments: entry)
  }

  private func handleDesktopFeatureMethodCall(
    _ call: FlutterMethodCall,
    result: @escaping FlutterResult
  ) {
    if call.method == "setWindowControlsLight" {
      guard let light = flutterStringMap(call.arguments)?["light"] as? Bool else {
        result(FlutterError(
          code: "invalid_arguments",
          message: "setWindowControlsLight expects light.",
          details: nil))
        return
      }
      appearance = NSAppearance(named: light ? .darkAqua : .aqua)
      result(nil)
      return
    }
    if call.method == "updateDockMenu" {
      (NSApp.delegate as? AppDelegate)?.updateApplicationMenus(call.arguments as! [String: Any])
      result(nil)
      return
    }
    if call.method == "takeInitialExternalArguments" {
      externalOpenChannelReady = true
      result(SmPlayerExternalOpenArgumentsStore.shared.takePending())
      return
    }
    if call.method == "pickDirectory" {
      pickDirectory(arguments: call.arguments, result: result)
      return
    }
    if call.method == "dismissNativeSplash" {
      dismissNativeSplash()
      result(nil)
      return
    }
    if call.method == "updateDesktopLyricsWindow" {
      guard let state = flutterStringMap(call.arguments) else {
        result(FlutterError(
          code: "invalid_arguments",
          message: "updateDesktopLyricsWindow expects state.",
          details: nil))
        return
      }
      updateDesktopLyricsWindow(state)
      result(nil)
      return
    }
    if call.method == "updateMediaSession" {
      guard let state = flutterStringMap(call.arguments) else {
        result(FlutterError(
          code: "invalid_arguments",
          message: "updateMediaSession expects state.",
          details: nil))
        return
      }
      updateMediaSession(state)
      result(nil)
      return
    }
    if call.method == "showTrackNotification" {
      guard let payload = call.arguments as? [String: Any] else {
        result(FlutterError(
          code: "invalid_arguments",
          message: "showTrackNotification expects payload.",
          details: nil))
        return
      }
      trackNotifications.show(payload, result: result)
      return
    }
    result(FlutterMethodNotImplemented)
  }

  private func flutterStringMap(_ value: Any?) -> [String: Any]? {
    if let map = value as? [String: Any] {
      return map
    }
    guard let map = value as? [AnyHashable: Any] else {
      return nil
    }
    var result: [String: Any] = [:]
    for (key, item) in map {
      guard let key = key as? String else {
        return nil
      }
      result[key] = item
    }
    return result
  }

  private func pickDirectory(arguments: Any?, result: @escaping FlutterResult) {
    let arguments = flutterStringMap(arguments)
    applyPickerLanguage(arguments?["locale"] as? String)
    let panel = NSOpenPanel()
    if let title = arguments?["title"] as? String {
      panel.title = title
    }
    if let buttonLabel = arguments?["buttonLabel"] as? String {
      panel.prompt = buttonLabel
    }
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    panel.canCreateDirectories = false
    panel.showsHiddenFiles = false
    if let defaultPath = arguments?["defaultPath"] as? String, !defaultPath.isEmpty {
      panel.directoryURL = URL(fileURLWithPath: defaultPath)
    } else {
      panel.directoryURL = FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first
    }
    panel.beginSheetModal(for: self) { response in
      guard response == .OK, let url = panel.url else {
        result(nil)
        return
      }
      self.storeSecurityScopedDirectoryAccess(url)
      result(url.path)
    }
  }

  private func applyPickerLanguage(_ locale: String?) {
    guard let languages = Self.appleLanguages(for: locale) else {
      return
    }
    UserDefaults.standard.set(languages, forKey: "AppleLanguages")
    UserDefaults.standard.synchronize()
  }

  private static func appleLanguages(for locale: String?) -> [String]? {
    guard let locale, !locale.isEmpty else {
      return nil
    }
    let normalized = locale.replacingOccurrences(of: "_", with: "-").lowercased()
    if normalized == "system" {
      return nil
    }
    if normalized.hasPrefix("zh") {
      if normalized.contains("hant") ||
          normalized.contains("-tw") ||
          normalized.contains("-hk") ||
          normalized.contains("-mo") {
        return ["zh-Hant", "zh-Hant-HK", "en"]
      }
      return ["zh-Hans", "zh-Hans-CN", "en"]
    }
    if normalized.hasPrefix("pt-br") {
      return ["pt-BR", "pt", "en"]
    }
    if normalized.hasPrefix("en") {
      return ["en"]
    }
    if normalized.hasPrefix("fr") {
      return ["fr", "en"]
    }
    if normalized.hasPrefix("ru") {
      return ["ru", "en"]
    }
    if normalized.hasPrefix("ja") {
      return ["ja", "en"]
    }
    if normalized.hasPrefix("de") {
      return ["de", "en"]
    }
    if normalized.hasPrefix("es") {
      return ["es", "en"]
    }
    if normalized.hasPrefix("it") {
      return ["it", "en"]
    }
    if normalized.hasPrefix("nl") {
      return ["nl", "en"]
    }
    if normalized.hasPrefix("cs") {
      return ["cs", "en"]
    }
    if normalized.hasPrefix("uk") {
      return ["uk", "en"]
    }
    if normalized.hasPrefix("sv") {
      return ["sv", "en"]
    }
    if normalized.hasPrefix("id") {
      return ["id", "en"]
    }
    return [locale, "en"]
  }

  private func storeSecurityScopedDirectoryAccess(_ url: URL) {
    do {
      let bookmarkData = try url.bookmarkData(
        options: [.withSecurityScope],
        includingResourceValuesForKeys: nil,
        relativeTo: nil)
      var bookmarks = UserDefaults.standard.dictionary(
        forKey: "securityScopedDirectoryBookmarks") as? [String: String] ?? [:]
      bookmarks[url.path] = bookmarkData.base64EncodedString()
      UserDefaults.standard.set(bookmarks, forKey: "securityScopedDirectoryBookmarks")
      startSecurityScopedAccess(url)
    } catch {
      NSLog("Simple Melody Player failed to store directory bookmark: \(error)")
    }
  }

  private func restoreSecurityScopedDirectoryAccess() {
    let bookmarks = UserDefaults.standard.dictionary(
      forKey: "securityScopedDirectoryBookmarks") as? [String: String] ?? [:]
    var nextBookmarks: [String: String] = [:]
    for (path, encodedBookmark) in bookmarks {
      guard let bookmarkData = Data(base64Encoded: encodedBookmark) else {
        continue
      }
      do {
        var isStale = false
        let url = try URL(
          resolvingBookmarkData: bookmarkData,
          options: [.withSecurityScope],
          relativeTo: nil,
          bookmarkDataIsStale: &isStale)
        startSecurityScopedAccess(url)
        if isStale {
          let refreshedBookmark = try url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil)
          nextBookmarks[url.path] = refreshedBookmark.base64EncodedString()
        } else {
          nextBookmarks[path] = encodedBookmark
        }
      } catch {
        NSLog("Simple Melody Player failed to restore directory bookmark: \(error)")
      }
    }
    UserDefaults.standard.set(nextBookmarks, forKey: "securityScopedDirectoryBookmarks")
  }

  private func startSecurityScopedAccess(_ url: URL) {
    if securityScopedResourceUrls.contains(url) {
      return
    }
    if url.startAccessingSecurityScopedResource() {
      securityScopedResourceUrls.append(url)
    }
  }

  private func installNativeSplash(on parentView: NSView) {
    let splashView = NativeSplashView(frame: parentView.bounds)
    splashView.autoresizingMask = [.width, .height]
    parentView.addSubview(splashView)
    nativeSplashView = splashView
  }

  private func dismissNativeSplash() {
    guard let splashView = nativeSplashView else {
      return
    }
    nativeSplashView = nil
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.18
      splashView.animator().alphaValue = 0
    } completionHandler: {
      splashView.removeFromSuperview()
    }
  }

  private func updateMediaSession(_ state: [String: Any]) {
    installMediaSessionCommandCenter()
    guard (state["active"] as? Bool) == true else {
      MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
      MPNowPlayingInfoCenter.default().playbackState = .stopped
      return
    }

    let playing = (state["playing"] as? Bool) ?? false
    var info: [String: Any] = [
      MPMediaItemPropertyTitle: (state["title"] as? String) ?? "",
      MPMediaItemPropertyArtist: (state["artist"] as? String) ?? "",
      MPMediaItemPropertyAlbumTitle: (state["album"] as? String) ?? "",
      MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
      MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
      MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
      MPNowPlayingInfoPropertyElapsedPlaybackTime: (state["progressSeconds"] as? Double) ?? 0,
    ]
    let duration = (state["durationSeconds"] as? Double) ?? 0
    if duration > 0 {
      info[MPMediaItemPropertyPlaybackDuration] = duration
    }
    if let artworkPath = state["artworkPath"] as? String,
       !artworkPath.isEmpty,
       let image = NSImage(contentsOfFile: artworkPath) {
      info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(
        boundsSize: image.size
      ) { _ in image }
    }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    MPNowPlayingInfoCenter.default().playbackState = playing ? .playing : .paused
  }

  private func installMediaSessionCommandCenter() {
    if mediaSessionCommandsInstalled {
      return
    }
    mediaSessionCommandsInstalled = true
    let commandCenter = MPRemoteCommandCenter.shared()
    commandCenter.playCommand.isEnabled = true
    commandCenter.playCommand.addTarget { [weak self] _ in
      self?.sendDesktopCommand("play")
      return .success
    }
    commandCenter.pauseCommand.isEnabled = true
    commandCenter.pauseCommand.addTarget { [weak self] _ in
      self?.sendDesktopCommand("pause")
      return .success
    }
    commandCenter.togglePlayPauseCommand.isEnabled = true
    commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
      self?.sendDesktopCommand("play-pause")
      return .success
    }
    commandCenter.stopCommand.isEnabled = true
    commandCenter.stopCommand.addTarget { [weak self] _ in
      self?.sendDesktopCommand("stop")
      return .success
    }
    commandCenter.nextTrackCommand.isEnabled = true
    commandCenter.nextTrackCommand.addTarget { [weak self] _ in
      self?.sendDesktopCommand("next")
      return .success
    }
    commandCenter.previousTrackCommand.isEnabled = true
    commandCenter.previousTrackCommand.addTarget { [weak self] _ in
      self?.sendDesktopCommand("previous")
      return .success
    }
    commandCenter.changePlaybackPositionCommand.isEnabled = true
    commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
      guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
        return .commandFailed
      }
      self?.desktopFeatureChannel?.invokeMethod(
        "desktopCommand",
        arguments: "seek-to:\(positionEvent.positionTime)")
      return .success
    }
  }

  private func updateDesktopLyricsWindow(_ state: [String: Any]) {
    let wasEnabled = latestDesktopLyricsState?["visible"] as? Bool == true
    let enabled = state["visible"] as? Bool == true
    latestDesktopLyricsState = state
    if enabled != wasEnabled {
      refreshDesktopLyricsVisibility()
    } else if enabled, desktopLyricsPanel?.isVisible == true {
      desktopLyricsView?.apply(state: state)
    }
  }

  @objc private func fullScreenChangeStarted(_ notification: Notification) {
    changingFullScreenSpace = true
    if notification.name == NSWindow.willEnterFullScreenNotification {
      // Hide the title bar before AppKit detaches it into the full-screen overlay.
      setNativeTitlebarHidden(true)
    }
  }

  private func setNativeTitlebarHidden(_ hidden: Bool) {
    // Use the same title bar container as window_manager's frameless mode.
    let titlebar = standardWindowButton(.closeButton)?.superview?.superview
    titlebar?.isHidden = hidden
    titlebar?.alphaValue = hidden ? 0 : 1
    for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
      standardWindowButton(kind)?.isHidden = hidden
    }
  }

  @objc private func fullScreenChangeFinished(_ notification: Notification) {
    // Flutter draws the controls in content coordinates, outside AppKit's sliding title bar.
    setNativeTitlebarHidden(notification.name == NSWindow.didEnterFullScreenNotification)
    changingFullScreenSpace = false
    refreshDesktopLyricsVisibility()
  }

  @objc private func desktopLyricsSpaceChanged(_ notification: Notification) {
    refreshDesktopLyricsVisibility()
  }

  private func refreshDesktopLyricsVisibility() {
    guard let state = latestDesktopLyricsState, state["visible"] as? Bool == true else {
      if desktopLyricsPanel?.isVisible == true {
        hideDesktopLyricsPanel()
      }
      return
    }

    // An ordered panel stays in its desktop Space while the player is full screen.
    guard desktopLyricsPanel?.isVisible != true, !changingFullScreenSpace else { return }
    let playerIsFullScreen = styleMask.contains(.fullScreen)
    guard playerIsFullScreen ? !isOnActiveSpace : isOnActiveSpace else { return }
    let panel = ensureDesktopLyricsPanel(bounds: state["bounds"] as? String)
    desktopLyricsView?.apply(state: state)
    panel.orderFront(nil)
    desktopLyricsView?.refreshMouseInteraction()
  }

  private func ensureDesktopLyricsPanel(bounds rawBounds: String?) -> NSPanel {
    let frame = resolveDesktopLyricsFrame(rawBounds)
    if let panel = desktopLyricsPanel {
      if !desktopLyricsFrameIsVisibleOnTargetScreen(panel.frame) {
        panel.setFrame(frame, display: true)
        sendDesktopLyricsBounds()
      }
      return panel
    }

    let panel = NSPanel(
      contentRect: frame,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false)
    configureDesktopLyricsPanel(panel)
    let lyricsView = DesktopLyricsNativeView(frame: NSRect(origin: .zero, size: frame.size))
    lyricsView.onCommand = { [weak self] command in
      self?.sendDesktopCommand(command)
    }
    lyricsView.autoresizingMask = [.width, .height]
    panel.contentView = lyricsView
    desktopLyricsPanel = panel
    desktopLyricsView = lyricsView
    sendDesktopLyricsBounds()
    return panel
  }

  private func configureDesktopLyricsPanel(_ panel: NSPanel) {
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = .floating
    panel.collectionBehavior = [.managed, .fullScreenNone]
    panel.hidesOnDeactivate = false
    panel.isMovableByWindowBackground = false
    panel.acceptsMouseMovedEvents = true
    panel.delegate = self
  }

  private func hideDesktopLyricsPanel() {
    guard let panel = desktopLyricsPanel else {
      return
    }
    desktopLyricsView?.resetMouseInteraction()
    panel.ignoresMouseEvents = true
    panel.orderOut(nil)
  }

  func windowDidMove(_ notification: Notification) {
    if notification.object as? NSWindow === desktopLyricsPanel {
      sendDesktopLyricsBounds()
      return
    }
    if notification.object as? NSWindow === self {
      repositionDesktopLyricsPanelIfNeeded()
    }
  }

  private func sendDesktopLyricsBounds() {
    guard let panel = desktopLyricsPanel else {
      return
    }
    let frame = panel.frame
    let bounds = [
      "x": frame.origin.x,
      "y": frame.origin.y,
      "width": frame.size.width,
      "height": frame.size.height,
    ]
    if let data = try? JSONSerialization.data(withJSONObject: bounds),
       let value = String(data: data, encoding: .utf8) {
      desktopFeatureChannel?.invokeMethod("desktopLyricsBoundsChanged", arguments: value)
    }
  }

  private func repositionDesktopLyricsPanelIfNeeded() {
    guard let panel = desktopLyricsPanel,
          !desktopLyricsFrameIsVisibleOnTargetScreen(panel.frame) else {
      return
    }
    panel.setFrame(resolveDesktopLyricsFrame(nil), display: true)
    sendDesktopLyricsBounds()
    desktopLyricsView?.refreshMouseInteraction()
  }

  private func resolveDesktopLyricsFrame(_ rawBounds: String?) -> NSRect {
    let targetVisibleFrame =
      desktopLyricsTargetScreen()?.visibleFrame ??
      NSScreen.main?.visibleFrame ??
      NSScreen.screens[0].visibleFrame
    return DesktopLyricsWindowGeometry.resolveFrame(
      rawBounds: rawBounds,
      targetVisibleFrame: targetVisibleFrame,
      screenVisibleFrames: desktopLyricsVisibleFrames())
  }

  private func desktopLyricsTargetScreen() -> NSScreen? {
    return screen ?? NSScreen.main ?? NSScreen.screens.first
  }

  private func desktopLyricsFrameIsVisibleOnTargetScreen(_ frame: NSRect) -> Bool {
    let targetVisibleFrame =
      desktopLyricsTargetScreen()?.visibleFrame ??
      NSScreen.screens[0].visibleFrame
    return DesktopLyricsWindowGeometry.frameIsVisible(
      frame,
      screenVisibleFrames: [targetVisibleFrame])
  }

  private func desktopLyricsVisibleFrames() -> [NSRect] {
    return NSScreen.screens.map { $0.visibleFrame }
  }
}
