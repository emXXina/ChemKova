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
    registerVideoChannel(messenger: flutterViewController.engine.binaryMessenger)

    // macOS keeps the window's place and size itself under this name.
    self.setFrameAutosaveName("MainWindow")

    super.awakeFromNib()
  }

  // Where the window was before it was first given a recording's shape.
  private var frameBeforeRecordingArea: NSRect?

  // Handles chemkova/window as the Windows and Linux runners do, because
  // Flutter can't change a desktop window's title or size.
  private func registerWindowChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "chemkova/window", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      switch call.method {
      case "setTitle":
        guard let title = call.arguments as? String else {
          result(FlutterMethodNotImplemented)
          return
        }
        self.title = title
      case "fitRecordingArea":
        guard let aspect = call.arguments as? Double else {
          result(FlutterMethodNotImplemented)
          return
        }
        self.fitRecordingArea(aspect)
      case "restoreRecordingArea":
        self.restoreRecordingArea()
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      result(nil)
    }
  }

  // Gives the content, the Flutter view, the shape |aspect| (width / height),
  // as large as the screen allows beside the menu bar and the Dock, at the
  // top and centred, as `windows/runner/recording_area.cpp` does. A full
  // screen window is left alone, as it has the screen's shape.
  private func fitRecordingArea(_ aspect: Double) {
    guard aspect > 0, !styleMask.contains(.fullScreen), let screen = screen ?? NSScreen.main
    else { return }
    if frameBeforeRecordingArea == nil { frameBeforeRecordingArea = frame }
    let visible = screen.visibleFrame
    // The title bar, which the frame has and the content hasn't.
    let around = NSSize(
      width: frame.width - contentRect(forFrameRect: frame).width,
      height: frame.height - contentRect(forFrameRect: frame).height)
    let roomWidth = visible.width - around.width
    let roomHeight = visible.height - around.height
    guard roomWidth > 0, roomHeight > 0 else { return }
    var width = roomWidth
    var height = (width / aspect).rounded()
    if height > roomHeight {
      height = roomHeight
      width = min(roomWidth, (height * aspect).rounded())
    }
    let size = NSSize(width: width + around.width, height: height + around.height)
    // macOS counts y from the bottom.
    setFrame(
      NSRect(
        x: visible.minX + ((visible.width - size.width) / 2).rounded(),
        y: visible.maxY - size.height, width: size.width, height: size.height),
      display: true)
  }

  private func restoreRecordingArea() {
    guard let before = frameBeforeRecordingArea else { return }
    frameBeforeRecordingArea = nil
    setFrame(before, display: true)
  }
}
