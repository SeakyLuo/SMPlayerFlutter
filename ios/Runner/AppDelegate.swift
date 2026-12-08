import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    #if compiler(>=6.4)
    if #available(iOS 27.1, *),
       let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SMPlayerDuoLayout") {
      FlutterMethodChannel(
        name: "smplayer_flutter/duo_layout", binaryMessenger: registrar.messenger()
      ).setMethodCallHandler { call, result in
        guard call.method == "trailingBar" else {
          result(FlutterMethodNotImplemented)
          return
        }
        let view = registrar.viewController?.view
          ?? UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first?.rootViewController?.view
        guard let view, view.traitCollection.verticalBarEdge == .trailing,
              view.safeAreaInsets.right > 0 else {
          result(nil)
          return
        }
        let right = view.safeAreaInsets.right
        let regions = view.reservedRegions(kind: .occlusion).filter {
          $0.frame.maxX > view.bounds.maxX - right
        }
        guard let top = regions.map(\.frame.maxY).max() else {
          result(nil)
          return
        }
        result([
          "width": Double(right),
          "top": Double(top),
          "compact": view.traitCollection.horizontalSizeClass == .compact,
        ])
      }
    }
    #endif
    if #available(iOS 26.0, *) {
      engineBridge.pluginRegistry.registrar(forPlugin: "SMPlayerNativeGlass")?.register(
        NativeGlassViewFactory(), withId: "smplayer_flutter/liquid_glass")
    }
  }
}
