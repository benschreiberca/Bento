import SwiftUI

private struct Sparkline: View {
  let samples: [Double]
  var ceiling: Double? = nil
  var body: some View {
    Canvas { context, size in
      guard !samples.isEmpty else { return }
      let peak = max(1, ceiling ?? samples.max() ?? 1)
      let interval = size.width / CGFloat(max(1, samples.count - 1))
      let base = size.height - 2
      var stroke = Path()
      for (i, value) in samples.enumerated() {
        let x = size.width - CGFloat(samples.count - 1 - i) * interval
        let y = base - (base - 1) * min(1, value / peak)
        if i == 0 {
          stroke.move(to: .init(x: x, y: y))
        } else {
          stroke.addLine(to: .init(x: x, y: y))
        }
      }
      if let last = stroke.currentPoint {
        var area = stroke
        area.addLine(to: .init(x: size.width, y: size.height))
        area.addLine(
          to: .init(x: size.width - CGFloat(samples.count - 1) * interval, y: size.height))
        area.closeSubpath()
        context.fill(
          area,
          with: .linearGradient(
            Gradient(colors: [.white.opacity(0.32), .white.opacity(0.02)]), startPoint: .zero,
            endPoint: .init(x: 0, y: size.height)))
        context.stroke(
          stroke, with: .color(.white.opacity(0.95)),
          style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        context.fill(
          Path(ellipseIn: CGRect(x: last.x - 3, y: last.y - 2, width: 4, height: 4)),
          with: .color(.white))
      }
    }.frame(height: 24).accessibilityHidden(true)
  }
}

struct BarWidget: View {
  @ObservedObject var model: BarModel
  @StateObject private var metrics = WidgetMetrics()
  @State private var runningOnly = false
  @State private var copied = false
  @State private var search = ""
  @FocusState private var searching: Bool
  @State private var hovered: String?
  let close: () -> Void
  let edit: (String?) -> Void

  private var groups: [BarGroup] { model.state.visibleGroups }
  private var group: BarGroup? { groups.first { $0.id == model.widgetSelection } ?? groups.first }
  private var kind: WidgetKind { group?.widgetKind ?? .apps }
  private var accent: Color {
    switch kind {
    case .network: return Color(red: 0.0, green: 0.43, blue: 0.47)
    case .utilities: return .indigo
    case .apps: return Color(red: 0.45, green: 0.26, blue: 0.76)
    }
  }
  private func count(_ g: BarGroup) -> Int {
    g.visibleMembers.filter { model.running.contains($0.id) }.count
  }
  private func showEditor() {
    close()
    edit(group?.id)
  }

  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 7) {
        BentoAppBadge().frame(width: 31, height: 31)
        Text("BentoBar").font(.system(size: 17, weight: .bold))
        Spacer()
        if model.state.hasDivider {
          Button(model.state.collapsed ? "Expand" : "Collapse") {
            model.perform("settings", ["collapsed": !model.state.collapsed])
          }.buttonStyle(.link)
        }
        Button {
          close()
          BentoHomeButton.goHome()
        } label: {
          Image(systemName: "square.grid.2x2.fill").frame(width: 24, height: 24)
        }.buttonStyle(.plain).help("Bento Launcher").accessibilityLabel("Bento Launcher")
        Button(action: showEditor) {
          Image(systemName: "square.and.pencil").frame(width: 26, height: 24)
        }
        .buttonStyle(.plain).help("Manage groups").accessibilityLabel("Manage groups")
        Button(action: close) {
          Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(.secondary)
        }
        .buttonStyle(.plain).accessibilityLabel("Close widget")
      }
      if let group {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let members = group.widgetRows(running: model.running, runningOnly: runningOnly)
          .filter {
            query.isEmpty || model.app($0.id)?.name.localizedCaseInsensitiveContains(query) == true
          }
        categoryStrip
        hero(group)
        HStack {
          Text(group.name).font(.headline).lineLimit(1)
          Text("\(count(group))/\(group.visibleMembers.count) running").font(.caption)
            .monospacedDigit().foregroundStyle(.secondary)
          Spacer()
          let tiles = group.effectiveLayout == .tiles
          Button {
            model.perform("edit_group", ["groupID": group.id, "layout": tiles ? "rows" : "tiles"])
          } label: {
            Image(systemName: tiles ? "list.bullet" : "square.grid.2x2").frame(
              width: 24, height: 22)
          }.buttonStyle(.plain).help(tiles ? "Switch to rows" : "Switch to tiles")
            .accessibilityLabel(tiles ? "Switch to rows" : "Switch to tiles")
          Picker("Filter", selection: $runningOnly) {
            Text("All").tag(false)
            Text("Running").tag(true)
          }.pickerStyle(.segmented).controlSize(.small).labelsHidden().fixedSize()
        }
        if members.isEmpty {
          VStack(spacing: 8) {
            Image(systemName: query.isEmpty ? "square.grid.2x2" : "magnifyingglass").font(.title2)
              .foregroundStyle(.secondary)
            Text(
              !query.isEmpty
                ? "No matching apps"
                : runningOnly ? "No apps running in this group" : "No visible apps"
            ).font(.headline)
            Button(!query.isEmpty ? "Clear Search" : runningOnly ? "Show All" : "Edit Group") {
              if !query.isEmpty {
                search = ""
              } else if runningOnly {
                runningOnly = false
              } else {
                showEditor()
              }
            }
          }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          ScrollView {
            if group.effectiveLayout == .rows {
              LazyVStack(spacing: 3) { ForEach(members) { member in row(member) } }
            } else {
              LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8
              ) {
                ForEach(members) { member in tile(member) }
              }
            }
            if query.isEmpty && !runningOnly && kind != .apps {
              quickActions.padding(.top, 10)
            }
          }.id(group.id + query + String(runningOnly)).scrollIndicators(.automatic)
        }
        commandBar(group, members)
      } else {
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
    .padding(16).frame(width: 404, height: 550)
    .background(alignment: .bottom) {
      LinearGradient(colors: [.clear, accent.opacity(0.20)], startPoint: .top, endPoint: .bottom)
        .frame(height: 245)
    }
    .background(Color(nsColor: .windowBackgroundColor))
    .onChange(of: group?.id) { _, _ in
      copied = false
      search = ""
      runningOnly = false
      hovered = nil
    }
    .onExitCommand {
      if search.isEmpty { close() } else { search = "" }
    }
  }

  private var categoryStrip: some View {
    HStack(spacing: 6) {
      ScrollViewReader { reader in
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 6) {
            ForEach(groups) { g in
              let selected = group?.id == g.id
              Button {
                model.widgetSelection = g.id
              } label: {
                HStack(spacing: 6) {
                  Image(systemName: g.symbol).font(.system(size: 13, weight: .semibold))
                  Text(g.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    .minimumScaleFactor(0.82)
                }
                .padding(.horizontal, 6).frame(height: 38)
                .containerRelativeFrame(.horizontal, count: 3, span: 1, spacing: 6)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .background(
                  selected ? accent : Color.primary.opacity(0.065),
                  in: RoundedRectangle(cornerRadius: 11)
                )
                .contentShape(Rectangle())
              }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                .help("\(g.name) · \(count(g)) running").id(g.id)
            }
          }.scrollTargetLayout()
        }.scrollTargetBehavior(.viewAligned)
          .onChange(of: group?.id, initial: true) { _, id in
            if let id { reader.scrollTo(id, anchor: .center) }
          }
      }
      Menu {
        ForEach(groups) { g in
          Button(g.name, systemImage: g.id == group?.id ? "checkmark" : g.symbol) {
            model.widgetSelection = g.id
          }
        }
      } label: {
        Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold))
          .frame(width: 30, height: 36)
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help("All groups").accessibilityLabel("All groups")
    }.frame(height: 38)
  }

  private func hero(_ group: BarGroup) -> some View {
    let colors: [Color] =
      switch kind {
      case .network:
        [Color(red: 0.01, green: 0.22, blue: 0.32), Color(red: 0.0, green: 0.49, blue: 0.5)]
      case .utilities:
        [Color(red: 0.15, green: 0.15, blue: 0.4), Color(red: 0.32, green: 0.32, blue: 0.79)]
      case .apps:
        [Color(red: 0.25, green: 0.13, blue: 0.48), Color(red: 0.55, green: 0.27, blue: 0.76)]
      }
    return Group {
      if kind == .network {
        HStack(spacing: 16) {
          let last = metrics.traffic.last
          let blank = metrics.noLink ? "No link" : "Measuring…"
          metric(
            "Download", "arrow.down.circle.fill",
            last.map { TransferRate.formatted($0.down) } ?? blank
          ) {
            Sparkline(samples: metrics.traffic.map(\.down))
          }
          Rectangle().fill(.white.opacity(0.22)).frame(width: 1)
          metric(
            "Upload", "arrow.up.circle.fill", last.map { TransferRate.formatted($0.up) } ?? blank
          ) {
            Sparkline(samples: metrics.traffic.map(\.up))
          }
        }.help(
          "Combined Wi-Fi and Ethernet traffic on this Mac. Last 30 seconds, sampled while open.")
      } else if kind == .utilities {
        HStack(spacing: 16) {
          metric(
            "CPU usage", "cpu", metrics.cpu.last.map { "\(Int($0.rounded()))%" } ?? "Measuring…"
          ) {
            Sparkline(samples: metrics.cpu, ceiling: 100)
          }
          Rectangle().fill(.white.opacity(0.22)).frame(width: 1)
          metric(
            "Disk available", "internaldrive",
            metrics.disk.map {
              ByteCountFormatter.string(fromByteCount: $0.free, countStyle: .file)
            } ?? "—"
          ) {
            if let disk = metrics.disk {
              GeometryReader { space in
                Capsule().fill(.white.opacity(0.2)).overlay(alignment: .leading) {
                  Capsule().fill(.mint).frame(
                    width: space.size.width * min(1, Double(disk.free) / Double(disk.total)))
                }
              }.frame(height: 6).frame(height: 24)
            }
          }
        }
      } else {
        HStack {
          VStack(alignment: .leading, spacing: 4) {
            Label("App activity", systemImage: "waveform.path.ecg").font(.callout.weight(.semibold))
              .opacity(0.85)
            Text("\(count(group)) running").font(.system(size: 25, weight: .bold, design: .rounded))
            Text("\(group.visibleMembers.count) in this group").font(.callout).opacity(0.8)
          }
          Spacer()
          HStack(spacing: -7) {
            ForEach(group.visibleMembers.filter { model.running.contains($0.id) }.prefix(4)) { m in
              if let app = model.app(m.id) {
                icon(app, 36).padding(2).background(.white, in: Circle())
              }
            }
          }.accessibilityHidden(true)
        }
      }
    }.foregroundStyle(.white).padding(15).frame(maxWidth: .infinity).frame(
      height: kind == .apps ? 88 : 110
    )
    .background(
      LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
      in: RoundedRectangle(cornerRadius: 16)
    )
    .task(id: kind) { await metrics.watch(kind) }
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
    Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(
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
      Button(network ? "Network Settings" : "Storage Settings", systemImage: "gearshape") {
        let pane = network ? "com.apple.Network-Settings.extension" : "com.apple.settings.Storage"
        if let url = URL(string: "x-apple.systempreferences:" + pane) {
          close()
          NSWorkspace.shared.open(url)
        }
      }
      Button(
        copied ? "Copied" : (network ? "Copy rates" : "Copy stats"),
        systemImage: copied ? "checkmark" : "doc.on.doc"
      ) {
        guard let snapshot else { return }
        NSPasteboard.general.clearContents()
        copied = NSPasteboard.general.setString(snapshot, forType: .string)
      }.disabled(snapshot == nil || copied)
        .task(id: copied) {
          guard copied else { return }
          do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
          copied = false
        }
    }.buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large)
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
      TextField("Find in " + group.name, text: $search)
        .textFieldStyle(.plain).focused($searching)
        .onSubmit {
          if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let first {
            activate(first)
          }
        }
      if !search.isEmpty {
        Button {
          search = ""
          searching = true
        } label: {
          Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
        }
        .buttonStyle(.plain).accessibilityLabel("Clear search")
      }
      Button {
        if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let first {
          activate(first)
        } else {
          searching = true
        }
      } label: {
        Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
          .frame(width: 30, height: 30).background(accent, in: Circle())
      }.buttonStyle(.plain).disabled(
        first == nil || search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      )
      .opacity(first == nil || search.isEmpty ? 0.45 : 1)
      .help("Open first match").accessibilityLabel("Open first match")
    }.padding(.leading, 14).padding(.trailing, 8).frame(height: 47)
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
              Text(hovered == app.id || app.helper ? action : active ? "Running" : "Open")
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
        hovered == app.id ? accent.opacity(0.16) : Color.primary.opacity(0.055),
        in: RoundedRectangle(cornerRadius: 14)
      )
      .onHover { inside in hovered = inside ? app.id : nil }
    } else {
      Text(member.id + " · Unavailable").font(.caption).lineLimit(3).frame(height: 83)
    }
  }

  @ViewBuilder private func row(_ member: BarMember) -> some View {
    if let app = model.app(member.id) {
      let active = model.running.contains(app.id)
      let action = app.helper ? "Finder" : active ? "Show" : "Open"
      HStack(spacing: 8) {
        Button {
          activate(app)
        } label: {
          HStack(spacing: 9) {
            if member.pinned == true { Image(systemName: "pin.fill").foregroundStyle(accent) }
            icon(app, 26)
            Text(app.name).lineLimit(1).font(.system(size: 13, weight: .medium))
            if active {
              Circle().fill(.green).frame(width: 7, height: 7).accessibilityLabel("Running")
            }
            Spacer()
            Text(action).font(.callout.weight(.medium)).foregroundStyle(Color.accentColor)
          }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("\(action) \(app.name)")
        actions(member, app)
      }.padding(.horizontal, 12).frame(height: 35)
        .background(
          hovered == member.id ? accent.opacity(0.14) : Color.primary.opacity(0.045),
          in: RoundedRectangle(cornerRadius: 11)
        )
        .onHover { inside in hovered = inside ? member.id : nil }
    } else {
      Text(member.id + " · Unavailable").lineLimit(1).foregroundStyle(.secondary).frame(height: 38)
    }
  }
}
