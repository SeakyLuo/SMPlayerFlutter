import Flutter
import UIKit

@available(iOS 26.0, *)
final class NativeGlassViewFactory: NSObject, FlutterPlatformViewFactory {
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let parameters = args as! [String: Any]
    let radius = CGFloat(parameters["radius"] as! Double)
    let dark = parameters["dark"] as! Bool
    let glass = UIVisualEffectView(effect: UIGlassEffect(style: .regular))
    glass.frame = frame
    glass.cornerConfiguration = .uniformCorners(radius: .fixed(radius))
    glass.overrideUserInterfaceStyle = dark ? .dark : .light
    glass.isUserInteractionEnabled = false
    return NativeGlassView(glass)
  }
}

private final class NativeGlassView: NSObject, FlutterPlatformView {
  private let glass: UIView

  init(_ glass: UIView) {
    self.glass = glass
  }

  func view() -> UIView { glass }
}
