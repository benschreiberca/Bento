import SwiftUI
import UniformTypeIdentifiers

#if !TESTING && !ICON
  private func formatted(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
  }
  private func shortPath(_ path: String) -> String {
    (path as NSString).abbreviatingWithTildeInPath
  }
  private func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }

  @MainActor final class Session: ObservableObject {
    let agent = AgentListener()
    let launcherPanel = LauncherPanel()
    var showWindow: (() -> Void)?

    func startServices() {
      refresh()
      checkAccess()
      launcherPanel.listen { [weak self] command in
        guard let self else { return false }
        if command == .enable && !agentEnabled { setAgent(true) }
        if command == .disable && agentEnabled { setAgent(false) }
        return agentEnabled
      }
    }
    var agentEpoch = UUID()
    var reviewID = UUID()
    @Published var agentEnabled = false {
      didSet { if oldValue != agentEnabled { LauncherAccess.notify() } }
    }
    @Published var showAgents = false
    @Published var agentOpen: Product?
    @Published var agentUndo = false
    @Published var agentRequested = false
    @Published var access = DiskAccess.checking
    @Published var confirmRevoke = false
    @Published var resetting = false
    @Published var revokeFallback = false
    private var accessCheck: Task<Void, Never>?
    func checkAccess() {
      guard !resetting else { return }
      accessCheck?.cancel()
      accessCheck = Task {
        let observed = await Task.detached(priority: .utility) { DiskAccess.current() }.value
        guard !Task.isCancelled else { return }
        if access != observed { access = observed }
      }
    }
    func turnOffAccess() {
      guard !busy && !resetting else { return }
      accessCheck?.cancel()
      resetting = true
      Task {
        let didReset = await Task.detached(priority: .userInitiated) {
          DiskAccess.revokeForThisApp()
        }.value
        try? await Task.sleep(nanoseconds: 500_000_000)
        let observed = await Task.detached(priority: .utility) { DiskAccess.current() }.value
        resetting = false
        access = observed
        revokeFallback = !didReset || observed != .off
      }
    }

    @Published var order =
      UsageOrder(rawValue: UserDefaults.standard.string(forKey: "sort") ?? "") ?? .alphabetical
    {
      didSet { UserDefaults.standard.set(order.rawValue, forKey: "sort") }
    }
    @Published var usage: [String: Date] = [:]
    @Published var livePaths: Set<String> = []
    @Published var runningOnly = false
    @Published var products = [Product]()
    func updateRunning() {
      livePaths = Set(
        NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.standardizedFileURL.path }
      )
    }
    func lastUsed(_ product: Product) -> String {
      guard let date = usage[product.id] else { return "Unknown" }
      return date.formatted(date: .abbreviated, time: .shortened)
    }
    func sum(_ rows: [Row]) -> String {
      let values = rows.compactMap { sizes[$0.id] }
      if values.isEmpty { return rows.allSatisfy { measured.contains($0.id) } ? "—" : "…" }
      return (values.count < rows.count ? "≥ " : "") + formatted(values.reduce(0, +))
    }
    @Published var search = ""
    @Published var report: Report?
    @Published var selected = Set<String>()
    @Published var sizes = [String: Int64]()
    @Published var measured = Set<String>()
    @Published var scanning: Product?
    @Published var targeting = false
    @Published var loading = false
    @Published var busy = false
    @Published var message: String?
    @Published var confirmation = false
    @Published var showHelp = false
    @Published var indexed: [URL]?
    @Published var looking = false
    private var indexJob: Task<Void, Never>?
    func searchDisk() {
      guard let report, !looking else { return }
      indexError = nil
      looking = true
      indexJob = Task {
        do {
          let urls = try await Task.detached(priority: .userInitiated) {
            try IndexedSearch.find(report)
          }.value
          guard !Task.isCancelled else { return }
          indexed = urls
        } catch {
          guard !Task.isCancelled else { return }
          indexError = error.localizedDescription
        }
        looking = false
      }
    }
    @Published var showSkipped = false
    @Published var includeShared = false
    @Published var askShared = false
    @Published var indexError: String?
    var keepingApp: Bool {
      guard let report else { return false }
      return !selected.contains(report.app.id)
    }
    var confirmationTitle: String {
      guard let report else { return "Move selection to Trash?" }
      return keepingApp
        ? "Move files and keep \(report.app.name)?" : "Move \(report.app.name) to Trash?"
    }
    var confirmationMessage: String {
      guard let report else { return "" }
      let picks = report.rows.filter { selected.contains($0.id) }
      let groups = picks.filter { $0.kind == .groupData }.count
      var text =
        (agentRequested ? "Requested by a local agent. " : "") + "\(picks.count) selected. "
        + (keepingApp ? "The application will stay installed. " : "The application is included. ")
      if groups > 0 { text += "\(groups) shared items could affect other apps. " }
      if picks.contains(where: { $0.kind == .review || $0.kind == .groupData }) {
        text += "Check for personal documents, accounts and profiles. "
      }
      if agentRequested {
        text +=
          "Selected items — "
          + picks.prefix(8).map { $0.url.lastPathComponent }.joined(separator: ", ")
          + (picks.count > 8 ? " and more. " : ". ")
      }
      return text
        + "Folders move with all their contents. You can undo before quitting or removing another batch."
    }
    func bulk(_ value: Bool, section: SectionKind? = nil) {
      guard let report else { return }
      selected = report.selecting(
        value, from: selected, section: section, includeShared: includeShared)
    }
    func defaults() {
      selected = Set(report?.rows.filter(\.suggested).map(\.id) ?? [])
      includeShared = false
    }
    func lockShared() {
      bulk(false, section: .groupData)
      includeShared = false
    }
    @Published var last = [Move]()
    @Published var receipt: String?
    @Published var failures = [String]()
    private var work: Task<Void, Never>?
    private var sizing: Task<Void, Never>?
    var visible: [Product] {
      let key = search.trimmingCharacters(in: .whitespacesAndNewlines)
      let filtered = products.filter {
        (!runningOnly || livePaths.contains($0.id))
          && (key.isEmpty || $0.name.localizedCaseInsensitiveContains(key)
            || $0.bundleID.localizedCaseInsensitiveContains(key))
      }
      guard order != .alphabetical else { return filtered }
      return filtered.sorted { order.precedes(usage[$0.id], usage[$1.id]) }
    }
    var active: String? { scanning?.id ?? report?.app.id }
    var total: String {
      let known = selected.compactMap { sizes[$0] }
      if known.isEmpty {
        return selected.isSubset(of: measured) ? "Size unavailable" : "Calculating…"
      }
      return (known.count < selected.count ? "≥ " : "") + formatted(known.reduce(0, +))
    }
    func refresh() {
      guard !loading else { return }
      loading = true
      updateRunning()
      Task {
        let list = await Task.detached(priority: .userInitiated) { Product.installed() }.value
        products = list
        usage = await Task.detached(priority: .utility) {
          var dates = [String: Date]()
          for product in list {
            dates[product.id] =
              NSMetadataItem(url: product.url)?.value(forAttribute: "kMDItemLastUsedDate") as? Date
          }
          return dates
        }.value
        loading = false
      }
    }
    func clear() {
      reviewID = UUID()
      agentRequested = false
      indexJob?.cancel()
      looking = false
      indexed = nil
      indexError = nil
      includeShared = false
      work?.cancel()
      sizing?.cancel()
      report = nil
      scanning = nil
      receipt = nil
      failures = []
      sizes = [:]
      measured = []
      selected = []
    }
    func choose() {
      let panel = NSOpenPanel()
      panel.allowedContentTypes = [.applicationBundle]
      panel.canChooseDirectories = false
      panel.directoryURL = URL(fileURLWithPath: "/Applications")
      panel.prompt = "Scan"
      if panel.runModal() == .OK, let url = panel.url { scan(url) }
    }
    func scan(_ url: URL) {
      guard !busy && !confirmation else { return }
      do {
        let app = try Product(url)
        clear()
        scanning = app
        work = Task { [self] in
          // Coalesce rapid sidebar changes before starting directory work.
          try? await Task.sleep(nanoseconds: 25_000_000)
          guard !Task.isCancelled else { return }
          let result = await Task.detached(priority: .userInitiated) {
            ScannerEngine.local.scan(app)
          }.value
          guard !Task.isCancelled else { return }
          selected = Set(result.rows.filter(\.suggested).map(\.id))
          report = result
          scanning = nil
          checkAccess()
          indexJob = Task {
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled else { return }
            searchDisk()
          }
          // Limit concurrent I/O, publish size results in batches and prioritize the app.
          let canReadContainers = access == .on
          sizing = Task.detached(priority: .utility) { [weak self] in
            await withTaskGroup(of: (String, Int64?).self) { group in
              var batch = [(String, Int64?)]()
              var next = 0
              var last = ProcessInfo.processInfo.systemUptime
              while next < result.rows.count || !group.isEmpty {
                if Task.isCancelled {
                  group.cancelAll()
                  return
                }
                if let pair = await group.next() {
                  batch.append(pair)
                  let now = ProcessInfo.processInfo.systemUptime
                  if batch.count >= 16 || now - last > 0.12 || pair.0 == app.id {
                    await self?.record(batch, for: app)
                    batch.removeAll(keepingCapacity: true)
                    last = now
                  }
                }
                let width = group.isEmpty ? 2 : 1
                for _ in 0..<width where next < result.rows.count {
                  let row = result.rows[next]
                  next += 1
                  group.addTask {
                    let guarded =
                      row.locked || (!canReadContainers && FileCategory.of(row) == .containers)
                    return (row.id, guarded || Task.isCancelled ? nil : estimate(row.url))
                  }
                }
              }
              if !batch.isEmpty && !Task.isCancelled { await self?.record(batch, for: app) }
            }
          }
        }
      } catch { message = error.localizedDescription }
    }
    private func record(_ items: [(String, Int64?)], for app: Product) {
      guard report?.app.id == app.id, !Task.isCancelled else { return }
      var updated = sizes
      for (key, bytes) in items { updated[key] = bytes }
      sizes = updated
      measured.formUnion(items.map { $0.0 })
    }
    func request() {
      guard let app = report?.app, !selected.isEmpty else { return }
      if app.running {
        message =
          "Quit \(app.name) and its helpers before moving anything to Trash. Your selection will stay here."
      } else {
        confirmation = true
      }
    }
    func run(undo: Bool) {
      guard !busy, undo ? !last.isEmpty : report != nil else { return }
      let previous = last
      let snapshot = report
      let picks = selected
      let permitGroups = includeShared
      busy = true
      sizing?.cancel()
      Task {
        let output = await Task.detached(priority: .userInitiated) {
          if undo { return restore(previous) }
          guard let snapshot else { return Outcome() }
          return ScannerEngine.local.remove(snapshot, selected: picks, includeShared: permitGroups)
        }.value
        busy = false
        if !undo && output.moved.isEmpty && !output.errors.isEmpty {
          message = output.errors.joined(separator: "\n")
          return
        }
        clear()
        last = output.moved
        failures = output.errors
        let count = undo ? previous.count - last.count : last.count
        let label = count == 1 ? "item" : "items"
        receipt = undo ? "Restored \(count) \(label)" : "Moved \(count) \(label) to Trash"
        search = ""
        refresh()
      }
    }
  }

  @MainActor private let icons = NSCache<NSString, NSImage>()
  struct ProductIcon: View {
    let app: Product
    var size: CGFloat = 32
    private var icon: NSImage {
      let key = app.id as NSString
      if let cached = icons.object(forKey: key) { return cached }
      let image = NSWorkspace.shared.icon(forFile: app.id)
      icons.countLimit = 128
      icons.setObject(image, forKey: key)
      return image
    }
    var body: some View {
      Image(nsImage: icon).resizable().interpolation(.high).frame(width: size, height: size)
    }
  }

  struct AppSidebar: View {
    @ObservedObject var model: Session
    @FocusState private var searching: Bool
    var body: some View {
      VStack(spacing: 0) {
        BentoHomeButton().padding(.horizontal, 15).padding(.top, 15)
        HStack(spacing: 7) {
          Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
          TextField("Search apps", text: $model.search).textFieldStyle(.plain).focused($searching)
            .onSubmit { if let first = model.visible.first { model.scan(first.url) } }
          if !model.search.isEmpty {
            Button {
              model.search = ""
            } label: {
              Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }.buttonStyle(.plain)
          }
        }
        .padding(9).background(.quaternary.opacity(0.65), in: RoundedRectangle(cornerRadius: 10))
        .padding(14)
        Button {
          model.clear()
          model.runningOnly = false
          model.search = ""
        } label: {
          Label("Launcher", systemImage: "square.grid.2x2.fill").fontWeight(.semibold)
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).padding(.horizontal, 19).padding(.bottom, 15)
        HStack {
          Text("Applications").font(.headline)
          Spacer()
          if model.loading {
            ProgressView().controlSize(.small)
          } else {
            Text("\(model.visible.count)").foregroundStyle(.secondary).monospacedDigit()
          }
        }.padding(.horizontal, 18).padding(.bottom, 7)
        ScrollView {
          LazyVStack(spacing: 2) {
            ForEach(model.visible) { app in
              let active = model.active == app.id
              Button {
                model.scan(app.url)
              } label: {
                HStack(spacing: 9) {
                  ProductIcon(app: app, size: 29)
                  Text(app.name).lineLimit(1).truncationMode(.middle).fontWeight(
                    active ? .semibold : .regular)
                  Spacer(minLength: 0)
                }.padding(.vertical, 5).padding(.horizontal, 9).frame(
                  maxWidth: .infinity, alignment: .leading
                )
                .background(
                  active ? Color.accentColor.opacity(0.18) : Color.clear,
                  in: RoundedRectangle(cornerRadius: 9)
                )
                .contentShape(Rectangle())
              }.buttonStyle(.plain).help(app.id)
                .contextMenu { Button("Show in Finder") { reveal(app.url) } }
            }
            if !model.loading && model.visible.isEmpty {
              Text("No matching apps").foregroundStyle(.secondary).padding(.top, 20)
            }
          }.padding(.horizontal, 9)
        }
        Divider()
        Button {
          model.choose()
        } label: {
          Label("Choose App…", systemImage: "folder").frame(maxWidth: .infinity)
        }.controlSize(.large).keyboardShortcut("o").padding(13)
        Button("Find") { searching = true }.keyboardShortcut("f").frame(width: 0, height: 0)
          .clipped().accessibilityHidden(true)
      }
      .frame(width: SuiteStyle.sidebar).background(.regularMaterial)
    }
  }

  struct Welcome: View {
    @ObservedObject var model: Session
    var body: some View {
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          VStack(alignment: .leading, spacing: 4) {
            Text("Launcher").font(.title.bold())
            Text("Open an app or review its files for removal.").foregroundStyle(.secondary)
          }
          Spacer()
          Button {
            model.choose()
          } label: {
            Label("Choose App…", systemImage: "folder")
          }
        }
        if model.access == .off || model.access == .limited {
          HStack(spacing: 12) {
            SuiteSymbol(icon: "lock.shield.fill", tint: .blue)
            Text("Some protected files may be hidden. You can review access at any time.")
              .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Permissions…") { model.showSkipped = true }
          }.padding(12).modifier(SuiteSurface())
        }
        HStack {
          Text("Apps").font(.headline)
          Text(String(model.visible.count)).foregroundStyle(.secondary)
          Spacer()
          Toggle("Running only", isOn: $model.runningOnly).toggleStyle(.checkbox)
          Picker("Sort", selection: $model.order) {
            ForEach(UsageOrder.allCases, id: \.self) { value in Text(value.rawValue).tag(value) }
          }.fixedSize()
        }
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(model.visible) { app in
              HStack(spacing: 10) {
                ProductIcon(app: app, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                  HStack(spacing: 6) {
                    Text(app.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    if model.livePaths.contains(app.id) {
                      Text("Running").font(.caption).foregroundStyle(.green)
                    }
                  }
                  Text("Last used · " + model.lastUsed(app)).font(.callout).foregroundStyle(
                    .secondary)
                }
                Spacer()
                Button("Open") { NSWorkspace.shared.open(app.url) }.help(app.id)
                Button("Review Files") { model.scan(app.url) }
              }.padding(.horizontal, 13).padding(.vertical, 9)
              Divider().padding(.leading, 58)
            }
            if !model.loading && model.visible.isEmpty {
              Text("No matching applications").padding()
            }
          }
        }.modifier(SuiteSurface())
        Text(
          "Dates come from Spotlight. Unknown means no date was reported. Drop an app here to scan it."
        ).font(.caption).foregroundStyle(.secondary)
      }.padding(SuiteStyle.inset)
    }
  }

  struct FileLine: View {
    @ObservedObject var model: Session
    let row: Row
    var body: some View {
      HStack(spacing: 11) {
        if !row.allowed(model.includeShared) {
          Image(systemName: "lock.fill").foregroundStyle(.secondary).frame(width: 16)
        } else {
          Toggle(
            row.id,
            isOn: Binding(
              get: { model.selected.contains(row.id) },
              set: { value in
                if value { model.selected.insert(row.id) } else { model.selected.remove(row.id) }
              })
          ).labelsHidden().toggleStyle(.checkbox)
        }
        VStack(alignment: .leading, spacing: 3) {
          Text(row.url.lastPathComponent).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
          Text(shortPath(row.id)).foregroundStyle(.secondary).font(.caption).lineLimit(1)
            .truncationMode(.middle).textSelection(.enabled)
          if row.kind == .review || row.locked {
            Text(row.reason).font(.caption).foregroundStyle(.secondary).fixedSize(
              horizontal: false, vertical: true)
          }
        }.help(row.id)
        Spacer(minLength: 4)
        Text(model.sizes[row.id].map(formatted) ?? (model.measured.contains(row.id) ? "—" : "…"))
          .monospacedDigit().foregroundStyle(.secondary).font(.callout)
        Button {
          reveal(row.url)
        } label: {
          Image(systemName: "magnifyingglass").frame(width: 20, height: 22)
        }
        .buttonStyle(.borderless).help("Show in Finder").accessibilityLabel("Show in Finder")
      }.padding(.horizontal, 13).padding(.vertical, 10).contentShape(Rectangle())
        .contextMenu {
          Button("Show in Finder") { reveal(row.url) }
          Button("Copy Path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(row.id, forType: .string)
          }
        }
    }
  }

  struct IndexedList: View {
    let matches: [URL]
    var body: some View {
      VStack(alignment: .leading, spacing: 8) {
        Text("Additional Spotlight matches · " + String(matches.count)).font(.headline)
        Text(
          matches.isEmpty
            ? "No additional matches in the accessible Spotlight index. Unindexed files can still exist."
            : "Names alone can be misleading. Inspect these in Finder. They won’t be moved by BentoClean."
        ).font(.callout).foregroundStyle(.secondary)
        ForEach(matches, id: \.path) { url in
          Button {
            reveal(url)
          } label: {
            HStack {
              Image(systemName: "folder")
              Text(shortPath(url.path)).lineLimit(1).truncationMode(.middle)
              Spacer()
              Image(systemName: "arrow.up.right")
            }.padding(8).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
          }.buttonStyle(.plain).help(url.path)
        }

      }
    }
  }
  private func openPrivacy(_ destination: String) {
    guard
      let url = URL(string: "x-apple.systempreferences:com.apple.preference.security" + destination)
    else { return }
    NSWorkspace.shared.open(url)
  }

  struct PermissionStrip: View {
    @ObservedObject var model: Session
    private var statusColor: Color {
      switch model.access {
      case .on: return .green
      case .limited: return .orange
      default: return .secondary
      }
    }
    var body: some View {
      SuiteStatus {
        Image(systemName: "lock.shield").foregroundStyle(.secondary)
        Text("Full Disk Access").fontWeight(.medium)
        Circle().fill(statusColor).frame(width: 7, height: 7).accessibilityHidden(true)
        Text(model.resetting ? "Updating…" : model.access.rawValue).foregroundStyle(.secondary)
          .help(
            "Estimated from access to protected Library folders. Open Permissions to check the macOS setting."
          )
        if model.access == .on || model.access == .limited {
          Button("Turn Off…") { model.confirmRevoke = true }
            .help("Remove Full Disk Access for BentoClean only")
        } else if model.access != .checking {
          Button(model.access == .off ? "Enable…" : "Check…") { openPrivacy("?Privacy_AllFiles") }
            .help("Open Full Disk Access in System Settings")
        }
        if model.includeShared {
          Divider().frame(height: 13)
          Text("Shared data enabled")
          Button("Lock") { model.lockShared() }
        }
        Spacer(minLength: 6)
        if model.agentEnabled {
          Label("MCP on", systemImage: "circle.fill").foregroundStyle(.orange)
          Button("Turn Off") { model.setAgent(false) }.help("Stop local agent access immediately")
        } else {
          Button("MCP off · Set Up…") { model.showAgents = true }.help(
            "Configure local agent access")
        }
        Divider().frame(height: 13)
        Button {
          model.checkAccess()
        } label: {
          Image(systemName: "arrow.clockwise")
        }
        .accessibilityLabel("Refresh permission status").help("Refresh permission status")
        Button("Permissions…") { model.showSkipped = true }.help(
          "Review permissions and skipped locations")
      }
      .disabled(model.busy || model.resetting)
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      ) { _ in model.checkAccess() }
      .onReceive(Timer.publish(every: 12, tolerance: 1, on: .main, in: .common).autoconnect()) { _ in
        if NSApp.isActive && !model.busy { model.checkAccess() }
      }
    }
  }

  struct AccessPanel: View {
    @ObservedObject var model: Session
    var body: some View {
      VStack(alignment: .leading, spacing: 16) {
        Label("Permissions", systemImage: "lock.shield").font(.title2.bold())
        Text("Full Disk Access · \(model.access.rawValue)").font(.headline)
        Text(
          "BentoClean estimates access by checking four protected Library folders. Check the switch in System Settings to confirm. Full Disk Access is optional and grants broad access to personal files. Reopen BentoClean if macOS requests it."
        ).fixedSize(horizontal: false, vertical: true)
        HStack {
          Button("Open Full Disk Access…") { openPrivacy("?Privacy_AllFiles") }.buttonStyle(
            .borderedProminent)
          Button("Show BentoClean in Finder") { reveal(Bundle.main.bundleURL) }
        }
        Divider()
        Text("Other macOS permissions").font(.headline)
        Text(
          "Review individual folder grants and app management in System Settings. BentoClean can’t read those switches. Shared data is a separate selection rule that resets after each scan."
        ).fixedSize(horizontal: false, vertical: true)
        HStack {
          Button("Files & Folders…") { openPrivacy("?Privacy_FilesAndFolders") }
          Button("Privacy & Security…") { openPrivacy("") }
        }
        if let report = model.report {
          Divider()
          Text("Skipped locations · \(report.skipped.count)").font(.headline)
          Text(
            "These paths were unreadable or redirected during the last scan. BentoClean skips symbolic links even with wider access."
          ).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
          if !report.skipped.isEmpty {
            ScrollView {
              Text(report.skipped.map(shortPath).joined(separator: "\n\n")).font(.callout)
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 96)
          }
        }
        HStack {
          if let report = model.report {
            Button("Rescan") {
              model.showSkipped = false
              model.scan(report.app.url)
            }
          }
          Spacer()
          Button("Done") { model.showSkipped = false }.keyboardShortcut(.defaultAction)
        }
      }.padding(24).frame(width: 520)
    }
  }

  struct SelectionBar: View {
    @ObservedObject var model: Session
    let report: Report
    var body: some View {
      let available = report.selectable(includeShared: model.includeShared)
      HStack(spacing: 9) {
        Button("Select All") { model.bulk(true) }.disabled(model.selected == available)
        Button("Deselect All") { model.bulk(false) }.disabled(model.selected.isEmpty)
        Button("Reset") { model.defaults() }.buttonStyle(.link).help(
          "Select the app and matching settings and caches")
        Spacer()
        if !report.skipped.isEmpty {
          Button {
            model.showSkipped = true
          } label: {
            Label("\(report.skipped.count) skipped", systemImage: "lock").lineLimit(1)
          }.buttonStyle(.link).help("Review skipped locations and permissions")
        }
      }.controlSize(.regular).padding(.horizontal, 20).padding(.bottom, 13)
    }
  }

  struct MatchSection: View {
    @ObservedObject var model: Session
    let kind: FileCategory
    let rows: [Row]
    var body: some View {
      let locked = kind == .group && !model.includeShared
      let picked = rows.filter { model.selected.contains($0.id) }.count
      VStack(alignment: .leading, spacing: 7) {
        HStack(spacing: 10) {
          SuiteSymbol(icon: kind.style.0, tint: kind.style.1)
          Text(kind.rawValue).font(.headline)
          Text(locked || kind == .system ? "\(rows.count)" : "\(picked)/\(rows.count)")
            .foregroundStyle(.secondary).monospacedDigit().font(.callout)
          Spacer()
          Text(model.sum(rows)).monospacedDigit().foregroundStyle(.secondary)
          if locked {
            Button("Allow Selection…") { model.askShared = true }.controlSize(.small)
          } else if kind != .system && kind != .app {
            if kind == .group { Button("Lock") { model.lockShared() }.buttonStyle(.link) }
            Button("All") {
              model.selected.formUnion(rows.filter { $0.allowed(model.includeShared) }.map(\.id))
            }.disabled(picked == rows.count).help("Select all in this section")
            Button("None") { model.selected.subtract(rows.map(\.id)) }.disabled(picked == 0).help(
              "Deselect this section")
          }
        }.controlSize(.small)
        if kind == .group {
          Text(
            locked
              ? "Excluded from Select All. Allow selection for this scan to include shared data."
              : "Shared data is selectable for this scan. Removing it may affect other apps."
          ).font(.callout).foregroundStyle(.secondary)
        }
        VStack(spacing: 0) {
          ForEach(rows) { row in
            if row.id != rows.first?.id { Divider().padding(.leading, 40) }
            FileLine(model: model, row: row)
          }
        }.modifier(SuiteSurface())
      }
    }
  }

  struct Review: View {
    @ObservedObject var model: Session
    let report: Report
    var body: some View {
      VStack(spacing: 0) {
        HStack(spacing: 14) {
          ProductIcon(app: report.app, size: 60)
          VStack(alignment: .leading, spacing: 5) {
            Text(report.app.name).font(.title.bold()).lineLimit(1).truncationMode(.middle)
            Text(report.app.bundleID).font(.callout).foregroundStyle(.secondary).lineLimit(1)
              .truncationMode(.middle).textSelection(.enabled)
          }
          Spacer()
          VStack(alignment: .trailing, spacing: 2) {
            Text(model.sum(report.rows)).font(.title2.bold()).monospacedDigit()
            Text("Total found").font(.caption).foregroundStyle(.secondary)
          }.help("Estimated logical size. ≥ indicates a partial total.")
          Button {
            model.scan(report.app.url)
          } label: {
            Image(systemName: "arrow.clockwise")
          }.help("Scan again")
          Button {
            model.clear()
          } label: {
            Image(systemName: "xmark")
          }.help("Close review")
        }.padding(.horizontal, 20).padding(.vertical, 14)
        SelectionBar(model: model, report: report)
        Divider()
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 18) {
            HStack {
              Text("\(report.rows.count - 1) related items").font(.headline)
              Spacer()
              if model.looking {
                ProgressView().controlSize(.small)
                Text("Searching Spotlight…").foregroundStyle(.secondary)
              } else if let hits = model.indexed, !hits.isEmpty {
                Text(
                  hits.count == 1
                    ? "+ 1 Spotlight match below" : "+ \(hits.count) Spotlight matches below"
                ).foregroundStyle(.secondary)
              } else if model.indexError != nil {
                Button("Retry Spotlight") { model.searchDisk() }.buttonStyle(.link)
              }
            }.font(.callout)
            if model.products.contains(where: {
              $0.id != report.app.id && $0.bundleID == report.app.bundleID
            }) {
              Label(
                "Another installed copy uses this identifier. Both copies may use these files.",
                systemImage: "exclamationmark.triangle"
              ).foregroundStyle(.orange)
            }
            ForEach(FileCategory.allCases, id: \.rawValue) { kind in
              let rows = report.rows.filter { FileCategory.of($0) == kind }
              if !rows.isEmpty { MatchSection(model: model, kind: kind, rows: rows) }
            }
            if let indexed = model.indexed { IndexedList(matches: indexed) }
            if let error = model.indexError { Text(error).foregroundStyle(.secondary) }
          }.padding(20)
        }
        Divider()
        HStack {
          VStack(alignment: .leading, spacing: 3) {
            Text(
              "\(model.selected.count) of \(report.selectable(includeShared:model.includeShared).count) selected"
            ).fontWeight(.semibold)
            if model.keepingApp && !model.selected.isEmpty {
              Text("Keeping the application").font(.caption).foregroundStyle(.secondary)
            }
            Text(model.selected.isEmpty ? "Nothing selected" : model.total).foregroundStyle(
              .secondary
            ).font(.callout).help("Estimated file size. A dash means the size is unavailable.")
          }
          Spacer()
          Button {
            model.agentRequested = false
            model.request()
          } label: {
            Label("Move to Trash…", systemImage: "trash")
          }
          .buttonStyle(.borderedProminent).controlSize(.large).disabled(model.selected.isEmpty)
        }.padding(.horizontal, 20).padding(.vertical, 15)
      }
    }
  }

  struct ResultView: View {
    @ObservedObject var model: Session
    let title: String
    var body: some View {
      VStack(spacing: 15) {
        Image(
          systemName: model.failures.isEmpty
            ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
        )
        .font(.system(size: 48)).foregroundStyle(model.failures.isEmpty ? Color.teal : Color.orange)
        Text(title).font(.title.bold())
        if !model.last.isEmpty {
          Text("Undo is available until the next removal or until you quit.").foregroundStyle(
            .secondary)
        }
        if !model.failures.isEmpty {
          ScrollView {
            Text(model.failures.joined(separator: "\n\n")).textSelection(.enabled).frame(
              maxWidth: .infinity, alignment: .leading)
          }.frame(maxHeight: 150)
        }
        HStack {
          if !model.last.isEmpty { Button("Undo Last Removal") { model.run(undo: true) } }
          Button("Done") { model.clear() }.buttonStyle(.borderedProminent)
        }.controlSize(.large)
      }.padding(32).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  struct MainWindow: View {
    @ObservedObject var model: Session
    var body: some View {
      VStack(spacing: 0) {
        content.disabled(model.resetting)
        Divider()
        PermissionStrip(model: model)
      }
      .onAppear { model.checkAccess() }
      .alert("Turn off Full Disk Access?", isPresented: $model.confirmRevoke) {
        Button("Cancel", role: .cancel) {}
        Button("Turn Off", role: .destructive) { model.turnOffAccess() }
      } message: {
        Text(
          "This resets only BentoClean’s Full Disk Access. Protected files may disappear from future scans. macOS may quit BentoClean, which clears the current selection and any pending undo."
        )
      }
      .alert("Check Full Disk Access in Settings", isPresented: $model.revokeFallback) {
        Button("Open Settings…") { openPrivacy("?Privacy_AllFiles") }
        Button("Close", role: .cancel) {}
      } message: {
        Text(
          "BentoClean couldn’t confirm that access is off. Check the BentoClean switch in System Settings, then quit and reopen the app."
        )
      }
    }
    private var content: some View {
      HStack(spacing: 0) {
        AppSidebar(model: model)
        Divider()
        Group {
          if let app = model.scanning {
            ProgressView("Scanning \(app.name)…")
          } else if let report = model.report {
            Review(model: model, report: report)
          } else if let title = model.receipt {
            ResultView(model: model, title: title)
          } else {
            Welcome(model: model)
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .frame(minWidth: SuiteStyle.minimumWindow.width, minHeight: SuiteStyle.minimumWindow.height)
      .background(Color(nsColor: .windowBackgroundColor))
      .disabled(model.busy)
      .overlay {
        if model.targeting {
          RoundedRectangle(cornerRadius: 15).strokeBorder(
            Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8])
          ).padding(8).allowsHitTesting(false)
        }
        if model.busy {
          ZStack {
            Color.black.opacity(0.12)
            ProgressView("Moving files…").padding(26).background(
              .regularMaterial, in: RoundedRectangle(cornerRadius: 14))
          }
        }
      }
      .dropDestination(for: URL.self) { urls, _ in
        guard let url = urls.first, urls.count == 1, url.isFileURL, !model.busy else {
          return false
        }
        model.scan(url)
        return true
      } isTargeted: {
        model.targeting = $0
      }
      .toolbar {
        if !model.last.isEmpty {
          Button {
            model.run(undo: true)
          } label: {
            Label("Undo Last Removal", systemImage: "arrow.uturn.backward")
          }.disabled(model.busy).help("Undo last removal")
        }
        Button {
          model.refresh()
        } label: {
          Label("Refresh App List", systemImage: "arrow.clockwise")
        }.disabled(model.busy).help("Refresh app list")
        Button {
          model.showHelp = true
        } label: {
          Label("How It Works", systemImage: "questionmark.circle")
        }.help("How it works")
      }
      .onReceive(
        NSWorkspace.shared.notificationCenter.publisher(
          for: NSWorkspace.didLaunchApplicationNotification)
      ) { _ in model.updateRunning() }
      .onReceive(
        NSWorkspace.shared.notificationCenter.publisher(
          for: NSWorkspace.didTerminateApplicationNotification)
      ) { _ in model.updateRunning() }
      .alert(
        "BentoClean",
        isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })
      ) {
        Button("OK") { model.message = nil }
      } message: {
        Text(model.message ?? "")
      }
      .alert(model.confirmationTitle, isPresented: $model.confirmation) {
        Button("Cancel", role: .cancel) {}
        Button("Move to Trash", role: .destructive) { model.run(undo: false) }
      } message: {
        Text(model.confirmationMessage)
      }
      .alert("Allow shared data selection?", isPresented: $model.askShared) {
        Button("Cancel", role: .cancel) {}
        Button("Allow for This Scan") { model.includeShared = true }
      } message: {
        Text(
          "Select All will include shared app data for this scan. Other apps may depend on these files. Allowing selection does not move or check anything."
        )
      }
      .sheet(isPresented: $model.showAgents) { AgentPanel(model: model) }
      .alert(
        "Open an app for a local agent?",
        isPresented: Binding(
          get: { model.agentOpen != nil }, set: { if !$0 { model.agentOpen = nil } }),
        presenting: model.agentOpen
      ) { app in
        Button("Cancel", role: .cancel) {}
        Button("Open") {
          if let current = try? Product(app.url), current.stamp == app.stamp,
            current.bundleID == app.bundleID
          {
            NSWorkspace.shared.open(app.url)
          } else {
            model.message = "The app changed. Refresh the list and try again."
          }
        }
      } message: { app in
        Text("Launch " + app.name + " at " + app.id + "?")
      }
      .alert("A local agent requested Undo", isPresented: $model.agentUndo) {
        Button("Cancel", role: .cancel) {}
        Button("Restore Items") { model.run(undo: true) }
      } message: {
        Text(
          "Restore \(model.last.count) items from the last batch? Existing files won’t be overwritten."
        )
      }
      .sheet(isPresented: $model.showSkipped) { AccessPanel(model: model) }
      .alert("How BentoClean works", isPresented: $model.showHelp) {
        Button("OK") {}
      } message: {
        Text(
          "Choose a third-party app or drop it here. BentoClean checks Library, caches, temporary folders, helpers, and Spotlight. Uncheck the app to keep it. Review personal data and possible matches carefully. Use the magnifying glass to inspect a file.\n\nShared app data is locked until you allow selection. Use the bottom bar for permissions. For drivers, VPNs and system extensions, use the developer’s uninstaller. BentoClean can miss unusual or protected files. It never empties the Trash."
        )
      }
    }
  }

  final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  }
  #if !INTEGRATION
    @main struct CleanEntry {
      @MainActor static func main() {
        guard CommandLine.arguments.contains(UtilityHost.backgroundArgument) else {
          BentoClean.main()
          return
        }
        _ = NSApplication.shared
        let model = Session()
        let host = UtilityHost(title: "BentoClean", size: NSSize(width: 1000, height: 710)) {
          MainWindow(model: model)
        }
        host.canUnload = {
          !model.showAgents && !model.busy && !model.confirmation && !model.agentUndo &&
          model.agentOpen == nil && !model.showHelp && !model.askShared && !model.confirmRevoke &&
          !model.showSkipped && !model.resetting && !model.revokeFallback && model.message == nil
        }
        host.quitOnClose = true
        host.onStart = { host in
          model.showWindow = { [weak host] in host?.present() }
          model.startServices()
        }
        host.run()
      }
    }

    struct BentoClean: App {
      @StateObject private var model = Session()
      @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
      var body: some Scene {
        Window("BentoClean", id: "main") {
          MainWindow(model: model).onAppear { model.startServices() }
        }.defaultSize(width: 1000, height: 710)
      }
    }
  #endif

#endif
