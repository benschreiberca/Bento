import SwiftUI

// Menu bar services and the per-app agent live independently of the settings window.
// The launch argument only defers presentation. Access still requires the normal consent flow.
@MainActor
final class UtilityHost: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
  static let backgroundArgument = "--bento-background"
  let title: String
  private let size: NSSize
  private let controller: () -> NSViewController
  private(set) var window: NSWindow?
  private var item: NSStatusItem?
  var onStart: ((UtilityHost) -> Void)?
  var menu: ((NSMenu) -> Void)?
  var startHidden = false
  var quitOnClose = false
  var canUnload: (() -> Bool)?

  init<Content: View>(title: String, size: NSSize, content: @escaping () -> Content) {
    self.title = title
    self.size = size
    controller = { NSHostingController(rootView: content()) }
    super.init()
  }

  func run() {
    let application = NSApplication.shared
    application.setActivationPolicy(.regular)
    application.delegate = self
    withExtendedLifetime(self) { application.run() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    installMainMenu()
    onStart?(self)
    if !startHidden && !CommandLine.arguments.contains(Self.backgroundArgument) { present() }
  }

  func makeWindow() -> NSWindow {
    if let window { return window }
    let new = NSWindow(contentViewController: controller())
    new.title = title
    new.styleMask = [.titled, .closable, .miniaturizable, .resizable]
    new.isReleasedWhenClosed = false
    new.setContentSize(size)
    new.center()
    new.setFrameAutosaveName(title + "Main")
    new.delegate = self
    window = new
    return new
  }

  @objc func present() {
    let editor = makeWindow()
    NSApp.unhide(nil)
    if editor.isMiniaturized { editor.deminiaturize(nil) }
    editor.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    present()
    return false
  }

  // The launcher can discard its dashboard while hidden. Keep the window frame
  // and agent alive, and never detach a pending consent prompt or sheet.
  func applicationDidHide(_ note: Notification) {
    guard let window, window.attachedSheet == nil, canUnload?() == true else { return }
    window.contentViewController = nil
  }

  func applicationWillUnhide(_ note: Notification) {
    guard let window, window.contentViewController == nil else { return }
    let frame = window.frame
    window.contentViewController = controller()
    window.setFrame(frame, display: false)
  }

  func windowWillClose(_ notification: Notification) {
    guard let closed = notification.object as? NSWindow, closed === window else { return }
    closed.delegate = nil
    closed.contentViewController = nil
    window = nil
    if quitOnClose { DispatchQueue.main.async { NSApp.terminate(nil) } }
  }

  func setIcon(_ image: NSImage) {
    if item == nil {
      let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
      let popup = NSMenu()
      popup.delegate = self
      popup.autoenablesItems = false
      status.menu = popup
      item = status
    }
    item?.button?.image = image
    item?.button?.setAccessibilityLabel(image.accessibilityDescription ?? title)
  }

  func menuNeedsUpdate(_ sender: NSMenu) {
    sender.removeAllItems()
    menu?(sender)
    sender.addItem(.separator())
    sender.addItem(withTitle: "Open " + title + "…", action: #selector(present), keyEquivalent: "")
      .target = self
    sender.addItem(
      withTitle: "Quit " + title, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
  }

  func menuDidClose(_ sender: NSMenu) {
    // Release preview text and actions after AppKit has dispatched the selection.
    DispatchQueue.main.async { sender.removeAllItems() }
  }

  private func installMainMenu() {
    let bar = NSMenu()
    func section(_ name: String) -> NSMenu {
      let entry = NSMenuItem()
      bar.addItem(entry)
      let menu = NSMenu(title: name)
      entry.submenu = menu
      return menu
    }
    let app = section(title)
    app.addItem(
      withTitle: "About " + title,
      action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
    app.addItem(.separator())
    app.addItem(
      withTitle: "Hide " + title, action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    app.addItem(
      withTitle: "Quit " + title, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"
    )
    let edit = section("Edit")
    for (name, key, action) in [
      ("Undo", "z", "undo:"), ("Cut", "x", "cut:"), ("Copy", "c", "copy:"),
      ("Paste", "v", "paste:"), ("Select All", "a", "selectAll:"),
    ] {
      edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: key)
    }
    let windows = section("Window")
    windows.addItem(withTitle: "Open " + title, action: #selector(present), keyEquivalent: "0")
      .target = self
    windows.addItem(
      withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    windows.addItem(
      withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    windows.addItem(
      withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
    NSApp.mainMenu = bar
    NSApp.windowsMenu = windows
  }
}

@MainActor final class UtilityCommand: NSMenuItem {
  private let execute: () -> Void
  init(_ title: String, enabled: Bool = true, perform: @escaping () -> Void) {
    execute = perform
    super.init(title: title, action: #selector(invoke), keyEquivalent: "")
    target = self
    isEnabled = enabled
  }
  required init(coder: NSCoder) { fatalError("Utility commands are built in code") }
  @objc private func invoke() { execute() }
}
