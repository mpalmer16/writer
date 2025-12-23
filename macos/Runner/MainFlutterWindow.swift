import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private let windowChannel = "writer/window"
  private var restoreFrame: NSRect?
  private var isMaximized = false

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    if let screen = self.screen ?? NSScreen.main {
      let visible = screen.visibleFrame
      let targetWidth = visible.width * 0.66
      let targetHeight = visible.height * 0.66
      let width = min(max(800, targetWidth), visible.width)
      let height = min(max(600, targetHeight), visible.height)
      let originX = visible.midX - width / 2
      let originY = visible.midY - height / 2
      self.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
    } else {
      self.setFrame(windowFrame, display: true)
    }

    let channel = FlutterMethodChannel(name: windowChannel, binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "maximize":
        self?.maximizeWindow()
        result(nil)
      case "tileLeft":
        self?.tileWindow(side: "left")
        result(nil)
      case "tileRight":
        self?.tileWindow(side: "right")
        result(nil)
      case "restore":
        self?.restoreWindow()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(screenDidChange),
      name: NSWindow.didChangeScreenNotification,
      object: self
    )

    // Make the window feel like a quiet canvas: content extends into the titlebar,
    // and the standard window buttons/title are hidden.
    self.titleVisibility = .hidden
    self.titlebarAppearsTransparent = true
    self.styleMask.insert(.fullSizeContentView)
    self.isMovableByWindowBackground = true
    self.standardWindowButton(.closeButton)?.isHidden = true
    self.standardWindowButton(.miniaturizeButton)?.isHidden = true
    self.standardWindowButton(.zoomButton)?.isHidden = true

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }

  @objc private func screenDidChange() {
    fitWindowToScreenIfNeeded()
  }

  private func maximizeWindow() {
    fitWindowToScreenIfNeeded(force: true)
  }

  private func tileWindow(side: String) {
    guard let screen = screen ?? NSScreen.main else { return }
    let visible = screen.visibleFrame
    if !isMaximized {
      restoreFrame = frame
    }
    let halfWidth = visible.width / 2
    let x = side == "right" ? visible.minX + halfWidth : visible.minX
    let target = NSRect(x: x, y: visible.minY, width: halfWidth, height: visible.height)
    setFrame(target, display: true, animate: true)
    isMaximized = true
  }

  private func restoreWindow() {
    if let frame = restoreFrame {
      setFrame(frame, display: true, animate: true)
    } else if let screen = screen ?? NSScreen.main {
      let visible = screen.visibleFrame
      let width = min(900, visible.width * 0.8)
      let height = min(700, visible.height * 0.8)
      let x = visible.midX - width / 2
      let y = visible.midY - height / 2
      setFrame(NSRect(x: x, y: y, width: width, height: height), display: true, animate: true)
    }
    isMaximized = false
  }

  private func fitWindowToScreenIfNeeded(force: Bool = false) {
    guard let screen = screen ?? NSScreen.main else { return }
    let visible = screen.visibleFrame

    let tooWide = frame.width > visible.width
    let tooTall = frame.height > visible.height
    let offscreen = !visible.intersects(frame)

    if force || tooWide || tooTall || offscreen {
      if !isMaximized {
        restoreFrame = frame
      }
      setFrame(visible, display: true, animate: true)
      isMaximized = true
    }
  }
}
