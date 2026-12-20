import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    // A window opened by File → New Window gets the opening window's
    // recording setup as an argument, which Dart only sees when passed on.
    let project = FlutterDartProject()
    project.dartEntrypointArguments = CommandLine.arguments.filter {
      $0.hasPrefix("--chemkova-")
    }
    let flutterViewController = FlutterViewController(project: project)
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerWindowChannel(messenger: flutterViewController.engine.binaryMessenger)
    registerClipboardChannel(messenger: flutterViewController.engine.binaryMessenger)
    registerVideoChannel(messenger: flutterViewController.engine.binaryMessenger)

    // macOS keeps the window's place and size itself under this name.
    self.setFrameAutosaveName(MainFlutterWindow.autosaveName)

    super.awakeFromNib()
  }

  private static let autosaveName = "MainWindow"

  // Where the window was before it was first given a recording's shape.
  // macOS saves the frame whenever it changes, so saving is off meanwhile,
  // and the next start, even after a crash, has the frame from before.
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
        result(self.fitRecordingArea(aspect))
        return
      case "restoreRecordingArea":
        result(self.restoreRecordingArea())
        return
      case "forgetRecordingArea":
        self.forgetRecordingArea()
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
  // Returns the content's size it now has, as [width, height] in points,
  // which Flutter's logical pixels are.
  private func fitRecordingArea(_ aspect: Double) -> [Double] {
    guard aspect > 0, !styleMask.contains(.fullScreen), let screen = screen ?? NSScreen.main
    else { return contentSize }
    if frameBeforeRecordingArea == nil {
      frameBeforeRecordingArea = frame
      setFrameAutosaveName("")
    }
    let visible = screen.visibleFrame
    // The title bar, which the frame has and the content hasn't.
    let around = NSSize(
      width: frame.width - contentRect(forFrameRect: frame).width,
      height: frame.height - contentRect(forFrameRect: frame).height)
    let roomWidth = visible.width - around.width
    let roomHeight = visible.height - around.height
    guard roomWidth > 0, roomHeight > 0 else { return contentSize }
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
    return contentSize
  }

  private func restoreRecordingArea() -> [Double] {
    if let before = frameBeforeRecordingArea {
      frameBeforeRecordingArea = nil
      setFrame(before, display: true)
      setFrameAutosaveName(MainFlutterWindow.autosaveName)
    }
    return contentSize
  }

  // The user resized the window in a recording's shape, which it keeps.
  private func forgetRecordingArea() {
    guard frameBeforeRecordingArea != nil else { return }
    frameBeforeRecordingArea = nil
    setFrameAutosaveName(MainFlutterWindow.autosaveName)
  }

  private var contentSize: [Double] {
    let content = contentRect(forFrameRect: frame).size
    return [Double(content.width), Double(content.height)]
  }
}
