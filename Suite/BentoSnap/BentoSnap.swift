import SwiftUI

#if !SUITE_TESTS
  @main struct BentoSnapApp {
    @MainActor static func main() {
      _ = NSApplication.shared
      let model = WindowModel()
      let agent = SuiteAgent()
      let host = UtilityHost(title: "BentoSnap", size: NSSize(width: 940, height: 660)) {
        VStack(spacing: 0) {
          HStack(spacing: 0) {
            WindowSidebar(model: model)
            Divider()
            LayoutCatalog(model: model)
          }
          Divider()
          WindowStatusFooter(model: model, agent: agent)
        }
        .frame(minWidth: SuiteStyle.minimumWindow.width, minHeight: SuiteStyle.minimumWindow.height)
      }
      host.canUnload = { !agent.setup }
      host.onStart = { [model] host in
        agent.handler = { [weak model] name, args in
          model?.handle(name, args) ?? ["error": "Unavailable"]
        }
        model.start()
        host.setIcon(BentoMark.menu("rectangle.split.2x1", title: "BentoSnap"))
      }
      host.menu = { menu in
        model.refresh()
        menu.addItem(withTitle: model.status, action: nil, keyEquivalent: "").isEnabled = false
        if !model.message.isEmpty {
          menu.addItem(withTitle: model.message, action: nil, keyEquivalent: "").isEnabled = false
        }
        let toggle = UtilityCommand("Window Control") { model.setEnabled(!model.enabled) }
        toggle.state = model.enabled ? .on : .off
        menu.addItem(toggle)
        if !model.trusted {
          menu.addItem(UtilityCommand("Open Accessibility Settings…") { model.openAccessibility() })
        }
        menu.addItem(.separator())
        @MainActor func add(_ title: String, _ action: String) {
          var label = title
          if model.ready, let key = model.keys[action], key != "off",
            !model.conflicts.contains(action)
          {
            label += "    " + model.modifiers.symbols + key
          }
          menu.addItem(UtilityCommand(label, enabled: model.ready) { model.perform(action) })
        }
        for layout in WindowLayout.allCases {
          if [.topLeft, .firstThird, .maximize].contains(layout) { menu.addItem(.separator()) }
          add(layout.title, layout.rawValue)
        }
        add("Undo", "undo")
      }
      host.run()
    }
  }
#endif

private struct WindowStatusFooter: View {
  @ObservedObject var model: WindowModel
  let agent: SuiteAgent

  var body: some View {
    SuiteAgentFooter(agent: agent) {
      Circle().fill(model.ready ? Color.green : .secondary).frame(width: 7, height: 7)
      Text(model.status)
      if !model.message.isEmpty {
        Divider().frame(height: 13)
        Text(model.message).foregroundStyle(.secondary).help(model.message)
      }
    }
  }
}

private struct WindowSidebar: View {
  @ObservedObject var model: WindowModel

  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      BentoHomeButton()
      HStack {
        BentoAppBadge()
        Text("BentoSnap").font(.title2.bold())
      }
      Toggle("Window control", isOn: Binding(get: { model.enabled }, set: model.setEnabled))
        .toggleStyle(.switch).font(.headline).frame(maxWidth: .infinity, alignment: .leading)
      Divider()
      VStack(alignment: .leading, spacing: 9) {
        Label("Accessibility", systemImage: model.trusted ? "checkmark.circle.fill" : "lock.fill")
          .font(.headline).foregroundStyle(model.trusted ? Color.green : .primary)
        Text(
          model.trusted
            ? "Access granted on this Mac."
            : "Allow BentoSnap to move and resize windows in System Settings."
        )
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        if !model.trusted {
          Button("Open Accessibility Settings…") { model.openAccessibility() }
            .buttonStyle(.borderedProminent)
        }
      }
      Divider()
      VStack(alignment: .leading, spacing: 9) {
        Text("Shortcut modifiers").font(.headline)
        Picker(
          "Shortcut modifiers",
          selection: Binding(
            get: { model.modifiers }, set: { model.configure($0, model.keys) }
          )
        ) {
          ForEach(WindowModifiers.allCases, id: \.self) { flags in
            Text(flags.symbols).tag(flags)
          }
        }.labelsHidden().frame(maxWidth: .infinity)
        Text(
          model.conflicts.isEmpty
            ? "Choose a different combination if you also use Rectangle."
            : "Another app may be using the marked shortcuts. Change a key or the modifiers."
        )
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        if !model.conflicts.isEmpty {
          Button("Retry Shortcuts") { model.updateShortcuts() }
        }
      }
      Spacer(minLength: 0)
      Button("Restore Default Shortcuts") {
        model.configure(.controlOptionCommand, WindowShortcuts.defaults)
      }
      .buttonStyle(.link)
    }
    .padding(SuiteStyle.inset)
    .frame(width: SuiteStyle.sidebar).frame(maxHeight: .infinity, alignment: .top)
    .background(.bar)
  }
}

private struct LayoutCatalog: View {
  @ObservedObject var model: WindowModel

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        VStack(alignment: .leading, spacing: 5) {
          Text("Window layouts").font(.title.bold())
          Text(
            "Focus a window in another app, then use a shortcut or the BentoSnap menu bar icon."
          )
          .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        section("Halves", [.left, .right, .top, .bottom])
        section("Quarters", [.topLeft, .topRight, .bottomLeft, .bottomRight])
        section("Thirds", [.firstThird, .middleThird, .lastThird])
        section("Size & position", [.maximize, .center, nil])
      }
      .padding(SuiteStyle.inset)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private func section(_ title: String, _ items: [WindowLayout?]) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      Text(title).font(.headline)
      LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 5) {
        ForEach(items, id: \.self) { layout in
          ShortcutRow(model: model, layout: layout)
        }
      }
      .padding(.vertical, 7).padding(.horizontal, 12).modifier(SuiteSurface())
    }
  }
}

private struct ShortcutRow: View {
  @ObservedObject var model: WindowModel
  let layout: WindowLayout?
  private var action: String { layout?.rawValue ?? "undo" }
  private var title: String { layout?.title ?? "Undo" }

  var body: some View {
    HStack(spacing: 7) {
      if let layout {
        LayoutPreview(layout: layout)
      } else {
        Image(systemName: "arrow.uturn.backward").foregroundStyle(Color.accentColor).frame(
          width: 33)
      }
      Text(title).lineLimit(1)
      Spacer(minLength: 0)
      if model.conflicts.contains(action) {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
          .help("Shortcut unavailable. Choose another key or modifier combination.")
      }
      if model.keys[action] != "off" {
        Text(model.modifiers.symbols).foregroundStyle(.secondary).font(.callout)
      }
      ShortcutButton(model: model, action: action, title: title).frame(width: 57, height: 24)
    }.frame(height: 36)
  }
}

// Materialize the choices only for the row being edited. The native button handles
// keyboard activation and anchors the menu even when the pointer is elsewhere.
private struct ShortcutButton: NSViewRepresentable {
  @ObservedObject var model: WindowModel
  let action: String
  let title: String

  func makeNSView(context: Context) -> NSButton {
    let button = NSButton(
      title: "", target: context.coordinator, action: #selector(Coordinator.choose(_:)))
    button.bezelStyle = .rounded
    return button
  }

  func updateNSView(_ button: NSButton, context: Context) {
    context.coordinator.row = self
    let key = model.keys[action] ?? "off"
    button.title = (key == "off" ? "Off" : key) + " ⌄"
    button.setAccessibilityLabel(title + ", " + key)
  }

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  @MainActor final class Coordinator: NSObject {
    var row: ShortcutButton
    init(_ row: ShortcutButton) { self.row = row }

    @objc func choose(_ button: NSButton) {
      let menu = NSMenu()
      menu.autoenablesItems = false
      let model = row.model
      let action = row.action
      for key in WindowShortcuts.choices {
        let selected = model.keys[action] == key
        let allowed = key == "off" || selected || !model.keys.values.contains(key)
        let option = UtilityCommand(key == "off" ? "Off" : key, enabled: allowed) {
          var keys = model.keys
          keys[action] = key
          model.configure(model.modifiers, keys)
        }
        option.state = selected ? .on : .off
        menu.addItem(option)
      }
      menu.popUp(positioning: menu.items.first { $0.state == .on }, at: .zero, in: button)
    }
  }
}

private struct LayoutPreview: View {
  let layout: WindowLayout

  var body: some View {
    let area = CGRect(x: 0, y: 0, width: 29, height: 18)
    let tile = layout.frame(in: area, current: CGRect(x: 0, y: 0, width: 17, height: 10))
    ZStack(alignment: .topLeading) {
      RoundedRectangle(cornerRadius: 4).stroke(.secondary.opacity(0.5), lineWidth: 1)
      RoundedRectangle(cornerRadius: 2).fill(Color.accentColor.gradient)
        .frame(width: tile.width, height: tile.height)
        .offset(x: tile.minX + 2, y: tile.minY + 2)
    }
    .frame(width: 33, height: 22).accessibilityHidden(true)
  }
}
