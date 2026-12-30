import Combine
import SwiftUI
import UniformTypeIdentifiers

#if !SUITE_TESTS
  @main struct BentoClip {
    @MainActor static func main() {
      let login = ClipLogin()
      // Installers can register the new bundle while an older in-memory session remains open.
      if CommandLine.arguments.contains("--register-login") {
        login.registerFirstLaunch()
        print("Open at login: " + (login.status == .enabled ? "enabled" : "review Login Items"))
        exit(login.status == .enabled ? 0 : 1)
      }
      _ = NSApplication.shared
      let model = ClipModel(
        board: SystemClipBoard(), directory: ClipStore.directory, preferences: .standard, historyVisible: false)
      let agent = SuiteAgent()
      let host = UtilityHost(title: "BentoClip", size: NSSize(width: 1000, height: 710)) {
        ClipWindow(model: model, agent: agent, login: login)
          .onDisappear { model.setHistoryVisible(false) }
          .onAppear {
            model.setHistoryVisible(true)
            login.refresh()
            model.refreshAccess()
          }
          .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
          ) { _ in
            login.refresh()
            model.refreshAccess()
          }
      }
      var subscriptions = Set<AnyCancellable>()
      host.canUnload = {
        !agent.setup && !model.confirmingClear && !model.showingAccess && model.preview == nil
      }
      host.onStart = { [model] host in
        host.startHidden = ClipLogin.launchedAtLogin
        login.registerFirstLaunch()
        agent.handler = { [weak model] name, args in
          model?.handle(name, args) ?? ["error": "Unavailable"]
        }
        model.$recording.removeDuplicates().sink { [weak host] active in
          host?.setIcon(ClipStatusIcon.image(recording: active))
        }.store(in: &subscriptions)
      }
      host.menu = { [weak host] menu in
        model.refreshAccess()
        menu.addItem(withTitle: "Timeout: Never", action: nil, keyEquivalent: "").isEnabled = false
        if model.storageFailed {
          menu.addItem(UtilityCommand("History unavailable · Retry") { model.openHistory() })
          return
        }
        if model.access == .denied {
          menu.addItem(
            UtilityCommand("Pasteboard access denied…") {
              host?.present()
              model.showingAccess = true
            })
        } else {
          menu.addItem(
            UtilityCommand(model.recording ? "Pause Recording" : "Resume Recording") {
              model.recording ? model.pause() : model.start()
            })
        }
        menu.addItem(.separator())
        @MainActor func entry(_ clip: Clip) -> NSMenuItem {
          let id = clip.id
          let preview = clip.preview
          return UtilityCommand(String(preview.prefix(48)) + (preview.count > 48 ? "…" : "")) {
            model.copy(id)
          }
        }
        let pins = model.menuClips(pinsOnly: true)
        if !pins.isEmpty {
          let pinned = NSMenu()
          pinned.autoenablesItems = false
          for clip in pins { pinned.addItem(entry(clip)) }
          menu.addItem(withTitle: "Pinned", action: nil, keyEquivalent: "").submenu = pinned
        }
        let recent = model.menuClips(pinsOnly: false)
        let header = recent.isEmpty ? "No saved clips" : "Copy recent text"
        menu.addItem(withTitle: header, action: nil, keyEquivalent: "").isEnabled = false
        for clip in recent { menu.addItem(entry(clip)) }
      }
      host.run()
    }
  }
#endif

private struct ClipWindow: View {
  @ObservedObject var model: ClipModel
  @ObservedObject var agent: SuiteAgent
  @ObservedObject var login: ClipLogin
  @FocusState private var searching: Bool

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        sidebar
        Divider()
        history
      }
      Divider()
      SuiteAgentFooter(agent: agent) {
        Circle().fill(model.recording ? Color.green : Color.secondary).frame(width: 7, height: 7)
        Text(model.stateTitle)
        Button(model.actionTitle) { model.recording ? model.pause() : model.start() }
          .disabled(model.access == .denied || model.storageFailed)
        Divider().frame(height: 13)
        Button("Pasteboard · \(model.access.rawValue)") {
          model.refreshAccess()
          model.showingAccess = true
        }.popover(isPresented: $model.showingAccess) { accessPanel }
        if let note = model.notice { Text(note).foregroundStyle(.secondary) }
      }
    }
    .frame(minWidth: SuiteStyle.minimumWindow.width, minHeight: SuiteStyle.minimumWindow.height)
    .alert("Clear all clipboard history?", isPresented: $model.confirmingClear) {
      Button("Clear All", role: .destructive) { model.clear() }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text(
        "This permanently deletes all saved clips on this Mac, including pins. Your system clipboard stays unchanged."
      )
    }
    .sheet(item: $model.preview) { clip in preview(clip) }
  }

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 12) {
      BentoHomeButton()
      HStack {
        BentoAppBadge()
        Text("BentoClip").font(.title2.bold())
      }
      VStack(alignment: .leading, spacing: 6) {
        Label("Timeout: Never", systemImage: "infinity").font(.headline)
        Text(
          "Clips stay on this Mac until you delete them, even after quitting, logging out or restarting."
        )
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }.frame(maxWidth: .infinity, alignment: .leading).padding(12).modifier(SuiteSurface())
      Toggle(
        "Open at login",
        isOn: Binding(
          get: { login.status == .enabled }, set: { login.setEnabled($0) }
        ))
      if login.status == .requiresApproval || login.failed {
        Button("Review Login Items…") { login.openSettings() }.buttonStyle(.link)
      }
      Picker("Clips per page", selection: Binding(get: { model.limit }, set: model.configure)) {
        ForEach(ClipModel.limits, id: \.self) { count in Text("\(count)").tag(count) }
      }
      Divider()
      Text("Excluded apps").font(.headline)
      Text("BentoClip skips copies when these apps are in front. App detection is approximate.")
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      ScrollView {
        VStack(spacing: 9) {
          ForEach(model.excluded, id: \.self) { id in
            HStack {
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
              Text(verbatim: url?.deletingPathExtension().lastPathComponent ?? id)
                .lineLimit(1).truncationMode(.middle).help(id)
              Spacer()
              Button {
                model.allow(id)
              } label: {
                Image(systemName: "minus.circle")
              }
              .buttonStyle(.plain).foregroundStyle(.secondary).help("Remove \(id) from exclusions")
            }
          }
          if model.excluded.isEmpty { Text("No exclusions").foregroundStyle(.secondary) }
        }.padding(10)
      }.frame(maxWidth: .infinity, maxHeight: .infinity).modifier(SuiteSurface())
      Button(action: chooseApps) {
        Label("Exclude Apps…", systemImage: "plus").frame(maxWidth: .infinity)
      }
    }.padding(SuiteStyle.inset).frame(width: SuiteStyle.sidebar).background(.regularMaterial)
  }

  private func chooseApps() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.applicationBundle]
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.allowsMultipleSelection = true
    panel.prompt = "Exclude"
    guard panel.runModal() == .OK else { return }
    for url in panel.urls {
      if let id = Bundle(url: url)?.bundleIdentifier {
        model.exclude(id)
      } else {
        model.notice = "Couldn’t identify an app"
      }
    }
  }

  private var history: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .firstTextBaseline) {
        Text("Clipboard history").font(.title.bold())
        Text("\(model.count) saved").foregroundStyle(.secondary).monospacedDigit()
        Spacer()
        Button("Clear All…") { model.confirmingClear = true }.disabled(
          model.count == 0 || model.storageFailed)
      }
      HStack(spacing: 12) {
        HStack {
          Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
          TextField("Search text", text: $model.query).textFieldStyle(.plain).focused($searching)
            .background {
              Button("Find") { searching = true }.keyboardShortcut("f").frame(width: 0, height: 0)
                .opacity(0).accessibilityHidden(true)
            }
          if !model.query.isEmpty {
            Button {
              model.query = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.plain).foregroundStyle(.secondary).help("Clear search")
          }
        }.padding(8).modifier(SuiteSurface())
        Picker("Filter", selection: $model.pinsOnly) {
          Text("All").tag(false)
          Text("Pinned").tag(true)
        }.pickerStyle(.segmented).labelsHidden().frame(width: 144)
      }
      if model.storageFailed {
        Label(
          "History unavailable. Recording stopped. Check disk space and folder permissions.",
          systemImage: "exclamationmark.triangle")
        Button("Retry") { model.openHistory() }
      } else if model.clips.isEmpty {
        emptyHistory
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(model.clips) { clip in
              row(clip)
              if clip.id != model.clips.last?.id { Divider().padding(.leading, 40) }
            }
            if model.hasMore {
              Button("Show More") { model.showMore() }.padding()
            }
          }.modifier(SuiteSurface()).padding(1)
        }
      }
    }.padding(SuiteStyle.inset).frame(
      maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private var emptyHistory: some View {
    VStack(spacing: 13) {
      if model.count > 0 {
        Image(systemName: "magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
        Text(model.query.isEmpty ? "No pinned clips" : "No matching clips").font(.title2.bold())
        Button("Show All Clips") {
          model.query = ""
          model.pinsOnly = false
        }
      } else if model.access == .denied {
        Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(.orange)
        Text("Pasteboard access is denied").font(.title2.bold())
        Button("Review Access…") { model.showingAccess = true }
      } else {
        Image(systemName: "doc.on.clipboard").font(.system(size: 40)).foregroundStyle(.teal)
        Text(model.recording ? "Copy text to get started" : "Recording paused").font(.title2.bold())
        Text(
          model.recording
            ? "New text copies are saved automatically. Pause before copying secrets. Unmarked passwords can be saved too."
            : "Resume to save new text copies. macOS may ask for pasteboard access."
        )
        .foregroundStyle(.secondary).frame(maxWidth: 360).multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        if !model.recording {
          Button(model.actionTitle) { model.start() }.buttonStyle(.borderedProminent).controlSize(
            .large)
        }
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).modifier(SuiteSurface())
  }

  private func row(_ clip: Clip) -> some View {
    HStack(spacing: 14) {
      Button {
        model.togglePin(clip.id)
      } label: {
        Image(systemName: clip.pinned ? "pin.fill" : "pin")
          .foregroundStyle(clip.pinned ? Color.accentColor : .secondary)
      }.buttonStyle(.plain).help(clip.pinned ? "Unpin" : "Pin")
      Button {
        model.preview = clip
      } label: {
        VStack(alignment: .leading, spacing: 5) {
          Text(verbatim: clip.preview).lineLimit(2).multilineTextAlignment(.leading)
          HStack {
            Text(clip.date, format: .dateTime.month().day().year().hour().minute())
            Text("·")
            Text("\(clip.text.count) characters")
          }.font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
      }.buttonStyle(.plain).help("View full text")
      Button("Copy") { model.copy(clip.id) }
      Button {
        model.remove(clip.id)
      } label: {
        Image(systemName: "trash").foregroundStyle(.secondary)
      }.buttonStyle(.plain).help("Remove clip")
    }.padding(14)
  }

  private func preview(_ clip: Clip) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Clip preview").font(.title2.bold())
      ScrollView {
        Text(verbatim: clip.text).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading).padding(14)
      }.modifier(SuiteSurface())
      HStack {
        Button("Close") { model.preview = nil }.keyboardShortcut(.cancelAction)
        Spacer()
        Button("Copy") {
          if model.copy(clip.id) { model.preview = nil }
        }.keyboardShortcut(.defaultAction)
      }
    }.padding(22).frame(width: 540, height: 380)
  }

  private var accessPanel: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Pasteboard access").font(.headline)
      Text("System setting · \(model.access.rawValue)")
      Text(
        "macOS may ask when BentoClip reads a new copy. On supported versions, look for Paste from Other Apps in System Settings after the first prompt. Choose Always Allow to record automatically. A manual pause stays in effect until you resume."
      )
      .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      Button("Open System Settings…") {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
      }
    }.padding(18).frame(width: 320)
  }
}
