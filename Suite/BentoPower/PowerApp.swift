import AppKit
import Combine
import SwiftUI

#if !POWER_TESTS
  @main struct PowerApp {
    @MainActor static func main() {
      let app = NSApplication.shared
      let delegate = PowerDelegate()
      app.setActivationPolicy(.regular)
      app.delegate = delegate
      withExtendedLifetime(delegate) { app.run() }
    }
  }
#endif

@MainActor
final class PowerDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
  let model = PowerModel()
  let agent = SuiteAgent()
  private var window: NSWindow!
  private var item: NSStatusItem!
  private var change: AnyCancellable?

  func applicationDidFinishLaunching(_ note: Notification) {
    installMenus()
    agent.handler = { [weak model] name, args in
      model?.handle(name, args) ?? ["error": "Unavailable"]
    }
    model.monitor()
    change = model.$awake.combineLatest(model.$session).sink { [weak self] active, session in
      let symbol = active ? "bolt.fill" : session == nil ? "bolt" : "clock"
      self?.item.button?.image = BentoMark.menu(symbol, title: "BentoPower")
      self?.item.button?.toolTip =
        active
        ? "BentoPower · Keep Awake active"
        : session == nil ? "BentoPower" : "BentoPower · Waiting for trigger"
    }
    if !CommandLine.arguments.contains(UtilityHost.backgroundArgument) {
      createWindow()
      window.makeKeyAndOrderFront(nil)
    }
  }

  private func createWindow() {
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1000, height: 710),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    window.title = "BentoPower"
    window.contentView = NSHostingView(rootView: Dashboard(model: model, agent: agent))
    window.contentMinSize = NSSize(width: 885, height: 645)
    window.setContentSize(NSSize(width: 1000, height: 710))
    window.center()
    window.setFrameAutosaveName("BentoPowerMain")
    window.delegate = self
    window.isReleasedWhenClosed = false
  }
  private func installMenus() {
    let bar = NSMenu()
    let appMenu = NSMenu(title: "BentoPower")
    let appItem = NSMenuItem()
    bar.addItem(appItem)
    appItem.submenu = appMenu
    appMenu.addItem(
      withTitle: "About BentoPower",
      action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
    appMenu.addItem(.separator())
    appMenu.addItem(
      withTitle: "Hide BentoPower", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    appMenu.addItem(
      withTitle: "Quit BentoPower", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    let edit = NSMenu(title: "Edit")
    let editItem = NSMenuItem()
    bar.addItem(editItem)
    editItem.submenu = edit
    for (title, command, key) in [
      ("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
      ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"),
    ] {
      edit.addItem(withTitle: title, action: Selector(command), keyEquivalent: key)
    }
    let win = NSMenu(title: "Window")
    let winItem = NSMenuItem()
    bar.addItem(winItem)
    winItem.submenu = win
    win.addItem(
      withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    win.addItem(
      withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    win.addItem(.separator())
    win.addItem(withTitle: "Battery Management", action: #selector(battery), keyEquivalent: "1")
      .target = self
    win.addItem(withTitle: "Keep Awake", action: #selector(awake), keyEquivalent: "2").target = self
    NSApp.mainMenu = bar
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    menu.delegate = self
    item.menu = menu
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    func add(_ title: String, _ action: Selector?, _ tag: Int = 0) {
      let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      entry.target = self
      entry.tag = tag
    }
    add(model.sessionStatus, nil)
    if model.session != nil {
      if model.session?.deadline != nil { add("Extend by 15 minutes", #selector(extend)) }
      add("Stop Keep Awake", #selector(stop))
    } else if !model.pickingDownload {
      menu.addItem(.separator())
      add("Until a download finishes…", #selector(download))
      add("Until an app quits…", #selector(applicationTask))
      menu.addItem(.separator())
      add("Keep Awake on AC", nil)
      for (duration, title) in [
        (15, "15 minutes"), (30, "30 minutes"), (60, "1 hour"), (120, "2 hours"),
        (0, "Until stopped"),
      ] {
        add(title, #selector(quick(_:)), duration)
      }
    }
    menu.addItem(.separator())
    add("Keep Awake…", #selector(awake))
    add("Battery Management…", #selector(battery))
    menu.addItem(.separator())
    if agent.enabled { add("MCP on · Turn Off", #selector(stopAccess)) }
    add("Quit BentoPower", #selector(quit))
  }
  @objc func download() {
    guard model.session == nil else { return }
    model.draft.mode = .download
    awake()
    model.pickingDownload = true
  }
  @objc func applicationTask() {
    guard model.session == nil else { return }
    model.draft.mode = .application
    awake()
  }
  @objc func quick(_ sender: NSMenuItem) {
    guard model.session == nil else { return }
    let config = AwakeConfig(
      mode: sender.tag == 0 ? .unlimited : .timer, minutes: max(1, sender.tag))
    model.draft = config
    model.startSession(config)
    if !model.awake { awake() }
  }
  @objc func extend() { model.extendSession() }
  @objc func stop() { model.stopSession() }
  @objc func awake() {
    model.page = .keep
    present()
  }
  @objc func battery() {
    model.page = .plan
    present()
  }
  @objc func stopAccess() { agent.stop() }
  @objc func quit() { NSApp.terminate(nil) }
  private func present() {
    if window == nil { createWindow() }
    NSApp.unhide(nil)
    if window.isMiniaturized { window.deminiaturize(nil) }
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    present()
    return true
  }
  func windowWillClose(_ notification: Notification) {
    window.delegate = nil
    window.contentView = nil
    window = nil
    // A window close leaves the user-authorized session running until quit or Turn Off.
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  func applicationWillTerminate(_ notification: Notification) {
    model.stopSession()
    agent.stop()
  }
}
