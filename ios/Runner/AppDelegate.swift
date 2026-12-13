import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  // The phone and CarPlay can connect in either order and share one player.
  let playerEngine = FlutterEngine(name: "smplayer")
  private(set) var carAudio: CarAudio!

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    playerEngine.run()
    GeneratedPluginRegistrant.register(with: playerEngine)
    carAudio = CarAudio(messenger: playerEngine.binaryMessenger)
    registerPlayerViews()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func registerPlayerViews() {
    #if compiler(>=6.4)
    if #available(iOS 27.1, *),
       let registrar = playerEngine.registrar(forPlugin: "SMPlayerDuoLayout") {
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
      playerEngine.registrar(forPlugin: "SMPlayerNativeGlass")?.register(
        NativeGlassViewFactory(), withId: "smplayer_flutter/liquid_glass")
    }
  }
}

final class PlayerSceneDelegate: FlutterSceneDelegate {
  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    guard let scene = scene as? UIWindowScene else { return }
    let app = UIApplication.shared.delegate as! AppDelegate
    registerSceneLifeCycle(with: app.playerEngine)
    let playerWindow = UIWindow(windowScene: scene)
    playerWindow.rootViewController = FlutterViewController(
      engine: app.playerEngine, nibName: nil, bundle: nil)
    window = playerWindow
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    playerWindow.makeKeyAndVisible()
  }

  override func sceneDidDisconnect(_ scene: UIScene) {
    super.sceneDidDisconnect(scene)
    let app = UIApplication.shared.delegate as! AppDelegate
    unregisterSceneLifeCycle(with: app.playerEngine)
    window = nil
  }
}
