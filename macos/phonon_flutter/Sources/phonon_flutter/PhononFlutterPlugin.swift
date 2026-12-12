import Cocoa
import FlutterMacOS

#if SWIFT_PACKAGE
import phonon_flutter_keepalive
#endif

/// Registration only: the Dart side calls the Phonon runtime through `dart:ffi`.
public class PhononFlutterPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    // Keeps the runtime's entry points linked in (PhononKeepAlive.c).
    _ = phonon_flutter_keep_alive()
    let channel = FlutterMethodChannel(name: "phonon_flutter", binaryMessenger: registrar.messenger)
    let instance = PhononFlutterPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getPlatformVersion":
      result("macOS " + ProcessInfo.processInfo.operatingSystemVersionString)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
