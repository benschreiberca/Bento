import SwiftUI

@MainActor final class BarMenus: NSObject, ObservableObject, NSPopoverDelegate {
  private weak var model: BarModel?
  private var control: NSStatusItem?
  private var divider: NSStatusItem?
  private var panel: NSPopover?
  private weak var anchor: NSStatusBarButton?
  private weak var dividerCommand: NSMenuItem?
  private var slots: [NSStatusItem] = []
  private var showWindow: (() -> Void)?

  init(model: BarModel? = nil) {
    self.model = model
    super.init()
  }

  func connect(_ model: BarModel, show: @escaping () -> Void) {
    self.model = model
    showWindow = show
    model.changed = { [weak self] in self?.update() }
    let entry = NSMenuItem()
    NSApp.mainMenu?.addItem(entry)
    let section = NSMenu(title: "Menu Bar")
    entry.submenu = section
    let command = section.addItem(withTitle: "", action: #selector(toggleIcons), keyEquivalent: "h")
    command.keyEquivalentModifierMask = [.command, .shift]
    command.target = self
    section.autoenablesItems = false
    dividerCommand = command
    model.observeApps()
    update()
  }

  private func item(_ name: String) -> NSStatusItem {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.autosaveName = "BarTrail." + name
    item.isVisible = true
    return item
  }

  private func update() {
    guard let model else { return }
    let state = model.state
    if control == nil { control = item("Control") }
    control?.button?.image = BarStatusIcon.image(collapsed: state.collapsed)
    control?.button?.toolTip = "BentoBar"
    dividerCommand?.title = state.collapsed ? "Show Hidden Icons" : "Hide Icons Left of Divider"
    dividerCommand?.isEnabled = state.hasDivider
    bind(control?.button, group: nil)

    // Each position owns its status item. Reordering changes the contents of those slots.
    let groups = state.separateMenus
    while slots.count > groups.count {
      if slots.last?.button === anchor { panel?.close() }
      NSStatusBar.system.removeStatusItem(slots.removeLast())
    }
    while slots.count < groups.count { slots.append(item("Shortcut.\(slots.count)")) }
    for (slot, group) in zip(slots, groups.reversed()) {
      slot.button?.toolTip = group.name
      slot.button?.title = (state.style == .names || state.style == .both) ? group.name : ""
      slot.button?.image =
        (state.style == .icons || state.style == .both)
        ? BentoMark.menu(group.symbol, title: group.name) : nil
      slot.button?.imagePosition =
        state.style == .both ? .imageLeading : (state.style == .icons ? .imageOnly : .noImage)
      bind(slot.button, group: group)
    }
    if !state.hasDivider {
      if let divider {
        divider.length = 16
        NSStatusBar.system.removeStatusItem(divider)
        self.divider = nil
      }
      return
    }
    if divider == nil { divider = item("Divider") }
    // Width alone moves items to the left. BentoBar never reads or clicks other apps’ menus.
    divider?.length = state.collapsed ? 10_000 : 16
    divider?.button?.title = state.collapsed ? "" : "│"
    divider?.button?.target = self
    divider?.button?.action = #selector(toggleIcons)
    divider?.button?.toolTip =
      state.collapsed
      ? "Show hidden icons" : "Command-drag to position. Click to hide icons on the left."
  }

  private func fallback(_ state: BarState) -> NSMenu {
    let menu = NSMenu()
    if state.hasDivider {
      add(
        state.collapsed ? "Show Hidden Icons" : "Hide Icons Left of Divider", to: menu,
        action: #selector(toggleIcons))
    } else if !state.enabled {
      add("Enable BentoBar", to: menu, action: #selector(enable))
    }
    for group in state.style == .compact ? state.visibleGroups : [] {
      let row = NSMenuItem(title: group.name, action: nil, keyEquivalent: "")
      row.image = NSImage(systemSymbolName: group.symbol, accessibilityDescription: nil)
      row.submenu = shortcuts(group)
      menu.addItem(row)
    }
    if !menu.items.isEmpty { menu.addItem(.separator()) }
    add("Open BentoBar…", to: menu, action: #selector(show))
    add("Quit BentoBar", to: menu, action: #selector(quit))
    return menu
  }

  @discardableResult private func add(_ title: String, to menu: NSMenu, action: Selector)
    -> NSMenuItem
  {
    let row = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
    row.target = self
    return row
  }

  private func bind(_ button: NSStatusBarButton?, group: BarGroup?) {
    guard let button else { return }
    button.identifier = group.map { NSUserInterfaceItemIdentifier($0.id) }
    button.target = self
    button.action = #selector(clicked(_:))
    button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    button.setAccessibilityLabel(group?.name ?? "BentoBar")
  }

  @objc private func clicked(_ button: NSStatusBarButton) {
    guard let model else { return }
    let group = model.state.visibleGroups.first { $0.id == button.identifier?.rawValue }
    let wasOpen = panel?.isShown == true && anchor === button
    panel?.close()
    if NSApp.currentEvent?.type == .rightMouseUp
      || NSApp.currentEvent?.modifierFlags.contains(.control) == true
    {
      let menu = group.map { shortcuts($0) } ?? fallback(model.state)
      menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
      return
    }
    if wasOpen { return }
    if let group { model.widgetSelection = group.id }
    model.refreshRunning()
    model.scheduleDiscovery()
    anchor = button
    let panel = NSPopover()
    self.panel = panel
    panel.behavior = .transient
    panel.animates = false
    panel.delegate = self
    let layout = DashboardLayout.current(
      model.state.visibleGroups.count, screen: button.window?.screen)
    let widget = BarWidget(
      model: model, layout: layout, close: { [weak panel] in panel?.close() },
      edit: { [weak self] id in
        self?.model?.selection = id
        self?.showWindow?()
      })
    panel.contentViewController = NSHostingController(rootView: widget)
    panel.contentSize = layout.size
    panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
  }

  func popoverDidClose(_ notification: Notification) {
    guard let closed = notification.object as? NSPopover else { return }
    closed.contentViewController = nil
    guard panel === closed else { return }
    panel = nil
    anchor = nil
  }

  func shortcuts(_ group: BarGroup) -> NSMenu {
    let menu = NSMenu(title: group.name)
    let members = group.visibleMembers
    let count = members.filter { model?.running.contains($0.id) == true }.count
    menu.addItem(
      withTitle: "\(group.name)  ·  \(count) of \(members.count) running", action: nil,
      keyEquivalent: "")
    let options = NSMenu()
    for member in members {
      guard let app = model?.app(member.id) else {
        menu.addItem(withTitle: member.id + " (unavailable)", action: nil, keyEquivalent: "")
        continue
      }
      let active = model?.running.contains(app.id) == true
      let name =
        app.helper ? "Reveal \(app.name) in Finder" : (active ? "Show " : "Open ") + app.name
      let row = add(
        name, to: menu, action: app.helper ? #selector(reveal(_:)) : #selector(openApp(_:)))
      if active { row.state = .on }
      if active && !app.helper {
        add("Hide \(app.name) windows", to: options, action: #selector(hide(_:)))
          .representedObject = app.id
      }
      add("Reveal \(app.name) in Finder", to: options, action: #selector(reveal(_:)))
        .representedObject = app.id
      row.representedObject = app.id
      let image = NSWorkspace.shared.icon(forFile: app.url.path)
      image.size = NSSize(width: 16, height: 16)
      row.image = image
    }
    if members.isEmpty {
      menu.addItem(withTitle: "No visible shortcuts", action: nil, keyEquivalent: "")
    }
    menu.addItem(.separator())
    if !options.items.isEmpty {
      let more = menu.addItem(withTitle: "More Actions", action: nil, keyEquivalent: "")
      more.submenu = options
    }
    add("Edit Group…", to: menu, action: #selector(editGroup(_:))).representedObject = group.id
    return menu
  }

  @objc private func openApp(_ sender: NSMenuItem) {
    if let id = sender.representedObject as? String { model?.open(id) }
  }
  @objc private func reveal(_ sender: NSMenuItem) {
    if let id = sender.representedObject as? String { model?.reveal(id) }
  }
  @objc private func hide(_ sender: NSMenuItem) {
    if let id = sender.representedObject as? String { model?.hideWindows(id) }
  }
  @objc private func editGroup(_ sender: NSMenuItem) {
    model?.selection = sender.representedObject as? String
    showWindow?()
  }
  @objc private func toggleIcons() {
    guard let model else { return }
    model.perform("settings", ["collapsed": !model.state.collapsed])
  }
  @objc private func enable() { model?.perform("settings", ["enabled": true]) }
  @objc private func show() { showWindow?() }
  @objc private func quit() { NSApp.terminate(nil) }
}
