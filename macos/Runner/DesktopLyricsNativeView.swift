import AppKit

final class DesktopLyricsNativeView: NSView {
  private let glassView: NSView = {
    if #available(macOS 26.0, *) {
      let glass = NSGlassEffectView()
      glass.style = .clear
      glass.cornerRadius = 18
      return glass
    }
    let glass = NSVisualEffectView()
    glass.blendingMode = .behindWindow
    glass.state = .active
    glass.material = .hudWindow
    glass.wantsLayer = true
    glass.layer?.cornerRadius = 8
    glass.layer?.masksToBounds = true
    return glass
  }()
  private let drawingView = DesktopLyricsDrawingView()
  private var state = [String: Any]()
  private var isPanelVisible = false
  private var hoveredButtonCommand: String?
  private var trackingArea: NSTrackingArea?
  private var lyricsTextStartedAt = Date()
  private var lyricsScrollPausedAt: Date?
  private var previousLyricsText = ""
  private var lineTransition = DesktopLyricsLineTransition()
  private var scrollTimer: Timer?
  private var globalMouseMonitor: Any?
  private var localMouseMonitor: Any?
  var onCommand: ((String) -> Void)?

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    configureView()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    configureView()
  }

  deinit {
    scrollTimer?.invalidate()
    if let globalMouseMonitor {
      NSEvent.removeMonitor(globalMouseMonitor)
    }
    if let localMouseMonitor {
      NSEvent.removeMonitor(localMouseMonitor)
    }
  }

  override var isOpaque: Bool {
    return false
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    return bounds.contains(point) ? self : nil
  }

  override func updateTrackingAreas() {
    if let trackingArea {
      removeTrackingArea(trackingArea)
    }
    let options: NSTrackingArea.Options = [
      .activeAlways,
      .inVisibleRect,
      .mouseEnteredAndExited,
      .mouseMoved,
    ]
    let nextArea = NSTrackingArea(rect: bounds, options: options, owner: self)
    trackingArea = nextArea
    addTrackingArea(nextArea)
    super.updateTrackingAreas()
  }

  func apply(state: [String: Any]) {
    lineTransition.update(previous: self.state, next: state)
    let nextLyricsText = DesktopLyricsNativeView.lyricsText(from: state)
    let wasPlaying = (self.state["playing"] as? Bool) == true
    let isPlaying = (state["playing"] as? Bool) == true
    let fontSize = CGFloat((state["fontSize"] as? NSNumber)?.doubleValue ?? 28)
    let height: CGFloat = (state["doubleLine"] as? Bool) == true
      ? max(148, fontSize * 2.84 + 90) : 148
    if let window, window.frame.height != height {
      var frame = window.frame
      frame.origin.y += frame.height - height
      frame.size.height = height
      window.setFrame(frame, display: true)
    }
    let now = Date()
    if previousLyricsText != nextLyricsText {
      previousLyricsText = nextLyricsText
      lyricsTextStartedAt = now
      lyricsScrollPausedAt = isPlaying ? nil : now
    } else if wasPlaying != isPlaying {
      if isPlaying, let pausedAt = lyricsScrollPausedAt {
        lyricsTextStartedAt = lyricsTextStartedAt.addingTimeInterval(
          now.timeIntervalSince(pausedAt))
        lyricsScrollPausedAt = nil
      } else if !isPlaying {
        lyricsScrollPausedAt = now
      }
    }
    self.state = state
    updateGlassAppearance()
    updateScrollTimer()
    drawingView.needsDisplay = true
  }

  func refreshMouseInteraction() {
    guard let window, window.isVisible else {
      return
    }
    let point = convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
    updatePanelVisibility(at: point)
    updateButtonHover(at: point)
  }

  func resetMouseInteraction() {
    setPanelVisible(false)
  }

  override func layout() {
    super.layout()
    glassView.frame = cardRect()
  }

  fileprivate func drawLyricsPanel() {
    guard !bounds.isEmpty else {
      return
    }
    if isPanelVisible {
      if glassView is NSVisualEffectView {
        drawCard()
      }
      drawMeta()
    }
    drawLyricsText()
    if isPanelVisible {
      drawToolbar()
    }
  }

  override func mouseEntered(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    updatePanelVisibility(at: point)
    updateButtonHover(at: point)
  }

  override func mouseExited(with event: NSEvent) {
    setPanelVisible(false)
  }

  override func mouseMoved(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    updatePanelVisibility(at: point)
    updateButtonHover(at: point)
  }

  override func mouseDown(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    if isPanelVisible {
      for button in desktopLyricsButtons() where button.rect.contains(point) {
        onCommand?(button.command)
        return
      }
    }
    if (state["locked"] as? Bool) != true && draggableRect().contains(point) {
      window?.performDrag(with: event)
      refreshMouseInteraction()
    }
  }

  private func configureView() {
    wantsLayer = true
    layer?.backgroundColor = NSColor.clear.cgColor
    glassView.isHidden = true
    glassView.frame = cardRect()
    addSubview(glassView)
    drawingView.owner = self
    drawingView.frame = bounds
    drawingView.autoresizingMask = [.width, .height]
    addSubview(drawingView)
    installMouseMonitors()
  }

  private func installMouseMonitors() {
    globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) {
      [weak self] _ in
      DispatchQueue.main.async {
        self?.refreshMouseInteraction()
      }
    }
    localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) {
      [weak self] event in
      self?.refreshMouseInteraction()
      return event
    }
  }

  private func updatePanelVisibility(at point: NSPoint) {
    let nextPanelVisible =
      isPanelVisible
      ? cardRect().contains(point)
      : lyricHitRect().contains(point)
    setPanelVisible(nextPanelVisible)
  }

  private func setPanelVisible(_ visible: Bool) {
    window?.ignoresMouseEvents = !visible
    if isPanelVisible == visible {
      return
    }
    isPanelVisible = visible
    if !visible {
      hoveredButtonCommand = nil
    }
    glassView.isHidden = !visible
    drawingView.needsDisplay = true
  }

  private func updateButtonHover(at point: NSPoint) {
    let nextCommand =
      isPanelVisible
      ? desktopLyricsButtons().first(where: {
        !$0.command.isEmpty && $0.rect.contains(point)
      })?.command
      : nil
    if hoveredButtonCommand == nextCommand {
      return
    }
    hoveredButtonCommand = nextCommand
    drawingView.needsDisplay = true
  }

  private func updateScrollTimer() {
    if (state["playing"] as? Bool) != true {
      scrollTimer?.invalidate()
      scrollTimer = nil
      return
    }
    if scrollTimer != nil {
      return
    }
    scrollTimer = Timer.scheduledTimer(
      withTimeInterval: 1.0 / 30.0,
      repeats: true
    ) { [weak self] _ in
      self?.drawingView.needsDisplay = true
    }
  }

  private func cardRect() -> NSRect {
    bounds.insetBy(dx: 8, dy: 8)
  }

  private func lyricsTextRect() -> NSRect {
    let cardRect = cardRect()
    let contentTop = cardRect.maxY - 1 - 10
    let contentBottom = cardRect.minY + 1 + 12
    let metaHeight: CGFloat = 16
    let toolbarHeight: CGFloat = 30
    let rowGap: CGFloat = 6
    let toolbarTop = contentBottom
    let lyricBottom = toolbarTop + toolbarHeight + rowGap
    let lyricTop = contentTop - metaHeight - rowGap
    let fontSize = CGFloat(numberValue("fontSize", defaultValue: 28))
    return NSRect(
      x: cardRect.minX + 1 + 18,
      y: lyricBottom,
      width: max(0, cardRect.width - 2 - 36),
      height: max(fontSize * 1.42, lyricTop - lyricBottom))
  }

  private func lyricHitRect() -> NSRect {
    let rect = lyricsTextRect()
    if (state["doubleLine"] as? Bool) == true { return rect }
    let fontSize = CGFloat(numberValue("fontSize", defaultValue: 28))
    let text = lyricsText()
    if text.isEmpty {
      return .zero
    }
    let attributes: [NSAttributedString.Key: Any] = [
      .font: lyricsFont(size: fontSize),
    ]
    let measuredWidth = ceil(
      NSAttributedString(string: text, attributes: attributes).size().width)
    let hitWidth: CGFloat
    if measuredWidth > rect.width {
      hitWidth = rect.width
    } else {
      hitWidth = min(rect.width, measuredWidth + fontSize * 0.28)
    }
    let hitHeight = min(rect.height, fontSize * 1.24)
    return NSRect(
      x: rect.midX - hitWidth / 2,
      y: rect.midY - hitHeight / 2,
      width: hitWidth,
      height: hitHeight)
  }

  private func draggableRect() -> NSRect {
    isPanelVisible ? cardRect() : lyricHitRect()
  }

  private func drawCard() {
    let cardRect = cardRect()
    let path = NSBezierPath(roundedRect: cardRect, xRadius: 8, yRadius: 8)
    let opacity = CGFloat(numberValue("opacity", defaultValue: 88)) / 100.0
    if (state["nightMode"] as? Bool) == false {
      NSColor(
        calibratedRed: 0.90,
        green: 0.88,
        blue: 0.82,
        alpha: opacity * 0.070
      ).setFill()
      NSColor(
        calibratedRed: 0.06,
        green: 0.09,
        blue: 0.16,
        alpha: 0.13
      ).setStroke()
    } else {
      NSColor.white.withAlphaComponent(opacity * 0.045).setFill()
      NSColor.white.withAlphaComponent(0.24).setStroke()
    }
    path.fill()
    path.lineWidth = 1
    path.stroke()

    let innerRect = cardRect.insetBy(dx: 1, dy: 1)
    let innerPath = NSBezierPath(roundedRect: innerRect, xRadius: 7, yRadius: 7)
    if (state["nightMode"] as? Bool) == false {
      NSColor.white.withAlphaComponent(0.22).setStroke()
    } else {
      NSColor.white.withAlphaComponent(0.16).setStroke()
    }
    innerPath.lineWidth = 1
    innerPath.stroke()
  }

  private func updateGlassAppearance() {
    let dark = (state["nightMode"] as? Bool) != false
    if glassView is NSVisualEffectView {
      glassView.alphaValue = dark ? 0.78 : 0.62
    } else {
      let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
      if glassView.appearance != appearance {
        glassView.appearance = appearance
      }
    }
  }

  private func drawMeta() {
    let cardRect = cardRect()
    let title = (state["songTitle"] as? String) ?? ""
    let artist = (state["artist"] as? String) ?? ""
    var metaText = title
    if !artist.isEmpty {
      metaText += "     "
      metaText += artist
    }
    if metaText.isEmpty {
      return
    }
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.lineBreakMode = .byTruncatingTail
    let dark = (state["nightMode"] as? Bool) != false
    let color: NSColor
    if !dark {
      color = NSColor(
        calibratedRed: 0.07,
        green: 0.09,
        blue: 0.15,
        alpha: 0.68)
    } else {
      color = NSColor.white.withAlphaComponent(0.70)
    }
    var attributes: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
      .paragraphStyle: paragraph,
      .foregroundColor: color,
    ]
    if #available(macOS 26.0, *) {
      let shadow = NSShadow()
      shadow.shadowColor = (dark ? NSColor.black : NSColor.white).withAlphaComponent(0.85)
      shadow.shadowBlurRadius = 3
      attributes[.shadow] = shadow
    }
    let rect = NSRect(
      x: cardRect.minX + 18,
      y: cardRect.maxY - 28,
      width: max(0, cardRect.width - 36),
      height: 18)
    drawString(metaText, in: rect, attributes: attributes)
  }

  private func drawLyricsText() {
    let rect = lyricsTextRect()
    if (state["doubleLine"] as? Bool) == true {
      let height = rect.height / 2
      NSGraphicsContext.saveGraphicsState()
      NSBezierPath(rect: rect).addClip()
      let now = (state["playing"] as? Bool) == true ? Date() : (lyricsScrollPausedAt ?? Date())
      for (text, row, scale, opacity) in lineTransition.rows(current: lyricsText(), next: state["nextLyricText"] as? String ?? "", now: now) {
        drawLyricLine(text, in: NSRect(x: rect.minX, y: rect.midY - row * height, width: rect.width, height: height), scale: scale, opacity: opacity)
      }
      NSGraphicsContext.restoreGraphicsState()
    } else {
      drawLyricLine(lyricsText(), in: rect)
    }
  }

  private func drawLyricLine(_ text: String, in rect: NSRect, scale: CGFloat = 1, opacity: CGFloat = 1) {
    if text.isEmpty {
      return
    }
    let fontSize = CGFloat(numberValue("fontSize", defaultValue: 28)) * scale
    let font = lyricsFont(size: fontSize)
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.lineBreakMode = .byTruncatingTail
    let textColor = desktopLyricsColor("textColor", defaultHex: "#4aa8ff", opacity: opacity)
    let strokeColor = desktopLyricsColor("strokeColor", defaultHex: "#111111", opacity: opacity)
    let baseAttributes: [NSAttributedString.Key: Any] = [
      .font: font,
      .paragraphStyle: paragraph,
      .foregroundColor: textColor,
    ]
    let measuredWidth = ceil(
      NSAttributedString(string: text, attributes: baseAttributes).size().width)
    if measuredWidth > rect.width {
      drawScrollingLyrics(
        text,
        in: rect,
        measuredWidth: measuredWidth,
        font: font,
        textColor: textColor,
        strokeColor: strokeColor)
      return
    }
    if strokeColor.alphaComponent > 0 {
      drawString(
        text,
        in: rect,
        attributes: [
          .font: font,
          .paragraphStyle: paragraph,
          .foregroundColor: strokeColor,
          .strokeColor: strokeColor,
          .strokeWidth: 2,
        ])
    }
    drawString(
      text,
      in: rect,
      attributes: [
        .font: font,
        .paragraphStyle: paragraph,
        .foregroundColor: textColor,
      ])
  }

  private func drawScrollingLyrics(
    _ text: String,
    in rect: NSRect,
    measuredWidth: CGFloat,
    font: NSFont,
    textColor: NSColor,
    strokeColor: NSColor
  ) {
    let distance = max(0, measuredWidth - rect.width)
    let duration = min(8.0, max(3.0, Double(Int((distance / 44).rounded())) + 2.0))
    let animationTime = (state["playing"] as? Bool) == true
      ? Date()
      : (lyricsScrollPausedAt ?? Date())
    let rawProgress = min(
      1.0,
      max(0.0, animationTime.timeIntervalSince(lyricsTextStartedAt) / duration))
    let easedProgress = rawProgress <= 0.16
      ? 0.0
      : rawProgress >= 0.84 ? 1.0 : (rawProgress - 0.16) / 0.68
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .left
    paragraph.lineBreakMode = .byClipping
    var textRect = rect
    textRect.origin.x -= distance * easedProgress
    textRect.size.width = measuredWidth

    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(rect: rect).addClip()
    if strokeColor.alphaComponent > 0 {
      drawString(
        text,
        in: textRect,
        attributes: [
          .font: font,
          .paragraphStyle: paragraph,
          .foregroundColor: strokeColor,
          .strokeColor: strokeColor,
          .strokeWidth: 2,
        ])
    }
    drawString(
      text,
      in: textRect,
      attributes: [
        .font: font,
        .paragraphStyle: paragraph,
        .foregroundColor: textColor,
      ])
    NSGraphicsContext.restoreGraphicsState()
  }

  private func drawToolbar() {
    let buttons = desktopLyricsButtons()
    for button in buttons {
      if button.command.isEmpty {
        continue
      }
      let iconButton = button.symbolName != nil
      let radius: CGFloat = iconButton ? 7 : 5
      let path = NSBezierPath(
        roundedRect: button.rect,
        xRadius: radius,
        yRadius: radius)
      let hovered = hoveredButtonCommand == button.command
      if (state["nightMode"] as? Bool) == false {
        let fillAlpha: CGFloat =
          iconButton ? (hovered ? 0.60 : 0.24) : (hovered ? 0.68 : 0.38)
        let strokeAlpha: CGFloat =
          hovered ? (iconButton ? 0.14 : 0.18) : 0
        NSColor.white.withAlphaComponent(fillAlpha).setFill()
        NSColor(calibratedWhite: 0, alpha: strokeAlpha).setStroke()
      } else {
        let fillAlpha: CGFloat =
          iconButton ? (hovered ? 0.58 : 0.12) : (hovered ? 0.76 : 0.22)
        NSColor(
          calibratedRed: hovered ? 0.16 : 0.02,
          green: hovered ? 0.20 : 0.04,
          blue: hovered ? 0.25 : 0.06,
          alpha: fillAlpha
        ).setFill()
        NSColor.clear.setStroke()
      }
      path.fill()
      path.lineWidth = 1
      path.stroke()
      drawButtonContent(button)
    }
  }

  private func drawButtonContent(_ button: DesktopLyricsButton) {
    let iconButton = button.symbolName != nil
    let color =
      (state["nightMode"] as? Bool) == false
      ? NSColor(calibratedWhite: 0.12, alpha: iconButton ? 0.68 : 0.76)
      : NSColor.white.withAlphaComponent(iconButton ? 0.86 : 0.94)
    if let symbolName = button.symbolName {
      let weight: NSFont.Weight =
        button.command == "previous" ||
        button.command == "next" ||
        button.command == "disable"
        ? .regular
        : .medium
      guard let image = systemSymbol(
        named: symbolName,
        color: color,
        weight: weight
      ) else {
        return
      }
      let side: CGFloat = button.command == "disable" ? 11 : 15
      let imageRect = NSRect(
        x: button.rect.midX - side / 2,
        y: button.rect.midY - side / 2,
        width: side,
        height: side)
      image.draw(in: imageRect)
      return
    }
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.lineBreakMode = .byClipping
    let attributes: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 11, weight: .bold),
      .paragraphStyle: paragraph,
      .foregroundColor: color,
    ]
    let attributedLabel = NSAttributedString(
      string: button.label,
      attributes: attributes)
    let labelHeight = ceil(attributedLabel.size().height)
    let labelRect = NSRect(
      x: button.rect.minX + 2,
      y: button.rect.midY - labelHeight / 2,
      width: button.rect.width - 4,
      height: labelHeight)
    attributedLabel.draw(in: labelRect)
  }

  private func desktopLyricsButtons() -> [DesktopLyricsButton] {
    let locked = (state["locked"] as? Bool) == true
    let playing = (state["playing"] as? Bool) == true
    let offsetSeconds = (numberValue("offsetMs", defaultValue: 0) / 100.0).rounded() / 10.0
    let offsetLabel =
      offsetSeconds > 0
      ? String(format: "+%.1fs", offsetSeconds)
      : offsetSeconds < 0 ? String(format: "%.1fs", offsetSeconds) : "0s"
    var specs = [
      DesktopLyricsButton(command: "previous", label: "", symbolName: "backward.end", width: 26, rect: .zero),
      DesktopLyricsButton(
        command: "play-pause",
        label: "",
        symbolName: playing ? "pause" : "play",
        width: 26,
        rect: .zero),
      DesktopLyricsButton(command: "next", label: "", symbolName: "forward.end", width: 26, rect: .zero),
      DesktopLyricsButton(command: "", label: "", symbolName: nil, width: 9, rect: .zero),
      DesktopLyricsButton(command: "offset:-100", label: "-0.1s", symbolName: nil, width: 42, rect: .zero),
      DesktopLyricsButton(command: "offset:100", label: "+0.1s", symbolName: nil, width: 42, rect: .zero),
      DesktopLyricsButton(command: "reset-offset", label: offsetLabel, symbolName: nil, width: 56, rect: .zero),
      DesktopLyricsButton(command: "", label: "", symbolName: nil, width: 9, rect: .zero),
      DesktopLyricsButton(
        command: "toggle-lock",
        label: "",
        symbolName: locked ? "lock" : "lock.open",
        width: 26,
        rect: .zero),
      DesktopLyricsButton(command: "open-settings", label: "", symbolName: "gearshape", width: 26, rect: .zero),
    ]
    if !locked {
      specs.append(DesktopLyricsButton(command: "disable", label: "", symbolName: "xmark", width: 26, rect: .zero))
    }
    let gap: CGFloat = 3
    let totalWidth = specs.reduce(CGFloat(0)) { $0 + $1.width } + gap * CGFloat(specs.count - 1)
    var x = bounds.midX - totalWidth / 2
    let cardRect = cardRect()
    let toolbarHeight: CGFloat = 30
    let buttonHeight: CGFloat = 26
    let y = cardRect.minY + 1 + 12 + (toolbarHeight - buttonHeight) / 2
    for index in specs.indices {
      specs[index].rect = NSRect(x: x, y: y, width: specs[index].width, height: buttonHeight)
      x += specs[index].width + gap
    }
    return specs
  }

  private func lyricsText() -> String {
    if (state["loading"] as? Bool) == true {
      return "..."
    }
    if let lyricText = state["lyricText"] as? String, !lyricText.isEmpty {
      return lyricText
    }
    return (state["fallbackText"] as? String) ?? ""
  }

  private func lyricsFont(size: CGFloat) -> NSFont {
    if let family = state["fontFamily"] as? String,
       !family.isEmpty,
       family != "system",
       let font = NSFontManager.shared.font(
        withFamily: family,
        traits: [],
       weight: 8,
       size: size) {
      return font
    }
    return NSFont.systemFont(ofSize: size, weight: .heavy)
  }

  private func desktopLyricsColor(
    _ key: String,
    defaultHex: String,
    opacity: CGFloat
  ) -> NSColor {
    if key == "strokeColor",
       let rawValue = state[key] as? String,
       rawValue.isEmpty {
      return .clear
    }
    let rawValue = (state[key] as? String) ?? defaultHex
    return NSColor(hex: rawValue).withAlphaComponent(opacity)
  }

  private func drawString(
    _ text: String,
    in rect: NSRect,
    attributes: [NSAttributedString.Key: Any]
  ) {
    NSAttributedString(string: text, attributes: attributes).draw(in: rect)
  }

  private static func lyricsText(from state: [String: Any]) -> String {
    if (state["loading"] as? Bool) == true {
      return "..."
    }
    if let lyricText = state["lyricText"] as? String, !lyricText.isEmpty {
      return lyricText
    }
    return (state["fallbackText"] as? String) ?? ""
  }

  private func numberValue(_ key: String, defaultValue: Double) -> Double {
    if let number = state[key] as? NSNumber {
      return number.doubleValue
    }
    return defaultValue
  }

  private func systemSymbol(
    named name: String,
    color: NSColor,
    weight: NSFont.Weight
  ) -> NSImage? {
    if #available(macOS 11.0, *) {
      let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: weight)
      return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(configuration)?
        .tint(color: color)
    }
    return nil
  }
}

private final class DesktopLyricsDrawingView: NSView {
  weak var owner: DesktopLyricsNativeView?

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)
    owner?.drawLyricsPanel()
  }
}

private struct DesktopLyricsButton {
  let command: String
  let label: String
  let symbolName: String?
  let width: CGFloat
  var rect: NSRect
}

private extension NSImage {
  func tint(color: NSColor) -> NSImage {
    let image = copy() as! NSImage
    image.lockFocus()
    color.set()
    NSRect(origin: .zero, size: image.size).fill(using: .sourceAtop)
    image.unlockFocus()
    return image
  }
}

private extension NSColor {
  convenience init(hex: String) {
    let value = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    var number: UInt64 = 0
    Scanner(string: value).scanHexInt64(&number)
    self.init(
      calibratedRed: CGFloat((number >> 16) & 0xff) / 255.0,
      green: CGFloat((number >> 8) & 0xff) / 255.0,
      blue: CGFloat(number & 0xff) / 255.0,
      alpha: 1)
  }
}
