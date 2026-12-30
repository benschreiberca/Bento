import AppKit

@main struct BentoBarTests {
  @MainActor static func main() async throws {
    let mark = BarStatusIcon.image(collapsed: false)
    let collapsed = BarStatusIcon.image(collapsed: true)
    precondition(!mark.isTemplate && !collapsed.isTemplate)
    precondition(mark.size.width > 23 && mark.size.height > 18 && mark.size.height <= 22)
    precondition(mark.size == collapsed.size && mark.tiffRepresentation != collapsed.tiffRepresentation)
    precondition(mark === BarStatusIcon.image(collapsed: false))
    let fm = FileManager.default
    let root = Bundle.main.bundleURL.appendingPathComponent("bar-Suite-" + UUID().uuidString)
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }
    func sibling(_ name: String, id: String) throws {
      let contents = root.appendingPathComponent(name + ".app/Contents")
      let binary = contents.appendingPathComponent("MacOS/" + name)
      try fm.createDirectory(
        at: binary.deletingLastPathComponent(), withIntermediateDirectories: true)
      let info = [
        "CFBundleIdentifier": id, "CFBundleExecutable": name, "CFBundlePackageType": "APPL",
      ]
      try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        .write(to: contents.appendingPathComponent("Info.plist"))
      try Data().write(to: binary)
      try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
    }
    try sibling("Bento Launcher", id: "local.trail.Trail")
    try sibling("BentoClean", id: "wrong.identifier")
    try sibling("Other", id: "local.trail.ClipTrail")
    try fm.createSymbolicLink(
      at: root.appendingPathComponent("BentoClip.app"),
      withDestinationURL: root.appendingPathComponent("Other.app"))
    let siblings = BarApp.siblings(in: root)
    precondition(siblings.map(\.id) == ["local.trail.Trail"])
    let catalog = [
      BarApp(id: "test.A", name: "Amber", url: URL(fileURLWithPath: "/fake/Amber.app")),
      BarApp(id: "test.B", name: "Blue", url: URL(fileURLWithPath: "/fake/Blue.app")),
    ]
    let owners = MenuDiscovery.owners([
      "status:com.FluidApp.app::Item-0", "status:com.knollsoft.Rectangle::Item-0",
      "status:com.knollsoft.Rectangle::Item-1", "status:local.trail.ClipTrail::I",
      "status:local.bento.BentoPower::I", "status:local.apptrail.Uninstaller::Item-0",
      "status:com.apple.clock::time", "status:bogus", "control:foo::bar", "status:::",
    ])
    precondition(owners == ["com.FluidApp.app", "com.knollsoft.Rectangle"])
    precondition(MenuDiscovery.recorded("com.loom.desktop.native", in: ["com.loom.desktop"]))
    precondition(!MenuDiscovery.recorded("com.loom.desktop.helper", in: ["com.loom.desktop"]))
    precondition(BarState().style == .compact)
    let suite = "bar-test-" + UUID().uuidString
    let store = UserDefaults(suiteName: suite)!
    defer { store.removePersistentDomain(forName: suite) }
    let legacy = #"{"enabled":true,"style":"names","delay":0,"groups":[{"id":"g","name":"Menu Bar","symbol":"star","visible":true,"members":[{"id":"test.A","visible":false,"pinned":true}]}]}"#
    store.set(Data(legacy.utf8), forKey: "BarTrail.settings.v1")
    let auto = BarModel(apps: catalog, defaults: store)
    auto.capture(["test.A", "test.B", "unknown"])
    auto.capture(["test.B"])
    precondition(auto.state.style == .names && auto.state.groups.count == 1)
    precondition(auto.state.groups[0].members == [
      BarMember(id: "test.A", visible: false, pinned: true), BarMember(id: "test.B")])
    auto.perform("edit_group", ["groupID": "g", "name": "Tray"])
    auto.perform("remove_app", ["groupID": "g", "bundleID": "test.B"])
    let reopened = BarModel(apps: catalog, defaults: store)
    reopened.capture(["test.B"])
    precondition(reopened.state.groups.count == 1 && reopened.state.groups[0].members.count == 1)
    reopened.perform("delete_group", ["groupID": "g"])
    reopened.capture(["test.A"])
    precondition(reopened.state.groups.isEmpty && !reopened.state.autoGrouping)
    let fresh = BarModel(apps: catalog)
    fresh.perform("settings", ["autoGroup": false])
    fresh.capture(["test.A"])
    precondition(fresh.state.groups.isEmpty)
    fresh.perform("settings", ["autoGroup": true])
    fresh.capture(["test.A"])
    precondition(fresh.state.groups.first?.name == "Menu Bar")
    fresh.perform("settings", ["enabled": false])
    fresh.capture(["test.B"])
    precondition(fresh.state.groups[0].members.count == 1)
    let model = BarModel(apps: catalog)
    var exercised = Set<String>()
    @MainActor @discardableResult func apply(
      _ command: String, _ args: Object = [:], reject: Bool = false
    ) -> Object {
      let before = model.state
      let name = "bentobar_" + command
      exercised.insert(name)
      let answer = model.handle(name, args)
      precondition(JSONSerialization.isValidJSONObject(answer))
      precondition((answer["error"] != nil) == reject, "\(command) \(args) => \(answer)")
      if reject { precondition(before == model.state, "Invalid edits must be atomic") }
      return answer
    }
    precondition(!model.state.hasDivider)
    precondition(OriginalIcons.uniqueIndex(for: "Amber", labels: ["Amber Beta", "Amber"]) == 1)
    precondition(OriginalIcons.uniqueIndex(for: "Amber", labels: ["Amber", "Amber"]) == nil)
    precondition(OriginalIcons.uniqueIndex(for: "Amber", labels: ["Amber Beta"]) == nil)
    let before = TrafficSample(time: 7, links: ["en0": (400, 100), "en2": (50, 80)])
    let after = TrafficSample(time: 9, links: ["en0": (700, 300), "en1": (80000, 20000)])
    precondition(after.rate(since: before) == TransferRate(down: 150, up: 100))
    precondition(before.rate(since: after) == nil)
    precondition(TrafficSample(time: 8, links: ["en0": (15, 50)]).rate(since: before) == nil)
    precondition(TrafficSample(time: 9, links: [:]).rate(since: before) == nil)
    precondition(BarGroup(name: "Network").widgetKind == .network)
    precondition(BarGroup(name: "Utilities").widgetKind == .utilities)
    precondition(BarGroup(name: "Music").widgetKind == .apps)
    let wide = DashboardLayout(count: 7, available: CGSize(width: 1470, height: 923))
    precondition(wide.columns == 7 && wide.rows == 1 && wide.size.width > 900)
    let small = DashboardLayout(count: 7, available: CGSize(width: 900, height: 700))
    precondition(small.columns == 4 && small.rows == 2)
    let full = DashboardLayout(count: 24, available: CGSize(width: 1024, height: 720))
    precondition(full.columns == 6 && full.rows == 4)
    for count in 1...24 {
      let layout = DashboardLayout(count: count, available: CGSize(width: 1024, height: 720))
      precondition(layout.columns * layout.rows >= count && layout.size.width <= 976)
      precondition(layout.size.height - layout.overviewHeight > 260)
    }
    let now = Date()
    let reading = AppReading(
      started: now.addingTimeInterval(-3720), bytes: nil, hidden: false, frontmost: false)
    precondition(reading.duration(now: now) == "1h 2m")
    let demand = DashboardDemand(groups: [
      BarGroup(name: "Network", members: [BarMember(id: "A"), BarMember(id: "B", visible: false)]),
      BarGroup(name: "Utilities", members: [BarMember(id: "A")]),
      BarGroup(name: "Hidden", visible: false, members: [BarMember(id: "C")]),
    ])
    precondition(demand.ids == ["A"] && demand.network && demand.utilities)
    let focusGroup = BarGroup(name: "Focus", members: [BarMember(id: "B")])
    let other = BarGroup(name: "Network", members: [BarMember(id: "A")])
    let demandForBoth = DashboardDemand(groups: [other, focusGroup])
    precondition(demandForBoth.ids == ["A", "B"] && demandForBoth.network)
    precondition(demandForBoth == DashboardDemand(groups: [focusGroup, other]))
    let initial = apply("status")
    precondition(initial["collapsed"] as? Bool == false)
    let apps = apply("apps", ["search": "AMb"])["apps"] as! [Object]
    precondition(apps.count == 1 && apps[0]["bundleID"] as? String == "test.A")
    precondition(!String(describing: apps).contains("/fake"))
    let first = apply("create_group", ["name": " Focus "])["groupID"] as! String
    apply("edit_group", ["groupID": first, "widget": "network"])
    precondition(model.state.groups.first?.widgetKind == .network)
    apply("edit_group", ["groupID": first, "widget": "bad"], reject: true)
    apply("edit_group", ["groupID": first, "widget": "auto"])
    precondition(model.state.groups.first?.widgetKind == .apps)
    let second = apply("create_group", ["name": "Music"])["groupID"] as! String
    apply("create_group", ["name": "focus"], reject: true)
    apply("create_group", ["name": "  "], reject: true)
    apply("edit_group", ["groupID": second, "position": 1, "symbol": "star", "name": "Audio"])
    precondition(model.state.groups.map(\.name) == ["Audio", "Focus"])
    apply("edit_group", ["groupID": first, "visible": false, "position": 0], reject: true)
    apply("edit_group", ["groupID": first, "symbol": "unknown"], reject: true)
    apply("add_app", ["groupID": first, "bundleID": "/fake/Amber.app"], reject: true)
    for id in ["test.A", "test.B"] { apply("add_app", ["groupID": first, "bundleID": id]) }
    apply("edit_group", ["groupID": first, "layout": "rows"])
    apply("edit_group", ["groupID": first, "layout": "other"], reject: true)
    apply("edit_app", ["groupID": first, "bundleID": "test.B", "pinned": true])
    let pinned = model.state.groups[1]
    precondition(
      pinned.layout == .rows
        && pinned.widgetRows(running: [], runningOnly: false).map(\.id) == ["test.B", "test.A"])
    precondition(pinned.members.map(\.id) == ["test.A", "test.B"])
    precondition(pinned.widgetRows(running: ["test.A"], runningOnly: true).map(\.id) == ["test.A"])
    let previous = try JSONDecoder().decode(
      BarGroup.self,
      from: Data(
        #"{"name":"Work","id":"g","symbol":"star","visible":true,"members":[{"id":"a","visible":true}]}"#
          .utf8))
    precondition(previous.effectiveLayout == .rows && previous.members.first?.pinned == nil)
    apply("edit_group", ["groupID": first, "layout": "tiles"])
    precondition(model.state.groups[1].effectiveLayout == .tiles)
    apply("edit_group", ["groupID": first, "layout": "rows"])
    precondition((apply("status")["groups"] as! [Object])[0]["layout"] as? String == "rows")
    apply("add_app", ["groupID": first, "bundleID": "test.A"], reject: true)
    apply("edit_app", ["groupID": first, "bundleID": "test.B", "position": 1, "visible": false])
    precondition(model.state.groups[1].members.map(\.id) == ["test.B", "test.A"])
    precondition(model.state.groups[1].visibleMembers.map(\.id) == ["test.A"])
    apply("edit_app", ["groupID": first, "bundleID": "test.A", "position": 3], reject: true)
    apply("edit_group", ["groupID": first, "visible": false])
    precondition(model.state.visibleGroups.map(\.name) == ["Audio"])
    precondition((apply("status")["groups"] as? [Object])?.count == 2)
    apply("edit_group", ["groupID": first, "visible": true])
    for style in ["names", "icons", "both", "compact"] {
      apply("settings", ["style": style])
      precondition(model.state.style.rawValue == style)
    }
    for args: Object in [
      ["style": "bad"], ["collapsed": 1], ["delay": true], ["delay": 2.4],
      ["delay": 121], ["delay": -1], ["unknown": "field"],
    ] {
      apply("settings", args, reject: true)
    }
    precondition(model.state.separateMenus.isEmpty)
    apply("settings", ["style": "names"])
    precondition(model.state.separateMenus.map(\.name) == ["Audio", "Focus"])
    apply("settings", ["delay": 1, "collapsed": false])
    try await Task.sleep(for: .milliseconds(1150))
    precondition(model.state.collapsed && model.state.hasDivider)
    apply("settings", ["collapsed": true, "delay": 8])
    precondition(model.state.collapsed && model.state.delay == 8)
    let menus = BarMenus(model: model)
    let focus = model.state.groups[1]
    precondition(focus.widgetRows(running: ["test.B"], runningOnly: true).isEmpty)
    precondition(focus.widgetRows(running: [], runningOnly: false).map(\.id) == ["test.A"])
    let menu = menus.shortcuts(focus)
    precondition(menu.item(withTitle: "Open Amber")?.representedObject as? String == "test.A")
    precondition(menu.item(withTitle: "Open Blue") == nil)
    precondition(menu.item(withTitle: "More Actions")?.submenu?.numberOfItems == 1)
    let edit = menu.item(withTitle: "Edit Group…")!
    _ = NSApplication.shared
    precondition(NSApp.sendAction(edit.action!, to: edit.target, from: edit))
    precondition(model.selection == focus.id)
    let launch = menu.item(withTitle: "Open Amber")!
    precondition(NSApp.sendAction(launch.action!, to: launch.target, from: launch))
    precondition(model.notice?.contains("cannot open") == true)
    model.running = ["test.A"]
    let running = menus.shortcuts(focus)
    precondition(running.item(withTitle: "Show Amber")?.state == .on)
    precondition(running.item(withTitle: "More Actions")?.submenu?.numberOfItems == 2)
    let saved = try JSONEncoder().encode(model.state)
    let restored = try JSONDecoder().decode(BarState.self, from: saved)
    precondition(!restored.collapsed && restored.groups == model.state.groups)
    apply("settings", ["divider": false])
    precondition(!model.state.hasDivider && !model.state.collapsed && model.state.delay == 0)
    apply("settings", ["enabled": false])
    precondition(!model.state.collapsed && model.state.visibleGroups.isEmpty)
    apply("settings", ["collapsed": true], reject: true)
    apply("settings", ["enabled": true, "delay": 0])
    precondition(model.state.visibleGroups.count == 2)
    apply("remove_app", ["groupID": first, "bundleID": "test.B"])
    precondition(model.state.groups[1].members.map(\.id) == ["test.A"])
    apply("delete_group", ["groupID": second])
    apply("delete_group", ["groupID": second], reject: true)
    precondition(model.state.groups.map(\.name) == ["Focus"])
    precondition(Set(utilityTools.map(\.name)) == exercised)
    precondition(model.handle("bentobar_launch", ["bundleID": "test.A"])["error"] != nil)
    print("BentoBar group edits, visibility, recovery, persistence and MCP coverage passed")
  }
}
