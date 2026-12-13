import Cocoa
import FlutterMacOS

// Keep the responder-chain editing and window shortcuts available to text fields
// and native panels even though these two menus are hidden from the menu bar.
final class MusicMainMenu: NSMenu {
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
    if modifiers.isEmpty && event.charactersIgnoringModifiers == " " { return false }
    if super.performKeyEquivalent(with: event) { return true }
    for item in items where item.isHidden {
      if item.submenu?.performKeyEquivalent(with: event) == true { return true }
    }
    return false
  }
}

final class MacMusicMenus: NSObject, NSMenuDelegate {
  private let channel: FlutterMethodChannel
  private var roots: [String: NSMenuItem] = [:]
  private let paths = NSMapTable<NSMenu, NSString>.weakToStrongObjects()
  private let openMenus = NSHashTable<NSMenu>.weakObjects()
  private var loadingTitle = ""
  private var emptyTitle = ""
  private var fullscreen: NSMenuItem!
  private var fullscreenTitles = (enter: "", exit: "")
  private var helpItems: [String: NSMenuItem] = [:]
  private var volumeItems: [NSMenuItem] = []
  private let shortcuts: [(path: String, key: String, modifiers: NSEvent.ModifierFlags)] = [
    ("playback/toggle", " ", []),
    ("playback/stop", ".", .command),
    ("playback/next", String(UnicodeScalar(NSRightArrowFunctionKey)!), .command),
    ("playback/previous", String(UnicodeScalar(NSLeftArrowFunctionKey)!), .command),
    ("playback/quick-play", " ", .option),
    ("playback/current", "l", .command),
    ("playback/back", "[", .command),
    ("display/display-options", "j", .command),
    ("display/search", "f", [.command, .option]),
    ("display/%2Fnow-playing", "u", [.command, .option]),
    ("display/desktopLyrics", "u", [.command, .control]),
  ]

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "smplayer_flutter/main_menu", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "configure" {
        self?.configure(call.arguments as! [String: String])
        result(nil)
      } else if call.method == "setVolumeAvailability" {
        let availability = call.arguments as! [String: Bool]
        self?.setVolumeAvailability(up: availability["up"]!, down: availability["down"]!)
        result(nil)
      } else if call.method == "share", let window = NSApp.mainWindow,
                let view = window.contentView {
        let url = URL(fileURLWithPath: call.arguments as! String)
        let picker = NSSharingServicePicker(items: [url])
        let anchor = NSRect(x: view.bounds.midX, y: view.bounds.maxY - 35, width: 1, height: 1)
        picker.show(relativeTo: anchor, of: view, preferredEdge: .minY)
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func configure(_ labels: [String: String]) {
    loadingTitle = labels["loading"]!
    emptyTitle = labels["empty"]!
    fullscreenTitles = (labels["enterFullScreen"]!, labels["exitFullScreen"]!)
    let bar = NSApp.mainMenu!
    let help = bar.item(withTag: 7204)!
    help.title = labels["help"]!
    help.submenu!.title = help.title
    if roots.isEmpty {
      let menu = help.submenu!
      let feedback = NSMenuItem()
      helpItems["feedback"] = feedback
      feedback.submenu = NSMenu()
      menu.addItem(helpCommand("releaseNotes"))
      menu.addItem(.separator())
      menu.addItem(feedback)
      feedback.submenu!.addItem(helpCommand("viaEmail"))
      feedback.submenu!.addItem(helpCommand("viaWebBrowser"))
      menu.addItem(helpCommand("systemLog"))
      menu.addItem(.separator())
      menu.addItem(helpCommand("privacyPolicy"))
      let display = bar.item(withTag: 7202)!
      fullscreen = display.submenu!.item(withTag: 7203)!
      fullscreen.menu?.removeItem(fullscreen)
      let playback = bar.item(withTag: 7201)!
      roots = ["display": display, "playback": playback]
      let settings = NSMenuItem()
      bar.insertItem(settings, at: bar.index(of: display) + 1)
      roots["settings"] = settings
      volumeItems = [
        volumeItem("volumeUp", key: NSUpArrowFunctionKey),
        volumeItem("volumeMax", key: NSUpArrowFunctionKey, alternate: true),
        volumeItem("volumeDown", key: NSDownArrowFunctionKey),
        volumeItem("volumeMin", key: NSDownArrowFunctionKey, alternate: true),
      ]
      let index = bar.index(of: playback)
      for key in ["library", "recent", "song"].reversed() {
        let item = NSMenuItem()
        bar.insertItem(item, at: index)
        roots[key] = item
      }
    }
    for (key, item) in helpItems {
      item.title = labels[key]!
      item.submenu?.title = item.title
    }
    for item in volumeItems {
      let command = item.representedObject as! String
      item.title = labels[command]!
    }
    for (path, item) in roots {
      let title = labels[path]!
      item.title = title
      let menu = lazyMenu(title, path)
      for shortcut in shortcuts where shortcut.path.hasPrefix(path + "/") {
        let command = menu.addItem(
          withTitle: labels[shortcut.path]!, action: nil, keyEquivalent: "")
        installShortcut(command, path: shortcut.path)
      }
      if path == "display" {
        fullscreen.menu?.removeItem(fullscreen)
        updateFullscreenTitle()
        menu.addItem(fullscreen)
      } else if path == "playback" {
        addVolumeItems(to: menu)
      }
      item.submenu = menu
    }
  }

  private func updateFullscreenTitle() {
    let isFullscreen = NSApp.mainWindow?.styleMask.contains(.fullScreen) == true
    fullscreen.title = isFullscreen ? fullscreenTitles.exit : fullscreenTitles.enter
  }

  private func installShortcut(_ item: NSMenuItem, path: String) {
    guard let shortcut = shortcuts.first(where: { $0.path == path }) else { return }
    item.keyEquivalent = shortcut.key
    item.keyEquivalentModifierMask = shortcut.modifiers
    item.action = #selector(activateShortcut(_:))
    item.target = self
    item.representedObject = path
  }

  @objc private func activateShortcut(_ item: NSMenuItem) {
    channel.invokeMethod("activateShortcut", arguments: item.representedObject)
  }

  private func volumeItem(_ command: String, key: Int, alternate: Bool = false) -> NSMenuItem {
    let item = NSMenuItem(
      title: "", action: #selector(activateVolume(_:)),
      keyEquivalent: String(UnicodeScalar(key)!))
    item.target = self
    item.representedObject = command
    item.keyEquivalentModifierMask = alternate ? [.command, .shift] : .command
    item.isAlternate = alternate
    return item
  }

  private func addVolumeItems(to menu: NSMenu) {
    for item in volumeItems {
      item.menu?.removeItem(item)
      menu.addItem(item)
    }
  }

  private func setVolumeAvailability(up: Bool, down: Bool) {
    for (index, item) in volumeItems.enumerated() {
      item.isEnabled = index < 2 ? up : down
    }
  }

  private func helpCommand(_ key: String) -> NSMenuItem {
    let item = NSMenuItem(title: "", action: #selector(openHelpItem(_:)), keyEquivalent: "")
    item.target = self
    item.representedObject = key
    helpItems[key] = item
    return item
  }

  @objc private func openHelpItem(_ item: NSMenuItem) {
    channel.invokeMethod("openHelpItem", arguments: item.representedObject)
  }

  @objc private func activateVolume(_ item: NSMenuItem) {
    channel.invokeMethod("activateVolume", arguments: item.representedObject)
  }

  private func lazyMenu(_ title: String, _ path: String) -> NSMenu {
    let menu = NSMenu(title: title)
    menu.autoenablesItems = false
    menu.delegate = self
    paths.setObject(path as NSString, forKey: menu)
    menu.addItem(withTitle: loadingTitle, action: nil, keyEquivalent: "").isEnabled = false
    return menu
  }

  func menuWillOpen(_ menu: NSMenu) {
    openMenus.add(menu)
    let path = paths.object(forKey: menu)! as String
    if path == "display" { updateFullscreenTitle() }
    channel.invokeMethod("load", arguments: path) { [weak self, weak menu] response in
      guard let self, let menu, let entries = response as? [[String: Any]] else { return }
      menu.removeAllItems()
      self.populate(menu, entries, tracking: self.openMenus.contains(menu))
      if path == "display" {
        menu.addItem(.separator())
        self.fullscreen.menu?.removeItem(self.fullscreen)
        self.updateFullscreenTitle()
        menu.addItem(self.fullscreen)
      }
      if menu.items.isEmpty {
        menu.addItem(withTitle: self.emptyTitle, action: nil, keyEquivalent: "").isEnabled = false
      }
    }
  }

  func menuDidClose(_ menu: NSMenu) {
    openMenus.remove(menu)
    // Shortcut actions check the current playback and navigation state in Dart.
    for item in menu.items where item.action == #selector(activateShortcut(_:)) {
      item.isEnabled = true
    }
  }

  private func populate(_ menu: NSMenu, _ entries: [[String: Any]], tracking: Bool) {
    for entry in entries {
      if entry["separator"] as? Bool == true {
        menu.addItem(.separator())
        continue
      }
      let title = entry["label"] as! String
      let path = entry["path"] as! String
      let item = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
      item.isEnabled = entry["enabled"] as! Bool
      item.state = entry["checked"] as! Bool ? .on : .off
      if entry["lazy"] as? Bool == true {
        item.submenu = lazyMenu(title, path)
      } else if let children = entry["children"] as? [[String: Any]] {
        let submenu = NSMenu(title: title)
        submenu.autoenablesItems = false
        populate(submenu, children, tracking: tracking)
        item.submenu = submenu
      } else {
        item.target = self
        item.action = #selector(activate(_:))
        item.representedObject = path
        installShortcut(item, path: path)
        if !tracking && item.action == #selector(activateShortcut(_:)) {
          item.isEnabled = true
        }
        if path == "playback/mute" {
          addVolumeItems(to: menu)
        }
      }
    }
  }

  @objc private func activate(_ item: NSMenuItem) {
    channel.invokeMethod("activate", arguments: item.representedObject)
  }
}
