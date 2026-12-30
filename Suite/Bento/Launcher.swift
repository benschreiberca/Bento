import SwiftUI

@MainActor final class Launcher: ObservableObject {
  @Published var running = Set<BentoItem>()
  @Published var otherCopies = Set<BentoItem>()
  @Published var urls: [BentoItem: URL] = [:]
  @Published var icons: [BentoItem: NSImage] = [:]
  @Published var pending: BentoItem?
  @Published var error: String?
  @Published var starting = Set<BentoItem>()
  @Published var versions: [BentoItem: String] = [:]
  @Published var catalog: VersionCatalog?
  @Published var checked: Date?
  @Published var checking = false
  @Published var failed = false
  @Published var access: [BentoItem: Bool] = [:]
  @Published var changing = Set<BentoItem>()
  @Published private(set) var bulkChange: Bool?
  @Published var consent: BentoItem?
  @Published var migrate: BentoItem?
  private var review = UUID()
  let directory: URL
  let launcherVersion: String?
  private static let cacheKey = "BentoReleaseCatalogV1"
  var updates: Int {
    let names = versions.map { ($0.key.rawValue, $0.value) } + [("Bento", launcherVersion ?? "")]
    return names.filter { name, version in
      if case .update = catalog?.status(name, installed: version) { return true }
      return false
    }.count
  }
  var checkLabel: String {
    if checking { return "Checking GitHub…" }
    if failed { return "Check failed · Showing saved versions" }
    if let checked { return "Checked " + checked.formatted(date: .abbreviated, time: .shortened) }
    return "Using included versions"
  }
  func checkForUpdates() {
    guard !checking else { return }
    refresh()
    checking = true
    failed = false
    Task {
      defer { checking = false }
      do {
        let data = try await VersionCatalog.fetch()
        let result = try VersionCatalog.decode(data)
        let now = Date()
        catalog = result
        checked = now
        UserDefaults.standard.set(["data": data, "date": now], forKey: Self.cacheKey)
        refresh()
      } catch { failed = true }
    }
  }

  init(directory: URL = Bundle.main.bundleURL.deletingLastPathComponent()) {
    self.directory = directory
    let home = directory.appendingPathComponent("Bento Launcher.app")
    launcherVersion = BentoBundle.version(at: home)
    if let data = try? Data(
      contentsOf: home.appendingPathComponent("Contents/Resources/BentoVersions.json"))
    {
      catalog = try? VersionCatalog.decode(data)
    }
    if let saved = UserDefaults.standard.dictionary(forKey: Self.cacheKey),
      let date = saved["date"] as? Date, let data = saved["data"] as? Data,
      let previous = try? VersionCatalog.decode(data),
      previous.apps.allSatisfy({ key, version in
        if case .update = catalog?.status(key, installed: version) { return false }
        return true
      })
    {
      catalog = previous
      checked = date
    }
    refresh(loadIcons: false, probeAccess: false)
  }

  func refresh(loadIcons: Bool = true, probeAccess: Bool = true) {
    var installed: [BentoItem: URL] = [:]
    var releases: [BentoItem: String] = [:]
    var artwork: [BentoItem: NSImage] = [:]
    for item in BentoItem.allCases {
      guard let url = item.installed(in: directory) else { continue }
      installed[item] = url
      releases[item] = BentoBundle.version(at: url)
      guard loadIcons else { continue }
      if urls[item] == url, versions[item] == releases[item], let existing = icons[item] {
        artwork[item] = existing
      } else {
        artwork[item] = NSImage(
          contentsOf: url.appendingPathComponent("Contents/Resources/" + item.rawValue + ".icns"))
          ?? NSWorkspace.shared.icon(forFile: url.path)
      }
    }
    if urls != installed { urls = installed }
    if versions != releases { versions = releases }
    if loadIcons && icons != artwork { icons = artwork }
    updateRunning(probeAccess: probeAccess)
  }
  // Older releases have no management listener. Probe only the session socket and
  // authenticate the live peer. No MCP tool or user data is requested.
  nonisolated private static func olderSession(_ item: BentoItem, url: URL) -> Bool? {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return nil }
    defer { close(fd) }
    let path = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library/Application Support/" + item.rawValue + "/control.sock"
    ).path
    guard Channel.address(path: path, { Darwin.connect(fd, $0, $1) }) == 0 else {
      return errno == ENOENT || errno == ECONNREFUSED ? false : nil
    }
    guard Channel.configure(fd), LauncherAccess.isPeer(fd, app: url, executable: item.rawValue)
    else { return nil }
    return true
  }

  func updateRunning(probeAccess: Bool = true) {
    var local = Set<BentoItem>()
    var outside = Set<BentoItem>()
    var otherURLs: [BentoItem: [URL]] = [:]
    for item in BentoItem.allCases {
      for app in NSRunningApplication.runningApplications(withBundleIdentifier: item.identifier) {
        if let url = urls[item],
          app.bundleURL?.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path
        {
          local.insert(item)
        } else {
          outside.insert(item)
          if let url = app.bundleURL { otherURLs[item, default: []].append(url) }
        }
      }
    }
    if running != local { running = local }
    if otherCopies != outside { otherCopies = outside }
    // MCP status only needs running state. Do not spawn five panel RPCs per poll.
    guard probeAccess else { return }
    let token = UUID()
    review = token
    for item in BentoItem.allCases {
      if outside.contains(item), !local.contains(item), let paths = otherURLs[item],
        paths.count == 1, let old = paths.first
      {
        Task {
          let previous = await Task.detached { Self.olderSession(item, url: old) }.value
          if review == token { access[item] = previous }
        }
        continue
      }
      guard let url = urls[item], local.contains(item), !outside.contains(item) else {
        if access[item] != nil { access[item] = nil }
        continue
      }
      guard !changing.contains(item) else { continue }
      Task {
        let answer = await Task.detached {
          LauncherAccess.request(.status, app: url, name: item.rawValue)
        }.value
        if review == token, !changing.contains(item), access[item] != answer { access[item] = answer }
      }
    }
  }

  func change(_ item: BentoItem, to enabled: Bool) {
    guard bulkChange == nil, !changing.contains(item), !starting.contains(item) else { return }
    updateRunning()
    changing.insert(item)
    Task {
      let ok = await applyAccess(item, to: enabled)
      changing.remove(item)
      updateRunning()
      if !ok {
        error =
          "Couldn’t confirm MCP \(enabled ? "on" : "off") for \(item.rawValue). Check its switch and close any other copy."
      }
    }
  }

  // Only the launcher UI can start a batch. Each app still checks the local peer.
  func changeAll(to enabled: Bool, agent: SuiteAgent) {
    guard bulkChange == nil, changing.isEmpty, starting.isEmpty else { return }
    refresh()
    bulkChange = enabled
    let targets = BentoItem.allCases.filter { urls[$0] != nil }
    changing = Set(targets)
    if enabled { agent.start() } else { agent.stop() }
    Task {
      let failures = await Self.batch(targets: targets, launcherOK: agent.enabled == enabled) {
        item in
        await self.applyAccess(item, to: enabled)
      }
      changing.removeAll()
      bulkChange = nil
      updateRunning()
      if !failures.isEmpty {
        error =
          "Couldn’t confirm MCP \(enabled ? "on" : "off") for " + failures.joined(separator: ", ")
          + ". Check these apps individually and close any other copies. Other switches reflect their own results."
      }
    }
  }

  static func batch(
    targets: [BentoItem], launcherOK: Bool,
    apply: @escaping @MainActor (BentoItem) async -> Bool
  ) async -> [String] {
    var failed = Set<BentoItem>()
    await withTaskGroup(of: (BentoItem, Bool).self) { group in
      for item in targets {
        group.addTask { (item, await apply(item)) }
      }
      for await (item, ok) in group where !ok { failed.insert(item) }
    }
    return (launcherOK ? [] : ["Bento Launcher"])
      + targets.filter { failed.contains($0) }.map(\.rawValue)
  }

  private func applyAccess(_ item: BentoItem, to enabled: Bool) async -> Bool {
    guard !otherCopies.contains(item), let url = item.installed(in: directory),
      url == urls[item], item.isIntact(at: url)
    else { return false }
    let launch = !running.contains(item)
    if launch {
      guard enabled else {
        access[item] = nil
        return true
      }
      let config = NSWorkspace.OpenConfiguration()
      config.activates = false
      config.hides = true
      config.arguments = [UtilityHost.backgroundArgument]
      do {
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: config)
      } catch { return false }
    }
    let result = await Task.detached { () -> Bool? in
      for _ in 0..<(launch ? 32 : 4) {
        if let value = LauncherAccess.request(.status, app: url, name: item.rawValue) {
          if value == enabled { return value }
          guard
            LauncherAccess.request(enabled ? .enable : .disable, app: url, name: item.rawValue)
              == enabled
          else { return nil }
          return LauncherAccess.request(.status, app: url, name: item.rawValue)
        }
        try? await Task.sleep(for: .milliseconds(150))
      }
      return nil
    }.value
    access[item] = result
    return result == enabled
  }
  // Only the local Switch button can request a graceful quit. Never force-quit on timeout.
  func switchCopy(_ item: BentoItem) {
    let copies = NSRunningApplication.runningApplications(withBundleIdentifier: item.identifier)
    guard copies.count == 1, let previous = copies.first, let old = previous.bundleURL,
      let installed = item.installed(in: directory), item.isIntact(at: installed),
      old.resolvingSymlinksInPath().path != installed.resolvingSymlinksInPath().path,
      old.lastPathComponent == item.rawValue + ".app", previous.terminate()
    else {
      error = "Quit the older copy of \(item.rawValue) first."
      return
    }
    starting.insert(item)
    Task {
      for _ in 0..<60 {
        if previous.isTerminated { break }
        try? await Task.sleep(for: .milliseconds(100))
      }
      starting.remove(item)
      if previous.isTerminated {
        open(item)
      } else {
        error = "\(item.rawValue) is still running. Finish any prompts in the old copy first."
      }
    }
  }

  func open(_ item: BentoItem) {
    guard !starting.contains(item) else { return }
    refresh()
    guard let url = urls[item] else {
      error =
        "Could not find a verified installation of \(item.rawValue). Check its location or restore the app."
      return
    }
    guard item.isIntact(at: url) else {
      error =
        "The signature for \(item.rawValue) could not be verified. Restore or rebuild the suite."
      return
    }
    updateRunning()
    if otherCopies.contains(item) {
      error =
        "Another copy of \(item.rawValue) is already running. Quit it when you’re ready, then open the suite copy here."
      return
    }
    starting.insert(item)
    NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) {
      [weak self] _, problem in
      Task { @MainActor in
        guard let self else { return }
        self.starting.remove(item)
        self.updateRunning()
        if let problem { self.error = problem.localizedDescription }
      }
    }
  }
  func handle(_ name: String, _ args: Object) -> Object {
    if name == "bento_status" {
      refresh(loadIcons: false, probeAccess: false)
      return [
        "utilities": BentoItem.allCases.map { item -> Object in
          [
            "app": item.rawValue, "available": urls[item] != nil,
            "version": versions[item] ?? "Unknown",
            "running": running.contains(item), "anotherCopyRunning": otherCopies.contains(item),
            "accessDescription": item.permission,
          ]
        }
      ]
    }
    guard name == "bento_request_open", let label = args["app"] as? String,
      let item = BentoItem(rawValue: label), item.installed(in: directory) != nil
    else {
      return ["error": "Choose an available utility by its exact name."]
    }
    guard pending == nil, consent == nil, migrate == nil, changing.isEmpty, error == nil,
      starting.isEmpty,
      NSApp.modalWindow == nil
    else {
      return ["error": "Finish the current request first."]
    }
    NSApp.unhide(nil)
    NSApp.activate(ignoringOtherApps: true)
    NSApp.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
    pending = item
    return ["result": "Awaiting local confirmation. No launch yet."]
  }
}

struct LauncherRow: View {
  @ObservedObject var model: Launcher
  let item: BentoItem
  private var installed: Bool { model.urls[item] != nil }
  private var active: Bool { model.running.contains(item) }
  private var other: Bool { model.otherCopies.contains(item) }
  @ViewBuilder private var mcp: some View {
    let on = model.access[item] == true
    if model.changing.contains(item) {
      ProgressView().controlSize(.small)
    } else if other || (active && model.access[item] == nil) {
      Button(model.access[item].map { $0 ? "MCP On ↗" : "MCP Off ↗" } ?? "MCP unknown") {
        model.updateRunning()
        model.error =
          other
          ? "Another copy of \(item.rawValue) is running. Its access is managed in that copy. Use Switch to reopen it here."
          : "Open the latest \(item.rawValue) to control MCP. If it’s starting, try again in a moment."
      }.buttonStyle(.link).foregroundStyle(.orange)
    } else if installed {
      Toggle(
        isOn: Binding(
          get: { on },
          set: { value in
            if value { model.consent = item } else { model.change(item, to: false) }
          })
      ) {
        Text(on ? "MCP On" : "MCP Off").font(.system(size: 12, weight: .semibold))
          .foregroundStyle(on ? Color.accentColor : Color.secondary).frame(
            width: 58, alignment: .leading)
      }.toggleStyle(.switch).controlSize(.small)
        .disabled(model.starting.contains(item))
        .accessibilityLabel(item.rawValue + " MCP")
        .help(on ? "Stop agent access" : "Review and enable agent access until this app quits")
    } else {
      Text("—").foregroundStyle(.secondary)
    }
  }
  @ViewBuilder private var version: some View {
    if !installed {
      Text("Not installed").foregroundStyle(.secondary)
    } else {
      let value = model.versions[item]
      Text("Installed · " + (value ?? "Unknown")).font(.callout).monospacedDigit()
      switch model.catalog?.status(item.rawValue, installed: value) ?? .unknown {
      case .update(let target):
        Link(destination: VersionCatalog.guide) {
          Label("Update to " + target, systemImage: "arrow.up.right.square")
        }.font(.callout.weight(.semibold))
      case .current:
        if model.checked != nil && !model.failed {
          Label("Up to date", systemImage: "checkmark.circle").foregroundStyle(.green).font(
            .callout)
        } else {
          Text("Matches catalog").foregroundStyle(.secondary).font(.callout)
        }
      case .newer: Text("Newer than catalog").font(.callout).foregroundStyle(.secondary)
      case .unknown: Text("Check version").font(.callout).foregroundStyle(.secondary)
      }
    }
  }

  var body: some View {
    HStack(spacing: 13) {
      Group {
        if let icon = model.icons[item] {
          Image(nsImage: icon).resizable().interpolation(.high)
        } else {
          Image(systemName: "app.dashed").font(.largeTitle).foregroundStyle(.secondary)
        }
      }.frame(width: 51, height: 51).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 8) {
          Text(item.rawValue).font(.system(size: 17, weight: .semibold))
          if active || other {
            HStack(spacing: 4) {
              Circle().fill(other ? Color.orange : Color.green).frame(width: 6, height: 6)
              Text(other ? "Other copy open" : "Running").font(.caption.weight(.medium))
            }.foregroundStyle(.secondary)
          }
        }
        Text(item.summary).font(.callout).foregroundStyle(.secondary).fixedSize(
          horizontal: false, vertical: true)
      }.frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .leading, spacing: 4) { version }.frame(width: 148, alignment: .leading)
      mcp.frame(width: 111)
      Group {
        if installed {
          Button(
            model.starting.contains(item)
              ? "Opening…" : other ? "Switch…" : active ? "Show" : "Open"
          ) {
            if other { model.migrate = item } else { model.open(item) }
          }.disabled(model.starting.contains(item) || model.changing.contains(item))
            .accessibilityLabel(
              (other ? "Switch to " : "Open ") + item.rawValue)
        } else {
          Link("Get app ↗", destination: VersionCatalog.guide)
        }
      }.frame(width: 78)
    }.padding(.horizontal, 16).padding(.vertical, 10)
      .help(item.permission)
      .contextMenu {
        if let url = model.urls[item] {
          Button("Copy MCP Server Path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(
              url.appendingPathComponent("Contents/MacOS/" + item.rawValue.lowercased() + "-mcp")
                .path, forType: .string)
          }
          Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
      }
  }
}

struct LauncherView: View {
  @ObservedObject var model: Launcher
  @ObservedObject var agent: SuiteAgent
  private var allControls: some View {
    let active =
      model.urls.keys.filter {
        model.access[$0] == true && model.running.contains($0) && !model.otherCopies.contains($0)
      }.count + (agent.enabled ? 1 : 0)
    let total = model.urls.count + 1
    let unknown = model.urls.keys.filter {
      model.otherCopies.contains($0) || (model.running.contains($0) && model.access[$0] == nil)
    }.count
    return HStack(spacing: 10) {
      if let enabling = model.bulkChange {
        ProgressView().controlSize(.small)
        Text(enabling ? "Activating MCP…" : "Stopping MCP…")
      } else {
        Text(
          unknown == 0
            ? "MCP · \(active) of \(total) on" : "MCP · \(active) on · \(unknown) unknown"
        )
        .monospacedDigit().foregroundStyle(.secondary)
      }
      Button("Activate MCP for All") { model.changeAll(to: true, agent: agent) }
        .buttonStyle(.borderedProminent).disabled(active == total)
        .help(
          "Open installed Bento apps and enable their MCP tools, including the launcher, until each app quits."
        )
      Button("Turn All Off") { model.changeAll(to: false, agent: agent) }
        .help("End all installed Bento MCP sessions without quitting the apps.")
    }.font(.callout.weight(.medium))
      .disabled(model.bulkChange != nil || !model.changing.isEmpty || !model.starting.isEmpty)
  }
  private var header: some View {
    HStack(spacing: 14) {
      Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(
        width: 65, height: 65)
      VStack(alignment: .leading, spacing: 5) {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
          Text("Bento Launcher").font(.system(size: 30, weight: .bold))
          Text(model.launcherVersion ?? "").font(.callout).foregroundColor(.white.opacity(0.8))
        }
        Text(
          "\(model.urls.count) of \(BentoItem.allCases.count) utilities installed  ·  \(model.running.union(model.otherCopies).count) running"
        )
        .font(.system(size: 13, weight: .medium))
      }
      Spacer()
      VStack(alignment: .trailing, spacing: 7) {
        Button {
          model.checkForUpdates()
        } label: {
          Label(model.checking ? "Checking…" : "Check for Updates", systemImage: "arrow.clockwise")
            .font(.system(size: 13, weight: .semibold)).foregroundColor(
              Color(red: 0.16, green: 0.17, blue: 0.45)
            )
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.white, in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain).disabled(model.checking).keyboardShortcut("r")
          .help("Check the public Bento preview catalog on GitHub. No installed app data is sent.")
        Text(model.checkLabel).font(.caption).foregroundColor(.white.opacity(0.92))
      }
    }.foregroundColor(.white).padding(.horizontal, 22).padding(.vertical, 18)
      .background(
        LinearGradient(
          colors: [
            Color(red: 0.1, green: 0.11, blue: 0.32), Color(red: 0.25, green: 0.22, blue: 0.72),
            Color(red: 0.07, green: 0.41, blue: 0.68),
          ], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 17))
  }
  var body: some View {
    VStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 11) {
        header
        HStack {
          Text("Your apps").font(.title3.bold())
          if model.updates > 0 {
            Link(
              "\(model.updates) update\(model.updates == 1 ? "" : "s") available ↗",
              destination: VersionCatalog.guide
            )
            .font(.callout.weight(.semibold))
          }
          if case .update(let target) = model.catalog?.status(
            "Bento", installed: model.launcherVersion)
          {
            Link("Bento Launcher " + target + " ↗", destination: VersionCatalog.guide)
          }
          Spacer()
          allControls
          Divider().frame(height: 16)
          Button {
            NSWorkspace.shared.open(model.directory)
          } label: {
            Label("Show Folder", systemImage: "folder")
          }.buttonStyle(.link)
        }.padding(.horizontal, 4)
        VStack(spacing: 0) {
          ForEach(BentoItem.allCases) { item in
            if item != BentoItem.allCases.first { Divider().padding(.leading, 80) }
            LauncherRow(model: model, item: item)
          }
        }.modifier(SuiteSurface())
        Text(
          "Activate All opens installed Bento apps. Local processes can use each app’s MCP tools until you turn access off or quit that app."
        )
        .font(.callout).foregroundStyle(.secondary).padding(.leading, 4)
      }.frame(maxHeight: .infinity, alignment: .top).padding(20)
      Divider()
      HStack(spacing: 10) {
        Label("Bento Launcher", systemImage: "square.grid.2x2.fill").fontWeight(.medium)
        Spacer()
        Button("MCP Setup…") { agent.setup = true }.buttonStyle(.link).disabled(
          model.bulkChange != nil)
        Divider().frame(height: 14)
        Toggle(
          agent.enabled ? "Launcher MCP On" : "Launcher MCP Off",
          isOn: Binding(
            get: { agent.enabled }, set: { if $0 { agent.setup = true } else { agent.stop() } }
          )
        ).toggleStyle(.switch).controlSize(.small).fontWeight(.semibold).disabled(
          model.bulkChange != nil)
      }.font(.callout).padding(.horizontal, 22).frame(height: 40).background(.bar)
    }.frame(minWidth: 860, minHeight: 635)
      .alert(
        "Switch to the installed \(model.migrate?.rawValue ?? "app")?",
        isPresented: Binding(
          get: { model.migrate != nil }, set: { if !$0 { model.migrate = nil } }),
        presenting: model.migrate
      ) { item in
        Button("Cancel", role: .cancel) {}
        Button("Quit and Reopen") { model.switchCopy(item) }
      } message: { item in
        Text(
          "The old copy will quit and its MCP session will end. The new copy starts with MCP off. "
            + item.switchNote)
      }
      .sheet(isPresented: $agent.setup) { AgentSetup(agent: agent) }
      .onReceive(
        DistributedNotificationCenter.default().publisher(for: LauncherAccess.changed)
          .debounce(for: .milliseconds(120), scheduler: RunLoop.main)
      ) { _ in model.updateRunning() }
      .alert(
        "Enable MCP for \(model.consent?.rawValue ?? "this app")?",
        isPresented: Binding(
          get: { model.consent != nil }, set: { if !$0 { model.consent = nil } }),
        presenting: model.consent
      ) { item in
        Button("Cancel", role: .cancel) {}
        Button("Enable for This Session") { model.change(item, to: true) }
      } message: { item in
        Text(
          (model.running.contains(item) ? "" : "\(item.rawValue) will open. ") + item.tools
            + "\n\nAny process running as your Mac user can call these tools until you turn MCP off or quit this app. Your client may send results to its provider."
        )
      }
      .background(Color(nsColor: .windowBackgroundColor))
      .onAppear { model.refresh() }
      .onChange(of: agent.enabled) { _, enabled in if !enabled { model.pending = nil } }
      .onReceive(
        NSWorkspace.shared.notificationCenter.publisher(
          for: NSWorkspace.didLaunchApplicationNotification)
      ) { _ in model.updateRunning() }
      .onReceive(
        NSWorkspace.shared.notificationCenter.publisher(
          for: NSWorkspace.didTerminateApplicationNotification)
      ) { _ in model.updateRunning() }
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      ) { _ in model.refresh() }
      .alert(
        "Open \(model.pending?.rawValue ?? "utility") for a local agent?",
        isPresented: Binding(
          get: { model.pending != nil }, set: { if !$0 { model.pending = nil } }),
        presenting: model.pending
      ) { item in
        Button("Cancel", role: .cancel) { model.pending = nil }
        Button("Open") { if agent.enabled { model.open(item) } }
      } message: { _ in
        Text("The utility will keep its own permissions and MCP settings.")
      }
      .alert(
        "Bento Launcher",
        isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })
      ) {
        Button("OK") { model.error = nil }
      } message: {
        Text(model.error ?? "")
      }
  }
}

#if !SUITE_TESTS
  @main struct BentoApp {
    @MainActor static func main() {
      _ = NSApplication.shared
      let model = Launcher()
      let agent = SuiteAgent()
      let host = UtilityHost(title: "Bento Launcher", size: NSSize(width: 940, height: 660)) {
        LauncherView(model: model, agent: agent)
      }
      host.quitOnClose = true
      host.onStart = { [model, agent] _ in
        agent.handler = { [weak model, weak agent] name, args in
          guard let model, let agent, !agent.setup else { return ["error": "Launcher busy."] }
          return model.handle(name, args)
        }
      }
      host.canUnload = {
        guard !agent.setup, model.pending == nil, model.consent == nil, model.migrate == nil,
          model.error == nil, model.bulkChange == nil, model.changing.isEmpty,
          model.starting.isEmpty, !model.checking else { return false }
        model.icons.removeAll()
        return true
      }
      host.run()
    }
  }
#endif
