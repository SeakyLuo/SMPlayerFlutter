import AppKit
import FlutterMacOS

@available(macOS 26.0, *)
final class NativeGlassViewFactory: NSObject, FlutterPlatformViewFactory {
  func createArgsCodec() -> (FlutterMessageCodec & NSObjectProtocol)? {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withViewIdentifier viewId: Int64, arguments args: Any?) -> NSView {
    let parameters = args as! [String: Any]
    let glass = NativeGlassView()
    glass.cornerRadius = CGFloat(parameters["radius"] as! Double)
    let dark = parameters["dark"] as! Bool
    glass.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    return glass
  }
}

@available(macOS 26.0, *)
private final class NativeGlassView: NSGlassEffectView {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
