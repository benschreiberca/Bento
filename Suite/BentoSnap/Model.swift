import AppKit
import ApplicationServices
import Combine

@MainActor final class WindowModel: ObservableObject {
  @Published private(set) var trusted = false
  @Published private(set) var enabled: Bool
  @Published private(set) var modifiers: WindowModifiers
  @Published private(set) var keys: [String: String]
  @Published private(set) var conflicts = Set<String>()
  @Published private(set) var message = ""

  private let defaults: UserDefaults
  private let shortcuts = WindowShortcuts()
  private let control = WindowControl()
  private var monitor: AnyCancellable?

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    enabled = defaults.bool(forKey: "windowControl")
    modifiers =
      WindowModifiers(rawValue: defaults.string(forKey: "modifiers") ?? "") ?? .controlOptionCommand
    if let saved = defaults.dictionary(forKey: "keys") as? [String: String], Self.valid(saved) {
      keys = saved
    } else {
      keys = WindowShortcuts.defaults
    }
    shortcuts.onAction = { [weak self] action in _ = self?.perform(action) }
  }

  private static func valid(_ keys: [String: String]) -> Bool {
    let active = keys.values.filter { $0 != "off" }
    return keys.keys == WindowShortcuts.defaults.keys && Set(active).count == active.count
      && active.allSatisfy { WindowShortcuts.codes[$0] != nil }
  }

  func start() {
    refresh()
    guard monitor == nil else { return }
    monitor = Timer.publish(every: 3, tolerance: 0.3, on: .main, in: .common).autoconnect().sink { [weak self] _ in
      self?.refresh()
    }
  }

  func refresh() {
    let allowed = AXIsProcessTrusted()
    if allowed != trusted {
      trusted = allowed
      updateShortcuts()
    }
  }

  func openAccessibility() {
    let options =
      [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    _ = AXIsProcessTrustedWithOptions(options)
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    {
      NSWorkspace.shared.open(url)
    }
  }

  var ready: Bool { enabled && trusted }
  var status: String {
    if !enabled { return "Window control off" }
    if !trusted { return "Accessibility needed" }
    if !conflicts.isEmpty { return "\(conflicts.count) shortcuts unavailable" }
    return "\(keys.values.filter { $0 != "off" }.count) shortcuts active"
  }

  func setEnabled(_ value: Bool) {
    enabled = value
    defaults.set(value, forKey: "windowControl")
    updateShortcuts()
  }

  func updateShortcuts() {
    message = ""
    if ready {
      conflicts = shortcuts.register(keys, modifiers: modifiers)
    } else {
      shortcuts.stop()
      conflicts = []
    }
  }

  func configure(_ newModifiers: WindowModifiers, _ newKeys: [String: String]) {
    guard Self.valid(newKeys) else {
      message = "Choose an unused key."
      return
    }
    modifiers = newModifiers
    keys = newKeys
    defaults.set(modifiers.rawValue, forKey: "modifiers")
    defaults.set(keys, forKey: "keys")
    updateShortcuts()
  }

  @discardableResult func perform(_ action: String) -> Object {
    guard action == "undo" || WindowLayout(rawValue: action) != nil else {
      return ["error": "Unknown layout."]
    }
    refresh()
    guard ready else { return ["error": status] }
    let layout = WindowLayout(rawValue: action)
    if let error = control.run(layout) {
      message = error
      return ["error": error]
    }
    message = layout?.title ?? "Window restored"
    return ["ok": true]
  }

  func handle(_ name: String, _ args: Object) -> Object {
    guard let tool = utilityTools.first(where: { $0.name == name }), tool.accepts(args) else {
      return ["error": "Invalid tool or arguments."]
    }
    switch name {
    case "bentosnap_status":
      refresh()
      return [
        "enabled": enabled, "accessibility": trusted, "modifiers": modifiers.rawValue,
        "keys": keys, "unavailable": conflicts.sorted(),
      ]
    case "bentosnap_layouts":
      return [
        "layouts": WindowLayout.allCases.map {
          ["id": $0.rawValue, "title": $0.title, "key": keys[$0.rawValue] ?? "off"]
        }, "undo": keys["undo"] ?? "off", "choices": WindowShortcuts.choices,
      ]
    case "bentosnap_settings":
      guard !args.isEmpty,
        let next = WindowModifiers(rawValue: (args["modifiers"] as? String) ?? modifiers.rawValue)
      else { return ["error": "Choose supported modifiers or a layout and key."] }
      var proposed = keys
      if args["layout"] != nil || args["key"] != nil {
        guard let action = args["layout"] as? String, let key = args["key"] as? String,
          proposed[action] != nil
        else { return ["error": "Provide a valid layout and key."] }
        proposed[action] = key
      }
      guard Self.valid(proposed) else { return ["error": "Choose an unused, supported key."] }
      configure(next, proposed)
      return ["ok": true, "unavailable": conflicts.sorted()]
    case "bentosnap_apply":
      guard let id = args["layout"] as? String, let layout = WindowLayout(rawValue: id) else {
        return ["error": "Unknown layout."]
      }
      return perform(layout.rawValue)
    case "bentosnap_undo": return perform("undo")
    default: return ["error": "Unknown tool."]
    }
  }
}
