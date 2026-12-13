import AVFoundation
import CarPlay
import Flutter
import MediaPlayer

final class CarAudio {
  private let channel: FlutterMethodChannel
  private var ready = false
  weak var scene: CarPlaySceneDelegate?
  private var artworkPath = ""
  private var artwork: MPMediaItemArtwork?
  private(set) var songID: Int?
  private(set) var queueIndex: Int?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "smplayer_flutter/car_audio", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      switch call.method {
      case "ready":
        self.ready = true
        self.refresh()
      case "sourceChanged":
        self.scene?.closePlaylist()
      case "changed":
        self.refresh()
      case "state":
        self.update(call.arguments as! [String: Any])
      case "dispose":
        self.ready = false
        self.update([:])
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      result(nil)
    }
    do {
      try AVAudioSession.sharedInstance().setCategory(.playback)
    } catch {
      NSLog("Audio session configuration failed: %@", error.localizedDescription)
    }
    let commands = MPRemoteCommandCenter.shared()
    bind(commands.playCommand, "play")
    bind(commands.pauseCommand, "pause")
    bind(commands.togglePlayPauseCommand, "toggle")
    bind(commands.previousTrackCommand, "previous")
    bind(commands.nextTrackCommand, "next")
    bind(commands.changePlaybackPositionCommand, "seek")
  }

  private func bind(_ command: MPRemoteCommand, _ method: String) {
    command.isEnabled = true
    command.addTarget { [weak self] event in
      let seconds = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime
      DispatchQueue.main.async { self?.channel.invokeMethod(method, arguments: seconds) }
      return .success
    }
  }

  func refresh() {
    if ready { scene?.reload() }
  }

  func request(_ method: String, _ args: [String: Any], completion: @escaping FlutterResult) {
    channel.invokeMethod(method, arguments: args, result: completion)
  }

  private func update(_ state: [String: Any]) {
    let id = state["id"] as? Int
    let index = state["index"] as? Int
    if id != songID || index != queueIndex {
      songID = id
      queueIndex = index
      scene?.markPlaying()
    }
    let center = MPNowPlayingInfoCenter.default()
    guard id != nil else {
      artworkPath = ""
      artwork = nil
      center.nowPlayingInfo = nil
      return
    }
    let path = state["artwork"] as! String
    if path != artworkPath {
      artworkPath = path
      artwork = nil
      if !path.isEmpty {
        DispatchQueue.global(qos: .utility).async { [weak self] in
          guard let image = UIImage(contentsOfFile: path) else { return }
          DispatchQueue.main.async { [weak self] in
            guard let self, self.artworkPath == path else { return }
            self.artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            center.nowPlayingInfo?[MPMediaItemPropertyArtwork] = self.artwork
          }
        }
      }
    }
    var info: [String: Any] = [:]
    info[MPMediaItemPropertyTitle] = state["title"]
    info[MPMediaItemPropertyArtist] = state["artist"]
    info[MPMediaItemPropertyAlbumTitle] = state["album"]
    info[MPMediaItemPropertyPlaybackDuration] = state["duration"]
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = state["position"]
    info[MPNowPlayingInfoPropertyPlaybackRate] = state["rate"]
    info[MPMediaItemPropertyArtwork] = artwork
    center.nowPlayingInfo = info
  }
}

final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
  private var controller: CPInterfaceController?
  private let queue = CPListTemplate(title: nil, sections: [])
  private let playlists = CPListTemplate(title: nil, sections: [])
  private var detail: CPListTemplate?
  private var generation = 0
  private var rows: [(CPListItem, Int, Int)] = []
  private var audio: CarAudio { (UIApplication.shared.delegate as! AppDelegate).carAudio }
  private var limit: Int { min(200, CPListTemplate.maximumItemCount) }

  func templateApplicationScene(_ scene: CPTemplateApplicationScene,
                                didConnect interfaceController: CPInterfaceController) {
    controller = interfaceController
    audio.scene = self
    queue.tabImage = UIImage(systemName: "music.note.list")
    playlists.tabImage = UIImage(systemName: "rectangle.stack")
    queue.tabTitle = NSLocalizedString("Queue", comment: "")
    playlists.tabTitle = NSLocalizedString("Playlists", comment: "")
    if #available(iOS 18.4, *) { queue.showsSpinnerWhileEmpty = true }
    if #available(iOS 18.4, *) { playlists.showsSpinnerWhileEmpty = true }
    let tabs = CPTabBarTemplate(templates: [queue, playlists])
    interfaceController.setRootTemplate(tabs, animated: false, completion: nil)
    audio.refresh()
  }

  func templateApplicationScene(_ scene: CPTemplateApplicationScene,
                                didDisconnectInterfaceController interfaceController: CPInterfaceController) {
    generation += 1
    if audio.scene === self { audio.scene = nil }
    controller = nil
    detail = nil
    rows.removeAll()
  }

  func reload() {
    generation += 1
    let revision = generation
    audio.request("browse", ["limit": limit]) { [weak self] result in
      guard let self, self.generation == revision else { return }
      if #available(iOS 18.4, *) { self.queue.showsSpinnerWhileEmpty = false }
      if #available(iOS 18.4, *) { self.playlists.showsSpinnerWhileEmpty = false }
      guard let data = result as? [String: Any] else { return }
      self.queue.tabTitle = data["queueTitle"] as? String
      self.playlists.tabTitle = data["listsTitle"] as? String
      self.queue.emptyViewTitleVariants = [data["emptyQueue"] as! String]
      self.playlists.emptyViewTitleVariants = [data["empty"] as! String]
      self.rows.removeAll()
      self.setSongs(data["songs"] as! [[String: Any]], in: self.queue)
      let empty = data["empty"] as! String
      let items = (data["lists"] as! [[String: Any]]).map { list in
        let item = CPListItem(text: list["name"] as? String, detailText: nil)
        item.accessoryType = .disclosureIndicator
        item.handler = { [weak self] _, done in
          self?.open(list, empty: empty)
          done()
        }
        return item
      }
      self.playlists.updateSections(items.isEmpty ? [] : [CPListSection(items: items)])
    }
  }

  func closePlaylist() {
    if let detail, controller?.topTemplate === detail {
      controller?.popTemplate(animated: true, completion: nil)
    }
    detail = nil
  }

  private func open(_ list: [String: Any], empty: String) {
    let page = CPListTemplate(title: list["name"] as? String, sections: [])
    detail = page
    if #available(iOS 18.4, *) { page.showsSpinnerWhileEmpty = true }
    page.emptyViewTitleVariants = [empty]
    controller?.pushTemplate(page, animated: true, completion: nil)
    var args = list
    args["limit"] = limit
    audio.request("playlist", args) { [weak self, weak page] result in
      guard let self, let page, self.detail === page else { return }
      if #available(iOS 18.4, *) { page.showsSpinnerWhileEmpty = false }
      if let songs = result as? [[String: Any]] { self.setSongs(songs, in: page) }
    }
  }

  private func setSongs(_ songs: [[String: Any]], in page: CPListTemplate) {
    let items = songs.map { song in
      let item = CPListItem(text: song["title"] as? String, detailText: song["artist"] as? String)
      if page === queue { rows.append((item, song["id"] as! Int, song["index"] as! Int)) }
      item.handler = { [weak self] _, done in
        guard let self else { done(); return }
        self.audio.request("select", song) { [weak self] result in
          done()
          guard result as? Bool == true, let controller = self?.controller,
                controller.topTemplate !== CPNowPlayingTemplate.shared else { return }
          controller.pushTemplate(CPNowPlayingTemplate.shared, animated: true, completion: nil)
        }
      }
      return item
    }
    page.updateSections(items.isEmpty ? [] : [CPListSection(items: items)])
    markPlaying()
  }

  func markPlaying() {
    for (item, id, index) in rows {
      item.isPlaying = id == audio.songID && (audio.queueIndex == nil || index == audio.queueIndex)
    }
  }
}
