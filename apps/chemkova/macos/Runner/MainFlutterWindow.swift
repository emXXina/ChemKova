import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerWindowChannel(messenger: flutterViewController.engine.binaryMessenger)
    registerClipboardChannel(messenger: flutterViewController.engine.binaryMessenger)

    // macOS keeps the window's place and size itself under this name.
    self.setFrameAutosaveName("MainWindow")

    super.awakeFromNib()
  }

  // Handles chemkova/window as the Windows and Linux runners do, because
  // Flutter can't change a desktop window's title.
  private func registerWindowChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "chemkova/window", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setTitle", let title = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.title = title
      result(nil)
    }
  }
}
