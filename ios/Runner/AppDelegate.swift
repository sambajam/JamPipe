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

    // Preferências do JamPipe (idioma e filtros) no NSUserDefaults.
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "JamPipeSettings")
    let channel = FlutterMethodChannel(
      name: "com.jampipe.app/settings",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      let defaults = UserDefaults.standard
      let key = "jampipe_settings"
      switch call.method {
      case "load":
        result(defaults.string(forKey: key))
      case "save":
        let args = call.arguments as? [String: Any]
        defaults.set(args?["data"] as? String ?? "", forKey: key)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
