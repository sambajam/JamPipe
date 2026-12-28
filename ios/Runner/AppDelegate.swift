import AVFoundation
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
    let channel = FlutterMethodChannel(
      name: "com.jampipe.app/settings",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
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

    // Reprodução em segundo plano: ativa a sessão de áudio para o vídeo
    // continuar tocando com o app minimizado, com a tela apagada e com o
    // player fechado.
    let powerChannel = FlutterMethodChannel(
      name: "com.jampipe.app/newpipe",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    powerChannel.setMethodCallHandler { call, result in
      guard call.method == "setAwake" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let enabled: Bool
      if let args = call.arguments as? [String: Any] {
        enabled = args["enabled"] as? Bool ?? false
      } else {
        enabled = call.arguments as? Bool ?? false
      }
      let session = AVAudioSession.sharedInstance()
      do {
        if enabled {
          try session.setCategory(.playback, mode: .moviePlayback, options: [])
          try session.setActive(true)
        } else {
          try session.setActive(false, options: .notifyOthersOnDeactivation)
        }
        result(nil)
      } catch {
        result(
          FlutterError(
            code: "AUDIO_SESSION",
            message: error.localizedDescription,
            details: nil
          )
        )
      }
    }
  }
}
