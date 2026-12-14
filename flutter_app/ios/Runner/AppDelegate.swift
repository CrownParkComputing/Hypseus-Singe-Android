import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if window == nil {
      let engine = FlutterEngine(name: "main")
      engine.run()
      GeneratedPluginRegistrant.register(with: engine)
      let controller = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
      let newWindow = UIWindow(frame: UIScreen.main.bounds)
      newWindow.rootViewController = controller
      newWindow.makeKeyAndVisible()
      window = newWindow
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
