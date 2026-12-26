import SwiftUI

#if !SUITE_TESTS
  @main struct BentoBarApp: App {
    @NSApplicationDelegateAdaptor(BarDelegate.self) private var delegate
    @StateObject private var model = BarModel(defaults: .standard)
    @StateObject private var agent = SuiteAgent()
    @StateObject private var menus = BarMenus()

    var body: some Scene {
      Window("BentoBar", id: "bentobar") {
        BarView(model: model, agent: agent, menus: menus)
      }
      .defaultSize(width: 1100, height: 650)
      .commands {
        CommandMenu("Menu Bar") {
          Button(model.state.collapsed ? "Show Hidden Icons" : "Hide Icons Left of Divider") {
            model.perform("settings", ["collapsed": !model.state.collapsed])
          }.keyboardShortcut("h", modifiers: [.command, .shift]).disabled(!model.state.hasDivider)
        }
      }
    }
  }

  private final class BarDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  }
#endif

private enum BarSheet: Identifiable {
  case name(BarGroup?)
  case apps(BarGroup)
  case originals(BarGroup)
  var id: String {
    switch self {
    case .name(let group): return "rename-" + (group?.id ?? "new")
    case .originals(let group): return "icons-" + group.id
    case .apps(let group): return "apps-" + group.id
    }
  }
}

private final class BarEditor: ObservableObject {
  @Published var options = false
  @Published var preview: String?
  @Published var sheet: BarSheet?
  @Published var name = ""
  @Published var search = ""
  @Published var deleting: BarGroup?
}

struct BarView: View {
  @Environment(\.openWindow) private var openWindow
  @ObservedObject var model: BarModel
  @ObservedObject var agent: SuiteAgent
  var menus: BarMenus? = nil
  @StateObject private var edit = BarEditor()
  private var state: BarState { model.state }
  private var current: BarGroup? {
    state.groups.first { $0.id == model.selection } ?? state.groups.first
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        sidebar
        Divider()
        VStack(alignment: .leading, spacing: 16) {
          controls
          if let group = current {
            editor(group)
          } else {
            ContentUnavailableView {
              Label("Create your first dropdown", systemImage: "folder.badge.plus")
            } description: {
              Text(
                "Name a group, add apps and click its menu above. Use Hide Originals to remove duplicates from the Mac menu bar."
              )
              .frame(maxWidth: 375)
            } actions: {
              Button("New Group…") { nameSheet(nil) }.buttonStyle(.borderedProminent)
            }
          }
          if let notice = model.notice, edit.sheet == nil {
            Text(notice).font(.callout).foregroundStyle(.red)
          }
        }.padding(SuiteStyle.inset).frame(
          maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
      Divider()
      SuiteAgentFooter(agent: agent) {
        Circle().fill(state.enabled ? Color.green : Color.secondary).frame(width: 7, height: 7)
        Text(state.enabled ? "BentoBar on" : "BentoBar off")
        Button(state.enabled ? "Disable BentoBar" : "Enable BentoBar") {
          model.perform("settings", ["enabled": !state.enabled])
        }
        Divider().frame(height: 13)
        Text(
          state.hasDivider
            ? (state.collapsed ? "Divider collapsed" : "Divider open") : "Divider off"
        ).foregroundStyle(.secondary)
        Text(AXIsProcessTrusted() ? "Accessibility on" : "Accessibility off").foregroundStyle(
          .secondary)
      }
    }
    .frame(
      minWidth: min(1000, (NSScreen.main?.visibleFrame.width ?? 1100) - 40),
      minHeight: SuiteStyle.minimumWindow.height
    )
    .onAppear { [model] in
      agent.handler = { [weak model] name, args in
        model?.handle(name, args) ?? ["error": "Unavailable"]
      }
      menus?.connect(model) { [openWindow] in
        openWindow(id: "bentobar")
        NSApp.activate(ignoringOtherApps: true)
      }
    }
    .task { if menus != nil { await refreshApps() } }
    .sheet(item: $edit.sheet, onDismiss: { model.notice = nil }) { sheet in
      switch sheet {
      case .name(let group): nameDialog(group)
      case .apps(let group): appPicker(group)
      case .originals(let group):
        IconReview(
          group: group,
          apps: group.visibleMembers.compactMap { model.app($0.id) }.filter {
            !$0.helper && $0.id != Bundle.main.bundleIdentifier
          })
      }
    }
    .alert(
      "Delete “\(edit.deleting?.name ?? "")”?",
      isPresented: Binding(
        get: { edit.deleting != nil }, set: { if !$0 { edit.deleting = nil } }),
      presenting: edit.deleting
    ) { group in
      Button("Delete Group", role: .destructive) {
        model.perform("delete_group", ["groupID": group.id])
      }
      Button("Cancel", role: .cancel) {}
    } message: { _ in
      Text("This removes its shortcuts. The apps stay installed.")
    }
  }

  private func refreshApps() async {
    let apps = await Task.detached(priority: .utility) { BarApp.installed() }.value
    guard !Task.isCancelled else { return }
    model.apps = apps
    model.changed?()
  }

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 0) {
      BentoHomeButton().padding(.horizontal, SuiteStyle.inset).padding(.top, 16)
      HStack(spacing: 10) {
        BentoAppBadge()
        Text("BentoBar").font(.title2.bold())
        Spacer()
      }.padding(SuiteStyle.inset)
      Text("Groups").font(.headline).foregroundStyle(.secondary).padding(
        .horizontal, SuiteStyle.inset)
      ScrollView {
        VStack(spacing: 3) {
          ForEach(state.groups) { group in
            let selected = group.id == current?.id
            Button {
              model.selection = group.id
            } label: {
              HStack(spacing: 9) {
                Image(systemName: group.symbol).frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                  Text(group.name).fontWeight(.medium).lineLimit(1)
                  let count = group.visibleMembers.filter { model.running.contains($0.id) }.count
                  Text("\(count) of \(group.visibleMembers.count) running").font(.caption)
                    .monospacedDigit().opacity(0.78)
                }
                Spacer()
                if !group.visible { Image(systemName: "eye.slash").help("Hidden") }
              }.padding(.vertical, 8).padding(.horizontal, 10)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .background(
                  selected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 7)
                )
                .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
          }
        }.padding(10)
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
      Divider()
      HStack(spacing: 12) {
        Button("New Group…", systemImage: "plus") { nameSheet(nil) }
        Spacer()
        if let group = current, let i = state.groups.firstIndex(of: group) {
          arrows(i, state.groups.count) { position in
            model.perform("edit_group", ["groupID": group.id, "position": position])
          }
          Button {
            edit.deleting = group
          } label: {
            Image(systemName: "trash")
          }
          .help("Delete group").accessibilityLabel("Delete group")
        }
      }.buttonStyle(.borderless).padding(14)
    }.frame(width: SuiteStyle.sidebar).background(.bar)
  }

  private func previewBinding(_ id: String) -> Binding<Bool> {
    Binding(
      get: { edit.preview == id }, set: { if !$0 && edit.preview == id { edit.preview = nil } })
  }
  private var widget: some View {
    BarWidget(
      model: model, layout: .current(state.visibleGroups.count), close: { edit.preview = nil },
      edit: { model.selection = $0 })
  }

  private var controls: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Your menu bar").font(.title2.bold())
        Button("Preview") {
          model.widgetSelection = current?.id
          edit.preview = "sample"
        }.buttonStyle(.link).popover(isPresented: previewBinding("sample")) { widget }
        Spacer()
        Picker(
          "Menu style",
          selection: Binding(
            get: { state.style },
            set: {
              model.perform("settings", ["style": $0.rawValue])
            })
        ) {
          Text("One menu").tag(BarState.Style.compact)
          Text("Icons").tag(BarState.Style.icons)
          Text("Names").tag(BarState.Style.names)
          Text("Both").tag(BarState.Style.both)
        }.labelsHidden().pickerStyle(.segmented).fixedSize()
        Button {
          edit.options.toggle()
        } label: {
          Image(systemName: "slider.horizontal.3")
        }
        .help("Divider settings").accessibilityLabel("Divider settings")
        .popover(isPresented: $edit.options) { dividerOptions }
      }
      VStack(alignment: .leading, spacing: 11) {
        HStack(spacing: 10) {
          Image(systemName: "apple.logo")
          Text("BentoBar").fontWeight(.semibold)
          Spacer(minLength: 12)
          GeometryReader { space in
            ScrollView(.horizontal, showsIndicators: false) {
              HStack(spacing: 5) {
                if state.hasDivider && !state.collapsed { Text("│").opacity(0.8) }
                ForEach(state.separateMenus) { group in
                  Button {
                    model.selection = group.id
                    model.widgetSelection = group.id
                    edit.preview = group.id
                  } label: {
                    HStack(spacing: 5) {
                      if state.style != .names {
                        Image(nsImage: BentoMark.menu(group.symbol, title: group.name))
                          .renderingMode(.template)
                      }
                      if state.style != .icons { Text(group.name) }
                    }.font(.system(size: 14, weight: .semibold)).padding(.horizontal, 9).frame(
                      height: 26
                    )
                    .background(
                      .white.opacity(current?.id == group.id ? 0.27 : 0.09),
                      in: RoundedRectangle(cornerRadius: 6))
                  }.help(group.name).accessibilityLabel("Open \(group.name) dropdown")
                    .popover(isPresented: previewBinding(group.id)) { widget }
                }
              }.frame(minWidth: space.size.width, alignment: .trailing)
            }.defaultScrollAnchor(.trailing)
          }.frame(height: 30)
          Button {
            model.widgetSelection = current?.id
            edit.preview = "control"
          } label: {
            Image(
              nsImage: BentoMark.menu(
                state.collapsed ? "chevron.left" : "line.3.horizontal.decrease", title: "BentoBar")
            ).renderingMode(.template)
              .font(.system(size: 16, weight: .semibold)).padding(.horizontal, 5).frame(height: 26)
          }.help("BentoBar widget").accessibilityLabel("BentoBar widget")
            .popover(isPresented: previewBinding("control")) { widget }
          Divider().frame(height: 16).overlay(.white.opacity(0.4))
          TimelineView(.everyMinute) { context in
            Text(context.date, style: .time).monospacedDigit().fixedSize()
          }
        }.buttonStyle(.plain).padding(.horizontal, 14).frame(height: 44)
          .background(.black.opacity(0.23), in: RoundedRectangle(cornerRadius: 9))
        HStack {
          if !state.enabled {
            Text("Your group menus are off.")
            Button("Enable BentoBar") { model.perform("settings", ["enabled": true]) }.buttonStyle(
              .plain
            ).bold()
          } else {
            Text(
              state.style == .compact
                ? "Click the BentoBar icon above to try your live widget."
                : "Click a group above to try its widget. Choose a group on the left to edit it.")
          }
        }.font(.callout.weight(.medium)).padding(.horizontal, 3)
      }.padding(14).foregroundStyle(.white)
        .background(
          LinearGradient(
            colors: [
              Color(red: 0.15, green: 0.15, blue: 0.42), .indigo,
              Color(red: 0.02, green: 0.43, blue: 0.59),
            ], startPoint: .leading, endPoint: .trailing),
          in: RoundedRectangle(cornerRadius: 15))
    }
  }

  private var dividerOptions: some View {
    VStack(alignment: .leading, spacing: 12) {
      Toggle(
        "Use a movable divider",
        isOn: Binding(
          get: { state.hasDivider },
          set: {
            model.perform("settings", ["divider": $0])
          })
      ).toggleStyle(.switch).disabled(!state.enabled)
      Text(
        "Hold ⌘ and drag the divider to the left of your group menus. Collapsing it moves everything on its left out of view, regardless of group membership."
      ).fixedSize(horizontal: false, vertical: true)
      if state.hasDivider {
        Button(state.collapsed ? "Expand Divider" : "Collapse Divider") {
          model.perform("settings", ["collapsed": !state.collapsed])
        }
        Stepper(
          value: Binding(get: { state.delay }, set: { model.perform("settings", ["delay": $0]) }),
          in: 0...120
        ) {
          Text(state.delay == 0 ? "Collapse manually" : "Collapse after \(state.delay)s")
        }
      }
    }.padding(18).frame(width: 310)
  }

  private func editor(_ group: BarGroup) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 8) {
        Menu {
          ForEach(BarGroup.symbols, id: \.self) { symbol in
            Button(symbol, systemImage: symbol) {
              model.perform("edit_group", ["groupID": group.id, "symbol": symbol])
            }
          }
        } label: {
          Image(systemName: group.symbol)
        }
        .frame(width: 48).help("Choose group icon")
        Text(group.name).font(.title3.bold()).lineLimit(1)
        Button {
          nameSheet(group)
        } label: {
          Image(systemName: "pencil")
        }
        .buttonStyle(.borderless).help("Rename group").accessibilityLabel("Rename group")
        Spacer()
        Toggle(
          "In menu",
          isOn: Binding(
            get: { group.visible },
            set: {
              model.perform("edit_group", ["groupID": group.id, "visible": $0])
            })
        ).toggleStyle(.switch).controlSize(.small)
        Button("Add Apps…", systemImage: "plus") {
          edit.search = ""
          edit.sheet = .apps(group)
        }
      }
      HStack {
        let count = group.visibleMembers.filter { model.running.contains($0.id) }.count
        Text("\(count) of \(group.visibleMembers.count) running").foregroundStyle(.secondary)
        Spacer()
        Picker(
          "Widget",
          selection: Binding(
            get: { group.widget?.rawValue ?? "auto" },
            set: { model.perform("edit_group", ["groupID": group.id, "widget": $0]) }
          )
        ) {
          Text("Auto · " + group.widgetKind.title).tag("auto")
          ForEach(WidgetKind.allCases, id: \.rawValue) { item in
            Text(item.title).tag(item.rawValue)
          }
        }.fixedSize().controlSize(.small)
        Button("Hide Originals…", systemImage: "menubar.arrow.up.rectangle") {
          edit.sheet = .originals(group)
        }.disabled(!state.enabled || !group.visible || group.visibleMembers.isEmpty)
          .help("Hide or restore the original macOS icons for this group")
      }.font(.callout)
      if group.members.isEmpty {
        ContentUnavailableView(
          "No apps yet", systemImage: "square.grid.2x2",
          description: Text("Choose Add Apps to fill this group.")
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity).modifier(SuiteSurface())
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(Array(group.members.enumerated()), id: \.element.id) { i, member in
              if i > 0 { Divider().padding(.leading, 48) }
              memberRow(member, group, i)
            }
          }
        }.modifier(SuiteSurface())
      }
    }
  }

  private func memberRow(_ member: BarMember, _ group: BarGroup, _ index: Int) -> some View {
    let app = model.app(member.id)
    let ids = ["groupID": group.id, "bundleID": member.id]
    return HStack(spacing: 12) {
      if let app { appIcon(app) } else { Image(systemName: "questionmark.app").frame(width: 26) }
      Text(app?.name ?? member.id + " (unavailable)").lineLimit(1).opacity(member.visible ? 1 : 0.5)
      if model.running.contains(member.id) {
        Circle().fill(.green).frame(width: 7, height: 7).accessibilityLabel("Running")
      }
      Spacer()
      if let app {
        Button(app.helper ? "Finder" : model.running.contains(app.id) ? "Show" : "Open") {
          if app.helper { model.reveal(app.id) } else { model.open(app.id) }
        }.buttonStyle(.link).frame(width: 48)
      }
      Divider().frame(height: 14)
      Button {
        model.perform(
          "edit_app", ["groupID": group.id, "bundleID": member.id, "pinned": member.pinned != true])
      } label: {
        Image(systemName: member.pinned == true ? "pin.fill" : "pin").frame(width: 16)
      }.help(member.pinned == true ? "Unpin from top of widget" : "Pin to top of widget")
        .accessibilityLabel(member.pinned == true ? "Unpin shortcut" : "Pin shortcut")
      arrows(index, group.members.count) { position in
        model.perform(
          "edit_app", ["groupID": group.id, "bundleID": member.id, "position": position])
      }
      Button {
        model.perform(
          "edit_app", ["groupID": group.id, "bundleID": member.id, "visible": !member.visible])
      } label: {
        Image(systemName: member.visible ? "eye" : "eye.slash").frame(width: 20)
      }
      .help(member.visible ? "Remove from dropdown" : "Show in dropdown")
      .accessibilityLabel(member.visible ? "Remove from dropdown" : "Show in dropdown")
      Button {
        model.perform("remove_app", ids)
      } label: {
        Image(systemName: "minus.circle")
      }
      .help("Remove shortcut").accessibilityLabel("Remove shortcut")
    }.padding(.horizontal, 14).padding(.vertical, 8).buttonStyle(.borderless)
  }

  private func arrows(_ index: Int, _ count: Int, move: @escaping (Int) -> Void) -> some View {
    HStack(spacing: 10) {
      Button {
        move(index)
      } label: {
        Image(systemName: "chevron.up")
      }
      .disabled(index == 0).help("Move up").accessibilityLabel("Move up")
      Button {
        move(index + 2)
      } label: {
        Image(systemName: "chevron.down")
      }
      .disabled(index + 1 == count).help("Move down").accessibilityLabel("Move down")
    }
  }

  private func nameSheet(_ group: BarGroup?) {
    edit.name = group?.name ?? ""
    edit.sheet = .name(group)
  }

  private func nameDialog(_ group: BarGroup?) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(group == nil ? "New Group" : "Rename Group").font(.title2.bold())
      TextField("Group name", text: $edit.name).textFieldStyle(.roundedBorder)
      if let notice = model.notice { Text(notice).foregroundStyle(.red) }
      HStack {
        Spacer()
        Button("Cancel") { edit.sheet = nil }.keyboardShortcut(.cancelAction)
        Button(group == nil ? "Create" : "Save") {
          if let group {
            model.perform("edit_group", ["groupID": group.id, "name": edit.name])
          } else {
            let answer = model.perform("create_group", ["name": edit.name])
            if let id = answer["groupID"] as? String { model.selection = id }
          }
          if model.notice == nil { edit.sheet = nil }
        }.keyboardShortcut(.defaultAction)
      }
    }.padding(22).frame(width: 365)
  }

  private func appIcon(_ app: BarApp) -> some View {
    Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(
      width: 26, height: 26)
  }

  private func appPicker(_ group: BarGroup) -> some View {
    let live = state.groups.first { $0.id == group.id }
    let filtered = model.apps.filter { $0.matches(edit.search) }
    return VStack(alignment: .leading, spacing: 12) {
      Text("Add Apps to \(live?.name ?? group.name)").font(.title2.bold()).lineLimit(1)
      TextField("Search apps or bundle IDs", text: $edit.search).textFieldStyle(.roundedBorder)
      List(filtered) { app in
        HStack {
          appIcon(app)
          VStack(alignment: .leading) {
            Text(app.name)
            Text(app.id).font(.caption).foregroundStyle(.secondary)
          }
          Spacer()
          if live?.members.contains(where: { $0.id == app.id }) == true {
            Label("Added", systemImage: "checkmark").foregroundStyle(.secondary)
          } else {
            Button("Add") { model.perform("add_app", ["groupID": group.id, "bundleID": app.id]) }
              .buttonStyle(.bordered).disabled(live == nil)
          }
        }.padding(.vertical, 3)
      }.overlay { if filtered.isEmpty { ContentUnavailableView.search(text: edit.search) } }
      if let notice = model.notice { Text(notice).foregroundStyle(.red) }
      HStack {
        Button("Refresh") { Task { await refreshApps() } }
        Spacer()
        Button("Done") { edit.sheet = nil }.keyboardShortcut(.defaultAction)
      }
    }.padding(20).frame(width: 460, height: 480)
  }
}
