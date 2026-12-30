import SwiftUI

// Vector layers avoid creating a separate Canvas surface for each 24-point chart.
private struct SparklinePath: Shape {
  let samples: [Double]
  let ceiling: Double?
  let area: Bool
  func path(in rect: CGRect) -> Path {
    var stroke = Path()
    guard !samples.isEmpty else { return stroke }
    let peak = max(1, ceiling ?? samples.max() ?? 1)
    let interval = rect.width / CGFloat(max(1, samples.count - 1))
    let base = rect.height - 2
    for (i, value) in samples.enumerated() {
      let x = rect.width - CGFloat(samples.count - 1 - i) * interval
      let y = base - (base - 1) * min(1, value / peak)
      if i == 0 {
        stroke.move(to: .init(x: x, y: y))
      } else {
        stroke.addLine(to: .init(x: x, y: y))
      }
    }
    if area {
      stroke.addLine(to: .init(x: rect.width, y: rect.height))
      stroke.addLine(
        to: .init(x: rect.width - CGFloat(samples.count - 1) * interval, y: rect.height))
      stroke.closeSubpath()
    }
    return stroke
  }
}
private struct Sparkline: View {
  let samples: [Double]
  var ceiling: Double? = nil
  var body: some View {
    ZStack(alignment: .topTrailing) {
      SparklinePath(samples: samples, ceiling: ceiling, area: true).fill(
        LinearGradient(
          colors: [.white.opacity(0.32), .white.opacity(0.02)], startPoint: .top, endPoint: .bottom)
      )
      SparklinePath(samples: samples, ceiling: ceiling, area: false).stroke(
        .white.opacity(0.95), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
      if let last = samples.last {
        let peak = max(1, ceiling ?? samples.max() ?? 1)
        Circle().fill(.white).frame(width: 4, height: 4).offset(
          x: 1, y: 20 - 21 * min(1, last / peak))
      }
    }.frame(height: 24).accessibilityHidden(true)
  }
}

private struct AppFacts {
  let version: String?
  let url: URL
  let icon: NSImage
  init(_ app: BarApp) {
    url = app.url
    version = BentoBundle.version(at: app.url)
    icon = NSWorkspace.shared.icon(forFile: app.url.path)
  }
}

private final class BarWidgetState: ObservableObject {
  @Published var runningOnly = false
  @Published var copied = false
  @Published var search = ""
  @Published var hovered: String?
  @Published var facts: [String: AppFacts] = [:]
}

struct BarWidget: View {
  @StateObject private var ui = BarWidgetState()
  @ObservedObject var model: BarModel
  @Environment(\.colorScheme) private var scheme
  @StateObject private var metrics = WidgetMetrics()
  @FocusState private var searching: Bool

  private var groups: [BarGroup] { model.state.visibleGroups }
  private var group: BarGroup? { groups.first { $0.id == model.widgetSelection } ?? groups.first }
  private var kind: WidgetKind { group?.widgetKind ?? .apps }
  let layout: DashboardLayout
  let close: () -> Void
  let edit: (String?) -> Void
  private var accent: Color { group.map(tint) ?? .indigo }
  private func count(_ g: BarGroup) -> Int {
    g.visibleMembers.filter { model.running.contains($0.id) }.count
  }
  private func showEditor() {
    close()
    edit(group?.id)
  }

  var body: some View {
    let demand = DashboardDemand(groups: groups, selected: group?.id)
    VStack(spacing: 15) {
      if let group {
        let query = ui.search.trimmingCharacters(in: .whitespacesAndNewlines)
        let members = group.widgetRows(running: model.running, runningOnly: ui.runningOnly)
          .filter {
            query.isEmpty || model.app($0.id)?.name.localizedCaseInsensitiveContains(query) == true
          }
        header(group, members)
        overview
        HStack(alignment: .top, spacing: 16) {
          if layout.size.width >= 745 {
            Group {
              if layout.size.height - layout.overviewHeight < 437 {
                ScrollView { dashboard(group).frame(minHeight: 320) }
              } else {
                dashboard(group)
              }
            }.frame(width: min(275, layout.size.width * 0.28))
          }
          VStack(spacing: 9) {
            listHeader(group)
            if members.isEmpty {
              VStack(spacing: 9) {
                Image(systemName: query.isEmpty ? "square.grid.2x2" : "magnifyingglass").font(
                  .title2
                )
                .foregroundStyle(.secondary)
                Text(
                  !query.isEmpty
                    ? "No matching apps"
                    : ui.runningOnly ? "No apps running in this group" : "No visible apps"
                ).font(.headline)
                Button(!query.isEmpty ? "Clear Search" : ui.runningOnly ? "Show All" : "Edit Group") {
                  if !query.isEmpty {
                    ui.search = ""
                  } else if ui.runningOnly {
                    ui.runningOnly = false
                  } else {
                    showEditor()
                  }
                }
              }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
              if group.effectiveLayout == .rows { columnTitles }
              ScrollView {
                if layout.size.width < 745 {
                  dashboard(group).frame(height: 300).padding(.bottom, 8)
                }
                if group.effectiveLayout == .rows {
                  LazyVStack(spacing: 3) { ForEach(members) { member in row(member) } }
                } else {
                  LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 8)], spacing: 8) {
                    ForEach(members) { member in tile(member) }
                  }
                }
              }.id(group.id + query + String(ui.runningOnly)).scrollIndicators(.automatic)
            }
          }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
      } else {
        HStack {
          Spacer()
          closeButton
        }
        Spacer()
        Image(systemName: "square.grid.2x2").font(.largeTitle).foregroundStyle(.secondary)
        Text(model.state.enabled ? "No visible groups" : "BentoBar is off").font(.title3.bold())
        if !model.state.enabled {
          Button("Enable BentoBar") { model.perform("settings", ["enabled": true]) }
        } else {
          Button("Manage Groups", action: showEditor)
        }
        Spacer()
      }
    }
    .padding(18).frame(width: layout.size.width, height: layout.size.height)
    .background(Color(nsColor: .windowBackgroundColor))
    .task(id: demand.ids) {
      await metrics.watchApps(demand.ids)
    }
    .task(id: [demand.network, demand.utilities]) { await metrics.watch(demand) }
    .task(id: ArtworkKey(selection: group?.id, running: model.running,
                         groups: groups, apps: model.apps.map(\.url))) {
      let urls = artworkURLs(demand)
      var next = [String: AppFacts]()
      for (id, url) in urls {
        guard let app = model.app(id) else { continue }
        next[id] = ui.facts[id]?.url == url ? ui.facts[id] : AppFacts(app)
      }
      ui.facts = next
    }
    .onChange(of: group?.id) { _, _ in
      ui.copied = false
      ui.search = ""
      ui.runningOnly = false
      ui.hovered = nil
    }
    .onExitCommand { if ui.search.isEmpty { close() } else { ui.search = "" } }
  }

  private struct ArtworkKey: Equatable {
    var selection: String?
    var running: Set<String>
    var groups: [BarGroup]
    var apps: [URL]
  }

  // Only the focused group and up to three preview icons per card are visible.
  private func artworkURLs(_ demand: DashboardDemand) -> [String: URL] {
    var ids = demand.ids
    if layout.cardHeight > 70 {
      for item in groups where item.widgetKind == .apps {
        let members = item.visibleMembers
        let active = members.filter { model.running.contains($0.id) }
        ids.formUnion((active.isEmpty ? members : active).prefix(3).map(\.id))
      }
    }
    return Dictionary(uniqueKeysWithValues: ids.compactMap { id in model.app(id).map { (id, $0.url) } })
  }

  private var closeButton: some View {
    Button(action: close) {
      Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundStyle(.secondary)
    }.buttonStyle(.plain).accessibilityLabel("Close widget")
  }

  private func header(_ group: BarGroup, _ members: [BarMember]) -> some View {
    HStack(spacing: 12) {
      BentoAppBadge()
      Text("BentoBar").font(.system(size: 20, weight: .bold))
      if layout.size.width >= 880 {
        Divider().frame(height: 17)
        Text("\(groups.count) groups").foregroundStyle(.secondary)
      }
      Spacer(minLength: 4)
      if model.state.hasDivider {
        Button(model.state.collapsed ? "Expand" : "Collapse") {
          model.perform("settings", ["collapsed": !model.state.collapsed])
        }.buttonStyle(.link)
      }
      commandBar(group, members).frame(maxWidth: 310)
      Button {
        close()
        BentoHomeButton.goHome()
      } label: {
        Image(systemName: "square.grid.2x2.fill").frame(width: 24, height: 24)
      }.buttonStyle(.plain).help("Bento Launcher").accessibilityLabel("Bento Launcher")
      Button(action: showEditor) {
        Image(systemName: "square.and.pencil").frame(width: 24, height: 24)
      }.buttonStyle(.plain).help("Manage groups").accessibilityLabel("Manage groups")
      closeButton
    }.frame(height: 37)
  }

  private func listHeader(_ group: BarGroup) -> some View {
    HStack(spacing: 10) {
      Text(group.name).font(.system(size: 19, weight: .bold)).lineLimit(1)
      Text("\(count(group)) of \(group.visibleMembers.count) running").font(.callout)
        .monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
      Spacer()
      let tiles = group.effectiveLayout == .tiles
      Button {
        model.perform("edit_group", ["groupID": group.id, "layout": tiles ? "rows" : "tiles"])
      } label: {
        Image(systemName: tiles ? "list.bullet" : "square.grid.2x2").frame(width: 24, height: 22)
      }.buttonStyle(.plain).help(tiles ? "Switch to rows" : "Switch to tiles")
        .accessibilityLabel(tiles ? "Switch to rows" : "Switch to tiles")
      Picker("Filter", selection: $ui.runningOnly) {
        Text("All").tag(false)
        Text("Running").tag(true)
      }.pickerStyle(.segmented).controlSize(.small).labelsHidden().fixedSize()
    }.frame(height: 30)
  }

  private var overview: some View {
    let columns = layout.columns
    let height = layout.cardHeight
    let grid = LazyVGrid(
      columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8
    ) {
      ForEach(groups) { item in
        groupCard(item, height: height)
      }
    }
    let total = layout.overviewHeight
    return Group {
      if total > layout.size.height * 0.52 {
        ScrollView { grid }.frame(height: layout.size.height * 0.48)
      } else {
        grid.frame(height: total)
      }
    }
  }

  private func tint(_ item: BarGroup) -> Color {
    switch item.widgetKind {
    case .network: return Color(red: 0.0, green: 0.42, blue: 0.46)
    case .utilities: return Color(red: 0.24, green: 0.29, blue: 0.74)
    case .apps:
      switch item.symbol {
      case "camera", "heart", "music.note": return Color(red: 0.72, green: 0.19, blue: 0.40)
      case "hammer", "gearshape", "bolt": return Color(red: 0.67, green: 0.33, blue: 0.07)
      case "bubble.left.and.bubble.right", "book": return Color(red: 0.10, green: 0.38, blue: 0.73)
      case "folder", "globe": return Color(red: 0.04, green: 0.43, blue: 0.33)
      default: return Color(red: 0.40, green: 0.23, blue: 0.72)
      }
    }
  }

  private func groupCard(_ item: BarGroup, height: CGFloat) -> some View {
    let selected = group?.id == item.id
    let color = tint(item)
    let members = item.visibleMembers
    let active = members.filter { model.running.contains($0.id) }
    let status = "\(active.count) of \(members.count) running"
    return Button {
      model.widgetSelection = item.id
    } label: {
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 5) {
          Image(systemName: item.symbol).font(.system(size: 12, weight: .semibold))
            .foregroundStyle(selected ? .white : color).brightness(
              !selected && scheme == .dark ? 0.22 : 0)
          Text(item.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            .minimumScaleFactor(0.78)
        }
        Text(status).font(.system(size: 11, weight: .medium)).monospacedDigit()
          .foregroundStyle(selected ? Color.white.opacity(0.88) : Color.secondary)
        if height > 70 {
          Spacer(minLength: 0)
          Group {
            switch item.widgetKind {
            case .utilities:
              Label(
                metrics.cpu.last.map { "\(Int($0.rounded()))% CPU" } ?? "Measuring…",
                systemImage: "cpu")
            case .network:
              Label(
                metrics.traffic.last.map { TransferRate.formatted($0.down) }
                  ?? (metrics.noLink ? "No link" : "Measuring…"),
                systemImage: "arrow.down.circle.fill")
            case .apps:
              HStack(spacing: 1) {
                let shown = active.isEmpty ? members : active
                ForEach(shown.prefix(3)) { member in
                  if let app = model.app(member.id) {
                    icon(app, 24).opacity(active.isEmpty ? 0.6 : 1)
                  }
                }
                if shown.count > 3 {
                  Text("+\(shown.count-3)").font(.caption.bold()).padding(.leading, 2)
                }
                if shown.isEmpty { Text("Empty").font(.caption) }
              }.accessibilityHidden(true)
            }
          }.font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.77)
            .frame(height: 24)
        }
      }.padding(.horizontal, 10).padding(.vertical, height > 70 ? 11 : 8)
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: height)
        .foregroundStyle(selected ? Color.white : Color.primary)
        .background {
          RoundedRectangle(cornerRadius: 14).fill(
            selected
              ? AnyShapeStyle(color.gradient)
              : AnyShapeStyle(Color(nsColor: .controlBackgroundColor)))
        }
        .overlay(
          RoundedRectangle(cornerRadius: 14).stroke(
            selected ? Color.clear : Color.primary.opacity(0.085))
        )
        .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(item.name).accessibilityValue(status)
      .accessibilityAddTraits(selected ? .isSelected : []).help(item.name + " · " + status)
  }

  private func dashboard(_ group: BarGroup) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Image(systemName: group.symbol)
        Text(
          kind == .apps ? "App memory" : kind == .network ? "Network activity" : "System activity"
        )
        .font(.headline)
      }.foregroundStyle(.white.opacity(0.88))
      if kind == .apps {
        memorySummary(group)
      } else {
        let last = metrics.traffic.last
        let blank = metrics.noLink ? "No link" : "Measuring…"
        if kind == .network {
          metric(
            "Download", "arrow.down.circle.fill",
            last.map { TransferRate.formatted($0.down) } ?? blank
          ) {
            Sparkline(samples: metrics.traffic.map(\.down))
          }
          metric(
            "Upload", "arrow.up.circle.fill", last.map { TransferRate.formatted($0.up) } ?? blank
          ) {
            Sparkline(samples: metrics.traffic.map(\.up))
          }
        } else {
          metric(
            "CPU usage", "cpu", metrics.cpu.last.map { "\(Int($0.rounded()))%" } ?? "Measuring…"
          ) {
            Sparkline(samples: metrics.cpu, ceiling: 100)
          }
          metric(
            "Disk available", "internaldrive",
            metrics.disk.map {
              ByteCountFormatter.string(fromByteCount: $0.free, countStyle: .file)
            } ?? "—"
          ) {
            meter(metrics.disk.map { Double($0.free) / Double($0.total) } ?? 0)
          }
        }
        Spacer(minLength: 0)
        Text("Mac-wide · Up to 30 seconds").font(.caption).foregroundStyle(
          .white.opacity(0.8))
        quickActions
      }
    }.padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .foregroundStyle(.white)
      .background(
        accent.overlay(
          LinearGradient(
            colors: [.clear, .black.opacity(0.36)], startPoint: .topLeading,
            endPoint: .bottomTrailing)
        ).clipShape(RoundedRectangle(cornerRadius: 18)))
  }

  private func meter(_ fraction: Double) -> some View {
    GeometryReader { space in
      Capsule().fill(.white.opacity(0.2)).overlay(alignment: .leading) {
        Capsule().fill(.white.opacity(0.94)).frame(
          width: space.size.width * min(1, max(0, fraction)))
      }
    }.frame(height: 5)
  }

  private func memorySummary(_ group: BarGroup) -> some View {
    let items: [(BarApp, UInt64)] = group.visibleMembers.compactMap { member in
      guard model.running.contains(member.id), let app = model.app(member.id),
        let size = metrics.readings[member.id]?.bytes
      else { return nil }
      return (app, size)
    }.sorted { $0.1 > $1.1 }
    let total = items.reduce(UInt64(0)) { $0 + $1.1 }
    return VStack(alignment: .leading, spacing: 12) {
      Text(items.isEmpty ? "—" : AppReading.memory(total))
        .font(.system(size: 33, weight: .bold, design: .rounded)).monospacedDigit()
      Text(
        items.isEmpty
          ? (count(group) == 0 ? "No apps running" : "No readings available")
          : "\(items.count) of \(count(group)) running apps measured"
      )
      .font(.callout).foregroundStyle(.white.opacity(0.86))
      Divider().overlay(.white.opacity(0.25))
      ForEach(items.prefix(3), id: \.0.id) { app, bytes in
        VStack(spacing: 6) {
          HStack {
            Text(app.name).lineLimit(1)
            Spacer()
            Text(AppReading.memory(bytes)).monospacedDigit()
          }.font(.system(size: 12, weight: .medium))
          meter(Double(bytes) / Double(max(1, total)))
        }
      }
      Spacer(minLength: 0)
      Text("Resident memory of main processes. Helpers are excluded.").font(.caption)
        .foregroundStyle(.white.opacity(0.82)).fixedSize(horizontal: false, vertical: true)
    }
  }
  private func metric<Chart: View>(
    _ label: String, _ symbol: String, _ value: String, @ViewBuilder chart: () -> Chart
  ) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Label(label, systemImage: symbol).font(.system(size: 12, weight: .semibold)).opacity(0.87)
      Text(value).font(.system(size: 23, weight: .bold, design: .rounded)).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.72)
      chart()
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  private func icon(_ app: BarApp, _ size: CGFloat) -> some View {
    (ui.facts[app.id].map { Image(nsImage: $0.icon) } ?? Image(systemName: "app"))
      .resizable().frame(
        width: size, height: size)
  }
  private func activate(_ app: BarApp) {
    close()
    if app.helper { model.reveal(app.id) } else { model.open(app.id) }
  }

  private var snapshot: String? {
    if kind == .network, let rate = metrics.traffic.last {
      return "Download " + TransferRate.formatted(rate.down) + " · Upload "
        + TransferRate.formatted(rate.up)
    }
    if kind == .utilities, let cpu = metrics.cpu.last, let disk = metrics.disk {
      return "CPU \(Int(cpu.rounded()))% · Disk available "
        + ByteCountFormatter.string(fromByteCount: disk.free, countStyle: .file)
    }
    return nil
  }

  private var quickActions: some View {
    HStack(spacing: 8) {
      let network = kind == .network
      Button(network ? "Network" : "Storage", systemImage: "gearshape") {
        let pane = network ? "com.apple.Network-Settings.extension" : "com.apple.settings.Storage"
        if let url = URL(string: "x-apple.systempreferences:" + pane) {
          close()
          NSWorkspace.shared.open(url)
        }
      }
      Button(
        ui.copied ? "Copied" : (network ? "Copy rates" : "Copy stats"),
        systemImage: ui.copied ? "checkmark" : "doc.on.doc"
      ) {
        guard let snapshot else { return }
        NSPasteboard.general.clearContents()
        ui.copied = NSPasteboard.general.setString(snapshot, forType: .string)
      }.disabled(snapshot == nil || ui.copied)
        .task(id: ui.copied) {
          guard ui.copied else { return }
          do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
          ui.copied = false
        }
    }.buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)
      .font(.callout.weight(.medium)).frame(maxWidth: .infinity)
  }

  private func commandBar(_ group: BarGroup, _ members: [BarMember]) -> some View {
    let first = members.lazy.compactMap { model.app($0.id) }.first
    return HStack(spacing: 10) {
      Menu {
        Button("Edit Group…", systemImage: "pencil", action: showEditor)
        Divider()
        Picker(
          "Dashboard",
          selection: Binding(
            get: { group.widget?.rawValue ?? "auto" },
            set: {
              model.perform("edit_group", ["groupID": group.id, "widget": $0])
            })
        ) {
          Text("Automatic").tag("auto")
          ForEach(WidgetKind.allCases, id: \.rawValue) { item in Text(item.title).tag(item.rawValue)
          }
        }.pickerStyle(.inline)
      } label: {
        Image(systemName: "slider.horizontal.3").frame(width: 24, height: 26)
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help("Customize this group").accessibilityLabel("Customize this group")
      Divider().frame(height: 17)
      Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
      TextField("Find in " + group.name, text: $ui.search)
        .textFieldStyle(.plain).focused($searching)
        .onSubmit {
          if !ui.search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let first {
            activate(first)
          }
        }
      if !ui.search.isEmpty {
        Button {
          ui.search = ""
          searching = true
        } label: {
          Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
        }
        .buttonStyle(.plain).accessibilityLabel("Clear search")
      }
      Button {
        if !ui.search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let first {
          activate(first)
        } else {
          searching = true
        }
      } label: {
        Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
          .frame(width: 24, height: 24).background(accent, in: Circle())
      }.buttonStyle(.plain).disabled(
        first == nil || ui.search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      )
      .opacity(first == nil || ui.search.isEmpty ? 0.45 : 1)
      .help("Open first match").accessibilityLabel("Open first match")
    }.padding(.leading, 14).padding(.trailing, 8).frame(height: 36)
      .background(.regularMaterial, in: Capsule()).overlay(Capsule().stroke(.primary.opacity(0.09)))
  }

  private func actions(_ member: BarMember, _ app: BarApp) -> some View {
    Menu {
      if let group {
        Button(
          member.pinned == true ? "Unpin" : "Pin to Top",
          systemImage: member.pinned == true ? "pin.slash" : "pin"
        ) {
          model.perform(
            "edit_app",
            ["groupID": group.id, "bundleID": member.id, "pinned": member.pinned != true])
        }
      }
      if model.running.contains(app.id) && !app.helper {
        Button("Hide Windows", systemImage: "eye.slash") { model.hideWindows(app.id) }
      }
      Button("Show in Finder", systemImage: "folder") {
        close()
        model.reveal(app.id)
      }
    } label: {
      Image(systemName: "ellipsis.circle").font(.system(size: 15)).frame(width: 20, height: 20)
    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
      .accessibilityLabel("More actions for \(app.name)")
  }

  @ViewBuilder private func tile(_ member: BarMember) -> some View {
    if let app = model.app(member.id) {
      let active = model.running.contains(app.id)
      let action = app.helper ? "Finder" : active ? "Show" : "Open"
      ZStack(alignment: .topTrailing) {
        Button {
          activate(app)
        } label: {
          VStack(spacing: 4) {
            icon(app, 35)
            Text(app.name).lineLimit(1).font(.system(size: 12, weight: .semibold))
              .minimumScaleFactor(0.84)
            HStack(spacing: 4) {
              if active { Circle().fill(.green).frame(width: 6, height: 6) }
              Text(ui.hovered == app.id || app.helper ? action : active ? "Running" : "Open")
                .font(.caption).foregroundStyle(.secondary)
            }
          }.padding(.horizontal, 4).frame(maxWidth: .infinity).frame(height: 83).contentShape(
            Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(
          "\(action) \(app.name)" + (active ? ", running" : "")
        )
        .help("\(action) \(app.name)")
        actions(member, app).padding(5)
      }.overlay(alignment: .topLeading) {
        if member.pinned == true {
          Image(systemName: "pin.fill").font(.caption).foregroundStyle(accent).padding(8)
            .accessibilityLabel("Pinned")
        }
      }.background(
        ui.hovered == app.id ? accent.opacity(0.16) : Color.primary.opacity(0.055),
        in: RoundedRectangle(cornerRadius: 14)
      )
      .onHover { inside in ui.hovered = inside ? app.id : nil }
    } else {
      Text(member.id + " · Unavailable").font(.caption).lineLimit(3).frame(height: 83)
    }
  }

  private var compact: Bool { layout.size.width < 910 }
  private var columnTitles: some View {
    HStack(spacing: 10) {
      Text("App").frame(maxWidth: .infinity, alignment: .leading)
      Text("Status").frame(width: 86, alignment: .leading)
      if !compact { Text("Uptime").frame(width: 72, alignment: .leading) }
      Text("Memory").frame(width: 78, alignment: .trailing).help(
        "Resident memory of the app’s main process")
      Color.clear.frame(width: 90, height: 1)
    }.padding(.horizontal, 12).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
  }

  @ViewBuilder private func row(_ member: BarMember) -> some View {
    if let app = model.app(member.id) {
      let active = model.running.contains(app.id)
      let reading = active ? metrics.readings[app.id] : nil
      let action = app.helper ? "Finder" : active ? "Show" : "Open"
      let status =
        !active
        ? "Closed"
        : reading?.frontmost == true ? "In focus" : reading?.hidden == true ? "Hidden" : "Running"
      HStack(spacing: 10) {
        Button {
          activate(app)
        } label: {
          HStack(spacing: 10) {
            HStack(spacing: 8) {
              icon(app, 33)
              VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                  Text(app.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                  if member.pinned == true {
                    Image(systemName: "pin.fill").foregroundStyle(accent).font(.caption)
                  }
                }
                if let version = ui.facts[app.id]?.version {
                  Text("v" + version).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
              }
            }.frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 5) {
              Circle().fill(active ? Color.green : Color.secondary.opacity(0.5)).frame(
                width: 7, height: 7)
              Text(status)
            }.frame(width: 86, alignment: .leading)
            if !compact {
              Text(reading?.duration(now: Date()) ?? "—").frame(width: 72, alignment: .leading)
                .monospacedDigit()
            }
            Text(reading?.bytes.map(AppReading.memory) ?? "—").monospacedDigit().lineLimit(1)
              .frame(width: 78, alignment: .trailing)
            Text(action).font(.callout.weight(.semibold)).foregroundStyle(Color.accentColor)
              .frame(width: 60, alignment: .trailing)
          }.font(.callout).contentShape(Rectangle())
        }.buttonStyle(.plain).help("\(action) \(app.name) · \(app.id)")
        actions(member, app)
      }.padding(.horizontal, 12).frame(height: 45)
        .background(
          ui.hovered == member.id ? accent.opacity(0.12) : Color(nsColor: .controlBackgroundColor),
          in: RoundedRectangle(cornerRadius: 10)
        )
        .onHover { inside in ui.hovered = inside ? member.id : nil }
    } else {
      Text(member.id + " · Unavailable").lineLimit(1).foregroundStyle(.secondary).frame(height: 45)
    }
  }
}
