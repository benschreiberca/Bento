import ApplicationServices
import SwiftUI

// Only an explicit local click can change an original. No MCP tool calls this code.
enum OriginalIcons {
  static let settings = URL(
    string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension")!
  static func uniqueIndex(for name: String, labels: [String]) -> Int? {
    let matches = labels.indices.filter { labels[$0] == name && !name.isEmpty }
    return matches.count == 1 ? matches.first : nil
  }
  private static func read(_ element: AXUIElement, _ key: String) -> AnyObject? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else {
      return nil
    }
    return value
  }
  // Match the Menu Bar pane and an unambiguous labelled switch. Never click by coordinate,
  // infer an unlabelled row from its neighbours, or change an unknown state.
  private static func switches() -> [(String, AXUIElement)] {
    guard AXIsProcessTrusted(),
      let settings = NSRunningApplication.runningApplications(
        withBundleIdentifier: "com.apple.systempreferences"
      ).first,
      settings.bundleURL?.resolvingSymlinksInPath().path
        == "/System/Applications/System Settings.app"
    else { return [] }
    let app = AXUIElementCreateApplication(settings.processIdentifier)
    AXUIElementSetMessagingTimeout(app, 0.35)
    guard let windows = read(app, kAXWindowsAttribute) as? [AXUIElement],
      let window = windows.first(where: {
        guard let title = read($0, kAXTitleAttribute) as? String else { return false }
        return ["Menu Bar", "System Settings", "Control Center"].contains(title)
      })
    else { return [] }
    var stack = [window]
    var seen = 0
    var found = [(String, AXUIElement)]()
    var correctSection = false
    let deadline = Date().addingTimeInterval(4)
    let visited = NSHashTable<AnyObject>(options: .strongMemory)
    while let element = stack.popLast(), seen < 3500, Date() < deadline {
      guard !visited.contains(element) else { continue }
      visited.add(element)
      seen += 1
      let role = read(element, kAXRoleAttribute) as? String
      if role == "AXCheckBox" || role == "AXSwitch" {
        let labels = [kAXTitleAttribute, kAXDescriptionAttribute].compactMap {
          read(element, $0) as? String
        }.filter { !$0.isEmpty }
        if let name = labels.first, Set(labels).count == 1 { found.append((name, element)) }
      } else if (role == "AXStaticText" || role == "AXHeading")
        && [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute].contains(where: {
          ["Allow in the Menu Bar", "Allow in Menu Bar"].contains(read(element, $0) as? String ?? "")
        })
      {
        correctSection = true
      } else if role != "AXToolbar" && role != "AXOutline" {
        stack += read(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
      }
    }
    return correctSection && stack.isEmpty ? found : []
  }

  static func apply(names: [String], show: Bool) -> [String: String] {
    let items = switches()
    var result = [String: String]()
    for name in names {
      guard let i = uniqueIndex(for: name, labels: items.map(\.0)),
        uniqueIndex(for: name, labels: names) != nil,
        let old = read(items[i].1, kAXValueAttribute) as? NSNumber, [0, 1].contains(old.intValue)
      else {
        result[name] = "Check in Settings"
        continue
      }
      let entry = items[i].1
      if old.boolValue != show {
        guard AXUIElementPerformAction(entry, kAXPressAction as CFString) == .success else {
          result[name] = "Check in Settings"
          continue
        }
        Thread.sleep(forTimeInterval: 0.15)
      }
      let confirmed = (read(entry, kAXValueAttribute) as? NSNumber)?.intValue == (show ? 1 : 0)
      result[name] = confirmed ? (show ? "Allowed" : "Off in Settings") : "Check in Settings"
    }
    return result
  }
}

private final class IconReviewState: ObservableObject {
  @Published var selected = Set<String>()
  @Published var result = [String: String]()
  @Published var busy = false
  @Published var trusted = AXIsProcessTrusted()
}

struct IconReview: View {
  @StateObject private var ui = IconReviewState()
  let group: BarGroup
  let apps: [BarApp]
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Original icons · \(group.name)").font(.title2.bold()).lineLimit(1)
      Text(
        "Open Menu Bar settings. Under “Allow in the Menu Bar”, turn off the apps you want to keep only in this dropdown. Turn them back on there to restore their icons."
      )
      Text(
        "These Mac settings persist after you quit BentoBar or remove a group. Some apps manage their icons in their own settings."
      ).foregroundStyle(.secondary)
      if ui.trusted {
        HStack {
          Button("Select All") { ui.selected = Set(apps.map(\.id)) }
          Button("Deselect All") { ui.selected.removeAll() }
        }.buttonStyle(.link).disabled(ui.busy)
      }
      List(apps) { app in
        HStack {
          Toggle(
            app.name,
            isOn: Binding(
              get: { ui.selected.contains(app.id) },
              set: {
                if $0 { ui.selected.insert(app.id) } else { ui.selected.remove(app.id) }
              })
          ).disabled(!ui.trusted || ui.busy)
          Spacer()
          Text(ui.result[app.name] ?? "").font(.callout).foregroundStyle(.secondary)
        }
      }.frame(height: 160)
      if ui.trusted {
        Text(
          "With Menu Bar settings open, BentoBar can try to change the selected switches. Only exact, unique labels are supported."
        ).font(.callout)
        HStack {
          Button("Hide Selected") { change(false) }
          Button("Restore Selected") { change(true) }
          if ui.busy { ProgressView().controlSize(.small) }
        }.disabled(ui.selected.isEmpty || ui.busy)
      } else {
        HStack {
          Text("Optional group controls need Accessibility.").foregroundStyle(.secondary)
          Link(
            "Accessibility Settings ↗",
            destination: URL(
              string:
                "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }.font(.callout)
      }
      HStack {
        Button("Open Menu Bar Settings…") { NSWorkspace.shared.open(OriginalIcons.settings) }
          .buttonStyle(.borderedProminent)
        Spacer()
        Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).disabled(ui.busy)
      }
    }.padding(22).frame(width: 520)
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      ) { _ in ui.trusted = AXIsProcessTrusted() }
  }
  private func change(_ show: Bool) {
    let names = apps.filter { ui.selected.contains($0.id) }.map(\.name)
    ui.busy = true
    Task {
      ui.result = await Task.detached { OriginalIcons.apply(names: names, show: show) }.value
      ui.busy = false
    }
  }
}
