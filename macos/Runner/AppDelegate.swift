import Cocoa
import FlutterMacOS

extension Notification.Name {
  static let smPlayerExternalOpenArguments = Notification.Name(
    "smplayer.externalOpenArguments")
}

final class SmPlayerExternalOpenArgumentsStore {
  static let shared = SmPlayerExternalOpenArgumentsStore()

  private var pendingArguments: [String] = []

  private init() {}

  func enqueue(_ arguments: [String]) {
    pendingArguments.append(contentsOf: arguments)
  }

  func takePending() -> [String] {
    let arguments = pendingArguments
    pendingArguments.removeAll()
    return arguments
  }
}

final class SmPlayerExternalFileAccessStore {
  static let shared = SmPlayerExternalFileAccessStore()

  private let bookmarkDefaultsKey = "securityScopedExternalFileBookmarks"
  private var securityScopedFileUrls: [URL] = []

  private init() {}

  func storeAccess(for url: URL) {
    do {
      let bookmarkData = try url.bookmarkData(
        options: [.withSecurityScope],
        includingResourceValuesForKeys: nil,
        relativeTo: nil)
      var bookmarks = UserDefaults.standard.dictionary(
        forKey: bookmarkDefaultsKey) as? [String: String] ?? [:]
      bookmarks[url.path] = bookmarkData.base64EncodedString()
      UserDefaults.standard.set(bookmarks, forKey: bookmarkDefaultsKey)
      startAccessing(url)
    } catch {
      NSLog("Simple Melody Player failed to store external file bookmark: \(error)")
    }
  }

  func restoreAccess() {
    let bookmarks = UserDefaults.standard.dictionary(
      forKey: bookmarkDefaultsKey) as? [String: String] ?? [:]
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
        startAccessing(url)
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
        NSLog("Simple Melody Player failed to restore external file bookmark: \(error)")
      }
    }
    UserDefaults.standard.set(nextBookmarks, forKey: bookmarkDefaultsKey)
  }

  func stopAccessingAll() {
    for url in securityScopedFileUrls {
      url.stopAccessingSecurityScopedResource()
    }
    securityScopedFileUrls.removeAll()
  }

  private func startAccessing(_ url: URL) {
    if securityScopedFileUrls.contains(url) {
      return
    }
    if url.startAccessingSecurityScopedResource() {
      securityScopedFileUrls.append(url)
    }
  }
}

class AppDelegate: FlutterAppDelegate {
  private var dockMenu: NSMenu?

  @IBOutlet private weak var settingsMenuItem: NSMenuItem!

  func updateApplicationMenus(_ payload: [String: Any]) {
    let items = payload["items"] as! [[String: Any]]
    dockMenu = makeDockMenu(items)
    if let settings = items.first(where: { $0["command"] as? String == "openSettings" }) {
      configureMenuAction(settingsMenuItem, settings)
    }
  }

  private func configureMenuAction(_ item: NSMenuItem, _ entry: [String: Any]) {
    item.title = entry["label"] as! String
    item.target = self
    item.action = #selector(handleDockMenuAction(_:))
    item.representedObject = entry
  }

  override func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
    dockMenu
  }

  private func makeDockMenu(_ items: [[String: Any]]) -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    for entry in items {
      if entry["separator"] as? Bool == true {
        menu.addItem(.separator())
        continue
      }
      guard let label = entry["label"] as? String else { continue }
      let item = NSMenuItem(title: label, action: nil, keyEquivalent: "")
      if let children = entry["children"] as? [[String: Any]] {
        item.submenu = makeDockMenu(children)
        item.submenu?.title = label
      } else {
        configureMenuAction(item, entry)
      }
      menu.addItem(item)
    }
    return menu
  }

  @objc private func handleDockMenuAction(_ item: NSMenuItem) {
    guard let entry = item.representedObject as? [String: Any] else { return }
    (mainFlutterWindow as? MainFlutterWindow)?.sendDockMenuAction(entry)
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func application(_ sender: NSApplication, openFiles filenames: [String]) {
    for filename in filenames {
      SmPlayerExternalFileAccessStore.shared.storeAccess(
        for: URL(fileURLWithPath: filename))
    }
    SmPlayerExternalOpenArgumentsStore.shared.enqueue(filenames)
    NotificationCenter.default.post(
      name: .smPlayerExternalOpenArguments,
      object: nil)
    sender.reply(toOpenOrPrint: .success)
  }

  override func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls where url.isFileURL {
      SmPlayerExternalFileAccessStore.shared.storeAccess(for: url)
    }
    let arguments = urls.map { url in
      url.isFileURL ? url.path : url.absoluteString
    }
    SmPlayerExternalOpenArgumentsStore.shared.enqueue(arguments)
    NotificationCenter.default.post(
      name: .smPlayerExternalOpenArguments,
      object: nil)
  }

  override func applicationWillTerminate(_ notification: Notification) {
    SmPlayerExternalFileAccessStore.shared.stopAccessingAll()
  }
}

final class SmPlayerMacControls {
  private var popupMenuChannel: FlutterMethodChannel?
  private var miniToolbarMonitor: Any?
  private var miniToolbarVisible = false
  private var miniToolbarObservers: [NSObjectProtocol] = []
  private var miniTitlebarObservers: [(view: NSView, observer: NSObjectProtocol, postsFrameChanges: Bool)] = []
  private var miniTrafficLights: [(button: NSButton, origin: NSPoint)] = []
  private let trafficLightKinds: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]

  func register(with controller: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "smplayer_flutter/macos_popup_menu",
      binaryMessenger: controller.engine.binaryMessenger)
    popupMenuChannel = channel
    channel.setMethodCallHandler { [weak self, weak controller] call, result in
      if call.method == "attachMiniToolbar" {
        let dimensions = call.arguments as! [String: Double]
        result(self!.attachMiniToolbar(
          to: controller!, width: dimensions["width"]!,
          height: dimensions["height"]!, right: dimensions["right"]!))
        return
      }
      if call.method == "setMiniToolbarVisible" {
        self?.miniToolbarVisible = call.arguments as! Bool
        result(nil)
        return
      }
      if call.method == "detachMiniToolbar" {
        self?.detachMiniToolbar()
        result(nil)
        return
      }
      guard call.method == "show" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let args = call.arguments as? [String: Any],
        let entries = args["items"] as? [[String: Any]],
        let x = args["x"] as? Double, let y = args["y"] as? Double
      else {
        result(FlutterError(code: "invalid_popup", message: nil, details: nil))
        return
      }

      DispatchQueue.main.async { [weak controller] in
        guard let view = controller?.view, let window = view.window else {
          result(nil)
          return
        }
        let selection = SmPlayerPopupMenu()
        let menu = selection.build(entries)
        let anchor = NSPoint(x: x, y: view.isFlipped ? y : view.bounds.maxY - y)
        let screenPoint = window.convertPoint(toScreen: view.convert(anchor, to: nil))
        let menuSize = menu.size
        let origin = NSPoint(x: screenPoint.x - menuSize.width, y: screenPoint.y + menuSize.height)
        menu.popUp(positioning: nil, at: origin, in: nil)
        result(selection.selectedAction)
      }
    }
  }

  private func attachMiniToolbar(
    to controller: FlutterViewController, width: Double, height: Double, right: Double
  ) -> Double {
    detachMiniToolbar()
    let view = controller.view
    let window = view.window!
    let centerFromTop = 26.0
    let notifications = NotificationCenter.default
    for name in [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification,
                 NSWindow.didResignKeyNotification, NSWindow.didExitFullScreenNotification] {
      miniToolbarObservers.append(notifications.addObserver(
        forName: name, object: window, queue: .main
      ) { [weak self, weak view] _ in
        self?.scheduleTrafficLightsLayout(in: view, centerFromTop: centerFromTop)
      })
    }
    positionMiniTrafficLights(in: view, centerFromTop: centerFromTop)
    var trackingClick = false
    miniToolbarMonitor = NSEvent.addLocalMonitorForEvents(
      matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
    ) { [weak self, weak controller] event in
      guard let self, let controller, event.window === controller.view.window else { return event }
      let view = controller.view
      if event.type == .leftMouseDown {
        let location = view.convert(event.locationInWindow, from: nil)
        let top = max(0, centerFromTop - height / 2)
        let rect = NSRect(
          x: view.bounds.maxX - right - width,
          y: view.isFlipped ? top : view.bounds.maxY - top - height,
          width: width, height: height)
        trackingClick = miniToolbarVisible && rect.contains(location)
      }
      guard trackingClick else { return event }
      switch event.type {
      case .leftMouseDown:
        if let window = event.window, !window.isKeyWindow {
          window.makeKey()
        }
        controller.mouseDown(with: event)
      case .leftMouseDragged:
        controller.mouseDragged(with: event)
      case .leftMouseUp:
        trackingClick = false
        controller.mouseUp(with: event)
      default:
        break
      }
      return nil
    }
    return centerFromTop
  }

  private func scheduleTrafficLightsLayout(in view: NSView?, centerFromTop: Double) {
    DispatchQueue.main.async { [weak self, weak view] in
      guard let self, let view, !miniToolbarObservers.isEmpty else { return }
      positionMiniTrafficLights(in: view, centerFromTop: centerFromTop)
    }
  }

  private func positionMiniTrafficLights(in view: NSView, centerFromTop: Double) {
    guard let window = view.window else { return }
    let y = view.isFlipped ? centerFromTop : view.bounds.maxY - centerFromTop
    let windowAnchor = view.convert(NSPoint(x: 0, y: y), to: nil)
    for kind in trafficLightKinds {
      guard let button = window.standardWindowButton(kind), let parent = button.superview else {
        continue
      }
      if !miniTrafficLights.contains(where: { $0.button === button }) {
        miniTrafficLights.append((button, button.frame.origin))
        for observedView in [button, parent] where !miniTitlebarObservers.contains(
          where: { $0.view === observedView }
        ) {
          let postsFrameChanges = observedView.postsFrameChangedNotifications
          observedView.postsFrameChangedNotifications = true
          let observer = NotificationCenter.default.addObserver(
            forName: NSView.frameDidChangeNotification, object: observedView, queue: .main
          ) { [weak self, weak view] _ in
            self?.scheduleTrafficLightsLayout(in: view, centerFromTop: centerFromTop)
          }
          miniTitlebarObservers.append((observedView, observer, postsFrameChanges))
        }
      }
      let center = parent.convert(windowAnchor, from: nil)
      let position = NSPoint(x: button.frame.minX, y: center.y - button.frame.height / 2)
      if button.frame.origin != position {
        button.setFrameOrigin(position)
      }
    }
  }

  private func detachMiniToolbar() {
    miniToolbarVisible = false
    let notifications = NotificationCenter.default
    for observer in miniToolbarObservers {
      notifications.removeObserver(observer)
    }
    miniToolbarObservers.removeAll()
    for (view, observer, postsFrameChanges) in miniTitlebarObservers {
      notifications.removeObserver(observer)
      view.postsFrameChangedNotifications = postsFrameChanges
    }
    miniTitlebarObservers.removeAll()
    for (button, origin) in miniTrafficLights {
      button.setFrameOrigin(origin)
    }
    miniTrafficLights.removeAll()
    if let miniToolbarMonitor {
      NSEvent.removeMonitor(miniToolbarMonitor)
      self.miniToolbarMonitor = nil
    }
  }
}

private final class SmPlayerPopupMenu: NSObject {
  private(set) var selectedAction: Int?

  func build(_ entries: [[String: Any]]) -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    for entry in entries {
      if entry["separator"] as? Bool == true {
        menu.addItem(.separator())
        continue
      }
      let title = entry["title"] as! String
      let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      item.isEnabled = entry["enabled"] as! Bool
      item.state = entry["checked"] as! Bool ? .on : .off
      if let children = entry["children"] as? [[String: Any]] {
        item.submenu = build(children)
        item.submenu?.title = title
      } else {
        item.target = self
        item.action = #selector(selectAction(_:))
        item.tag = entry["action"] as! Int
      }
      menu.addItem(item)
    }
    return menu
  }

  @objc private func selectAction(_ item: NSMenuItem) {
    selectedAction = item.tag
  }
}
