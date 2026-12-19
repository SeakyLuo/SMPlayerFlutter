import AppKit
import Foundation

enum DesktopLyricsWindowGeometry {
  static let defaultSize = NSSize(width: 760, height: 148)

  private static let minimumVisibleSize = NSSize(width: 160, height: 40)

  static func resolveFrame(
    rawBounds: String?,
    targetVisibleFrame: NSRect,
    screenVisibleFrames: [NSRect]
  ) -> NSRect {
    if let rawBounds = rawBounds,
       let data = rawBounds.data(using: .utf8),
       let value = try? JSONSerialization.jsonObject(with: data) as? [String: Double],
       let x = value["x"],
       let y = value["y"] {
      let candidate = NSRect(
        x: x,
        y: y,
        width: defaultSize.width,
        height: defaultSize.height)
      if frameIsVisible(candidate, screenVisibleFrames: [targetVisibleFrame]) {
        return candidate
      }
      if let sourceFrame = screenVisibleFrames.first(where: { screenFrame in
        frameIsVisible(candidate, screenVisibleFrames: [screenFrame])
      }) {
        return translateFrame(candidate, from: sourceFrame, to: targetVisibleFrame)
      }
    }

    return NSRect(
      x: targetVisibleFrame.midX - defaultSize.width / 2,
      y: targetVisibleFrame.minY + 120,
      width: defaultSize.width,
      height: defaultSize.height)
  }

  static func frameIsVisible(
    _ frame: NSRect,
    screenVisibleFrames: [NSRect]
  ) -> Bool {
    for screenFrame in screenVisibleFrames {
      let intersection = screenFrame.intersection(frame)
      if !intersection.isNull &&
          intersection.width >= minimumVisibleSize.width &&
          intersection.height >= minimumVisibleSize.height {
        return true
      }
    }
    return false
  }

  private static func translateFrame(
    _ frame: NSRect,
    from sourceFrame: NSRect,
    to targetFrame: NSRect
  ) -> NSRect {
    let maxXOffset = max(0, targetFrame.width - frame.width)
    let maxYOffset = max(0, targetFrame.height - frame.height)
    let xOffset = min(max(0, frame.minX - sourceFrame.minX), maxXOffset)
    let yOffset = min(max(0, frame.minY - sourceFrame.minY), maxYOffset)
    return NSRect(
      x: targetFrame.minX + xOffset,
      y: targetFrame.minY + yOffset,
      width: frame.width,
      height: frame.height)
  }
}

struct DesktopLyricsLineTransition {
  private var outgoing = ""
  private var startedAt: Date?
  private var pausedAt: Date?

  mutating func update(previous: [String: Any], next: [String: Any]) {
    let oldIndex = (previous["lyricIndex"] as? Int) ?? -1
    let newIndex = (next["lyricIndex"] as? Int) ?? -1
    if (previous["playing"] as? Bool) != true && (next["playing"] as? Bool) == true,
       let paused = pausedAt, let start = startedAt {
      startedAt = start.addingTimeInterval(Date().timeIntervalSince(paused))
    }
    if (previous["playing"] as? Bool) == true && (next["playing"] as? Bool) != true { pausedAt = Date() }
    if (next["playing"] as? Bool) == true { pausedAt = nil }
    guard previous["songKey"] as? String != next["songKey"] as? String || oldIndex != newIndex else { return }
    let delta = ((next["progressSeconds"] as? Double) ?? 0) - ((previous["progressSeconds"] as? Double) ?? 0)
    let advances = oldIndex >= 0 && newIndex == oldIndex + 1 && delta >= 0 && delta < 2
      && previous["songKey"] as? String == next["songKey"] as? String
      && (next["doubleLine"] as? Bool) == true && (next["playing"] as? Bool) == true
      && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    outgoing = previous["lyricText"] as? String ?? ""
    startedAt = advances ? Date() : nil
  }

  func rows(current: String, next: String, now: Date) -> [(String, CGFloat, CGFloat, CGFloat)] {
    guard let startedAt else { return [(current, 0, 1, 1), (next, 1, 0.72, 0.55)] }
    let raw = min(1, max(0, now.timeIntervalSince(startedAt) / 0.3))
    let t = CGFloat(raw * raw * (3 - 2 * raw))
    if t >= 1 { return [(current, 0, 1, 1), (next, 1, 0.72, 0.55)] }
    return [(outgoing, -t, 1, 1 - t), (current, 1 - t, 0.72 + 0.28 * t, 0.55 + 0.45 * t), (next, 2 - t, 0.72, 0.55 * t)]
  }
}
