import AppKit
import Combine

struct BarApp: Identifiable {
  let id: String
  let name: String
  let url: URL

  var helper: Bool {
    let info = Bundle(url: url)?.infoDictionary
    return (info?["LSBackgroundOnly"] as? Bool == true) || name.hasSuffix(" URL Handler")
  }

  func matches(_ search: String) -> Bool {
    search.isEmpty || name.localizedCaseInsensitiveContains(search)
      || id.localizedCaseInsensitiveContains(search)
  }

  static func siblings(in folder: URL) -> [BarApp] {
    let expected = [
      "Bento Launcher": "local.trail.Trail", "BentoPower": "local.bento.BentoPower",
      "BentoClean": "local.apptrail.Uninstaller",
      "BentoClip": "local.trail.ClipTrail", "BentoSnap": "local.trail.WindowTrail",
    ]
    return expected.compactMap { name, id in
      let url = folder.appendingPathComponent(name + ".app")
      guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
        values.isDirectory == true, values.isSymbolicLink != true,
        let bundle = Bundle(url: url), bundle.bundleIdentifier == id,
        let executable = bundle.executableURL,
        FileManager.default.isExecutableFile(atPath: executable.path),
        executable.resolvingSymlinksInPath().path.hasPrefix(
          url.resolvingSymlinksInPath().path + "/Contents/MacOS/")
      else { return nil }
      return BarApp(id: id, name: name, url: url)
    }
  }

  static func installed() -> [BarApp] {
    let fm = FileManager.default
    var found: [String: BarApp] = [:]
    func inspect(_ folder: URL, depth: Int) {
      let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]
      let urls = try? fm.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
      for url in urls ?? [] {
        guard let values = try? url.resourceValues(forKeys: keys), values.isDirectory == true,
          values.isSymbolicLink != true
        else { continue }
        if url.pathExtension.lowercased() == "app" {
          guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier, !id.isEmpty,
            bundle.executableURL != nil, found[id] == nil
          else { continue }
          found[id] = BarApp(id: id, name: url.deletingPathExtension().lastPathComponent, url: url)
        } else if depth > 0 && values.isPackage != true {
          inspect(url, depth: depth - 1)
        }
      }
    }
    for root in [
      URL(fileURLWithPath: "/System/Applications"), URL(fileURLWithPath: "/Applications"),
      fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
    ] {
      inspect(root, depth: 1)
    }
    for app in siblings(in: Bundle.main.bundleURL.deletingLastPathComponent()) {
      found[app.id] = app
    }
    return found.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }
}

struct BarMember: Codable, Equatable, Identifiable {
  let id: String
  var visible = true
  var pinned: Bool?
}

struct BarGroup: Codable, Equatable, Identifiable {
  static let symbols = [
    "folder", "star", "briefcase", "music.note", "hammer", "bubble.left.and.bubble.right",
    "gamecontroller", "camera", "heart", "globe", "book", "bolt",
  ]
  var id = UUID().uuidString
  var name: String
  var symbol = "folder"
  var visible = true
  var members: [BarMember] = []
  enum Layout: String, Codable { case tiles, rows }
  var layout: Layout?
  var effectiveLayout: Layout { layout ?? .rows }
  var widget: WidgetKind?
  var visibleMembers: [BarMember] { members.filter(\.visible) }
}

struct BarState: Codable, Equatable {
  enum Style: String, Codable, CaseIterable { case compact, names, icons, both }
  var enabled = true
  var collapsed = false
  var delay = 0
  var useDivider: Bool?
  var hasDivider: Bool { enabled && (useDivider == true || collapsed || delay > 0) }
  var style = Style.compact
  var autoGroup: Bool?
  var inboxID: String?
  var excluded: Set<String>?
  var groups: [BarGroup] = []
  var visibleGroups: [BarGroup] { enabled ? groups.filter(\.visible) : [] }
  var separateMenus: [BarGroup] { style == .compact ? [] : visibleGroups }

  // Never start with an expanded spacer that might cover the new group menus.
  enum CodingKeys: String, CodingKey { case enabled, delay, style, groups, useDivider, autoGroup, inboxID, excluded }
}

@MainActor final class BarModel: ObservableObject {
  private static let key = "BarTrail.settings.v1"
  private let defaults: UserDefaults?
  @Published private(set) var state: BarState
  @Published var apps: [BarApp]
  @Published var selection: String?
  @Published var widgetSelection: String?
  @Published var notice: String?
  @Published var running: Set<String> = []
  private var observations = Set<AnyCancellable>()
  private var watcher: AnyCancellable?
  private var discovery: Task<Void, Never>?
  var changed: (() -> Void)?
  private var autoHide: Task<Void, Never>?

  init(apps: [BarApp] = [], defaults: UserDefaults? = nil) {
    self.apps = apps
    self.defaults = defaults
    state =
      defaults?.data(forKey: Self.key).flatMap {
        try? JSONDecoder().decode(BarState.self, from: $0)
      } ?? BarState()
  }

  func app(_ id: String) -> BarApp? { apps.first { $0.id == id } }

  func observeApps() {
    guard observations.isEmpty else { return }
    let center = NSWorkspace.shared.notificationCenter
    for event in [
      NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
    ] {
      center.publisher(for: event).receive(on: RunLoop.main).sink { [weak self] _ in
        self?.refreshRunning()
        self?.scheduleDiscovery(delay: 1)
      }.store(in: &observations)
    }
    refreshRunning()
    scheduleDiscovery()
  }

  func scheduleDiscovery(delay: Double = 0) {
    discovery?.cancel()
    guard state.enabled && state.autoGrouping else {
      watcher = nil
      return
    }
    discovery = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(delay)) } catch { return }
      guard let self, !Task.isCancelled else { return }
      self.watcher = MenuDiscovery.watch { [weak self] in self?.scheduleDiscovery(delay: 0.7) }
      self.refreshRunning()
      let active = self.running
      let known = Set(self.apps.map(\.id))
      let newlyInstalled = NSWorkspace.shared.runningApplications.compactMap { process -> BarApp? in
        guard let id = process.bundleIdentifier, !known.contains(id), MenuDiscovery.eligible(id),
          let url = process.bundleURL, url.pathExtension == "app",
          !url.path.contains(".app/Contents/"), process.activationPolicy != .prohibited,
          Bundle(url: url)?.bundleIdentifier == id
        else { return nil }
        return BarApp(id: id, name: url.deletingPathExtension().lastPathComponent, url: url)
      }
      let candidates = active.intersection(known.union(newlyInstalled.map(\.id)))
      let matches = await Task.detached(priority: .utility) { MenuDiscovery.matches(candidates) }.value
      guard !Task.isCancelled else { return }
      for app in newlyInstalled where matches.contains(app.id) && self.app(app.id) == nil {
        self.apps.append(app)
      }
      self.capture(matches)
      // An app may publish its first item well after its launch notification,
      // especially before MenuBarAgent has created the positions file.
      if self.watcher == nil && delay < 5 { self.scheduleDiscovery(delay: 8) }
    }
  }

  func capture(_ ids: Set<String>) {
    var next = state
    next.include(apps.filter { ids.contains($0.id) && MenuDiscovery.eligible($0.id) }.map(\.id))
    if next != state { save(next) }
  }

  private func save(_ next: BarState) {
    state = next
    if let defaults, let data = try? JSONEncoder().encode(next) {
      defaults.set(data, forKey: Self.key)
    }
    changed?()
  }

  func refreshRunning() {
    let active = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    if running != active {
      running = active
    }
  }

  func open(_ id: String) {
    guard let app = app(id), !app.helper,
      Bundle(url: app.url)?.bundleIdentifier == id,
      FileManager.default.fileExists(atPath: app.url.path)
    else {
      notice = "This shortcut cannot open a window. Refresh the app list or choose the main app."
      return
    }
    notice = nil
    if id == BentoBundle.launcher.identifier {
      BentoHomeButton.goHome()
      return
    }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = true
    NSWorkspace.shared.openApplication(at: app.url, configuration: config) {
      [weak self] instance, error in
      Task { @MainActor in
        if let error {
          self?.notice = error.localizedDescription
          NSAlert(error: error).runModal()
          return
        }
        if let instance {
          if instance.isHidden { instance.unhide() }
          instance.activate(options: [.activateAllWindows])
        }
        self?.refreshRunning()
      }
    }
  }

  func reveal(_ id: String) {
    if let app = app(id) { NSWorkspace.shared.activateFileViewerSelecting([app.url]) }
  }

  func hideWindows(_ id: String) {
    NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.hide()
  }

  func status() -> Object {
    let groups: [Object] = state.groups.enumerated().map { index, group in
      let members: [Object] = group.members.enumerated().map { i, member in
        let item = app(member.id)
        return [
          "bundleID": member.id, "visible": member.visible, "name": item?.name ?? member.id,
          "pinned": member.pinned == true, "available": item != nil, "position": i + 1,
        ]
      }
      return [
        "layout": group.effectiveLayout.rawValue, "widget": group.widgetKind.rawValue,
        "widgetSetting": group.widget?.rawValue ?? "auto",
        "groupID": group.id, "name": group.name, "symbol": group.symbol, "visible": group.visible,
        "position": index + 1, "members": members,
      ]
    }
    return [
      "enabled": state.enabled, "autoGroup": state.autoGrouping, "divider": state.hasDivider, "collapsed": state.collapsed,
      "delay": state.delay,
      "style": state.style.rawValue, "groups": groups, "symbols": BarGroup.symbols,
    ]
  }

  @discardableResult func perform(_ action: String, _ args: Object) -> Object {
    let result = handle("bentobar_" + action, args)
    notice = result["error"] as? String
    return result
  }

  private func scheduleHide() {
    autoHide?.cancel()
    guard state.enabled, !state.collapsed, (1...120).contains(state.delay) else { return }
    let delay = state.delay
    autoHide = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(delay)) } catch { return }
      guard !Task.isCancelled else { return }
      self?.perform("settings", ["collapsed": true])
    }
  }

  func handle(_ name: String, _ args: Object) -> Object {
    guard let tool = utilityTools.first(where: { $0.name == name }),
      tool.accepts(args)
    else { return ["error": "Unknown action or invalid arguments."] }
    var next = state
    var result: Object = ["ok": true]
    func validName(_ raw: String, excluding id: String? = nil) -> String? {
      let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      guard (1...24).contains(value.count), value.utf8.count <= 160,
        value.rangeOfCharacter(from: .controlCharacters) == nil,
        !next.groups.contains(where: {
          $0.id != id && $0.name.localizedCaseInsensitiveCompare(value) == .orderedSame
        })
      else { return nil }
      return value
    }
    let invalidName: Object = ["error": "Choose a unique name of 1 to 24 characters."]
    switch name {
    case "bentobar_status": return status()
    case "bentobar_apps":
      let search = args["search"] as? String ?? ""
      return [
        "apps": apps.filter { $0.matches(search) }.map { ["bundleID": $0.id, "name": $0.name] }
      ]
    case "bentobar_settings":
      guard !args.isEmpty else { return ["error": "Choose at least one setting."] }
      if let value = args["autoGroup"] as? Bool { next.autoGroup = value }
      if let value = args["enabled"] as? Bool {
        next.enabled = value
        if !value { next.collapsed = false }
      }
      if let value = args["divider"] as? Bool {
        next.useDivider = value
        if !value {
          next.collapsed = false
          next.delay = 0
        }
      }
      if let value = args["collapsed"] as? Bool {
        next.useDivider = true
        guard next.enabled || !value else {
          return ["error": "Enable BentoBar before hiding icons."]
        }
        next.collapsed = value
      }
      if let delay = args["delay"] as? Int {
        guard (0...120).contains(delay) else {
          return ["error": "Use a delay from 0 to 120 seconds."]
        }
        next.delay = delay
      }
      if let value = args["style"] as? String {
        guard let style = BarState.Style(rawValue: value) else {
          return ["error": "Choose compact, names, icons or both."]
        }
        next.style = style
      }
    case "bentobar_create_group":
      guard next.groups.count < 24 else { return ["error": "You can have up to 24 groups."] }
      guard let name = validName(args["name"] as? String ?? "") else { return invalidName }
      let group = BarGroup(
        name: name, symbol: BarGroup.symbols[next.groups.count % BarGroup.symbols.count])
      next.groups.append(group)
      result["groupID"] = group.id
    default:
      guard let id = args["groupID"] as? String,
        let index = next.groups.firstIndex(where: { $0.id == id })
      else { return ["error": "Group not found."] }
      var group = next.groups[index]
      let bundleID = args["bundleID"] as? String ?? ""
      let isInbox = index == next.inbox
      if isInbox { next.inboxID = id }
      switch name {
      case "bentobar_delete_group":
        if isInbox {
          next.inboxID = nil
          next.autoGroup = false
        }
        next.groups.remove(at: index)
      case "bentobar_edit_group":
        guard args.count > 1 else { return ["error": "Choose a group setting."] }
        if let raw = args["name"] as? String {
          guard let value = validName(raw, excluding: id) else { return invalidName }
          group.name = value
        }
        if let raw = args["layout"] as? String {
          guard let layout = BarGroup.Layout(rawValue: raw) else {
            return ["error": "Choose tiles or rows."]
          }
          group.layout = layout
        }
        if let widget = args["widget"] as? String {
          if widget == "auto" {
            group.widget = nil
          } else if let kind = WidgetKind(rawValue: widget) {
            group.widget = kind
          } else {
            return ["error": "Choose auto, apps, network or utilities."]
          }
        }
        if let symbol = args["symbol"] as? String {
          guard BarGroup.symbols.contains(symbol) else {
            return ["error": "Choose a symbol listed in status."]
          }
          group.symbol = symbol
        }
        if let visible = args["visible"] as? Bool { group.visible = visible }
        let position = args["position"] as? Int ?? index + 1
        guard (1...next.groups.count).contains(position) else {
          return ["error": "Invalid group position."]
        }
        next.groups.remove(at: index)
        next.groups.insert(group, at: position - 1)
      case "bentobar_add_app":
        guard app(bundleID) != nil else { return ["error": "Choose an installed app."] }
        guard !group.members.contains(where: { $0.id == bundleID }) else {
          return ["error": "This shortcut is already in the group."]
        }
        next.excluded?.remove(bundleID)
        next.groups[index].members.append(BarMember(id: bundleID))
      case "bentobar_edit_app", "bentobar_remove_app":
        guard let i = group.members.firstIndex(where: { $0.id == bundleID }) else {
          return ["error": "Shortcut not found."]
        }
        var member = next.groups[index].members.remove(at: i)
        if name == "bentobar_edit_app" {
          guard args.count > 2 else {
            return ["error": "Choose pinning, visibility or a new position."]
          }
          if let pinned = args["pinned"] as? Bool { member.pinned = pinned }
          if let visible = args["visible"] as? Bool { member.visible = visible }
          let position = args["position"] as? Int ?? i + 1
          guard (1...group.members.count).contains(position) else {
            return ["error": "Invalid shortcut position."]
          }
          next.groups[index].members.insert(member, at: position - 1)
        } else {
          next.excluded = (next.excluded ?? []).union([bundleID])
        }
      default: return ["error": "Unknown action."]
      }
    }
    if next.separateMenus.count > state.separateMenus.count && args["collapsed"] == nil {
      next.collapsed = false
    }
    let resetTimer =
      next.delay != state.delay || next.enabled != state.enabled
      || next.collapsed != state.collapsed || args["collapsed"] != nil
    let refresh = state.autoGrouping != next.autoGrouping || state.enabled != next.enabled
    save(next)
    if refresh && !observations.isEmpty { scheduleDiscovery() }
    if resetTimer { scheduleHide() }
    return result
  }
}
