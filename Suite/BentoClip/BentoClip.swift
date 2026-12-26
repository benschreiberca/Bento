import SwiftUI
import UniformTypeIdentifiers

#if !SUITE_TESTS
private final class ClipDelegate: NSObject, NSApplicationDelegate {
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main struct BentoClip: App {
  @NSApplicationDelegateAdaptor(ClipDelegate.self) private var delegate
  @StateObject private var model = ClipModel(board: SystemClipBoard(), preferences: .standard)
  @StateObject private var agent = SuiteAgent()

  var body: some Scene {
    Window("BentoClip", id: "history") {
      ClipWindow(model: model, agent: agent)
        .onAppear { [model] in
          agent.handler = { [weak model] name, args in
            model?.handle(name, args) ?? ["error": "Unavailable"]
          }
          model.expire(at: Date())
          model.refreshAccess()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
          model.expire(at: Date())
          model.refreshAccess()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in
          model.expire(at: Date())
        }
    }.defaultSize(width: 1000, height: 710)
    MenuBarExtra {
      ClipMenu(model: model)
    } label: {
      Image(nsImage: BentoMark.menu(model.recording ? "clipboard.fill" : "clipboard", title: "BentoClip")).accessibilityLabel(model.recording ? "BentoClip recording" : "BentoClip paused")
    }
  }
}
#endif

private struct ClipMenu: View {
  @ObservedObject var model: ClipModel
  @Environment(\.openWindow) private var openWindow
  var body: some View {
    Button("Open BentoClip") {
      openWindow(id: "history")
      NSApp.activate(ignoringOtherApps: true)
    }
    Button(model.actionTitle) { model.recording ? model.pause() : model.start() }
      .disabled(model.access == .denied)
    Divider()
    if model.clips.isEmpty {
      Text("No clips in memory")
    } else {
      let pins = model.clips.filter(\.pinned)
      if !pins.isEmpty {
        Menu("Pinned") { ForEach(pins) { entry($0) } }
      }
      Section("Copy recent text") {
        ForEach(model.clips.prefix(8)) { entry($0) }
      }
    }
    Divider()
    Button("Quit BentoClip") { NSApp.terminate(nil) }.keyboardShortcut("q")
  }

  private func entry(_ clip: Clip) -> some View {
    Button { model.copy(clip.id) } label: {
      Text(verbatim: String(clip.preview.prefix(48)) + (clip.preview.count > 48 ? "…" : ""))
    }
  }
}

private struct ClipWindow: View {
  @ObservedObject var model: ClipModel
  @ObservedObject var agent: SuiteAgent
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
          .disabled(model.access == .denied)
        Divider().frame(height: 13)
        Button("Pasteboard · \(model.access.rawValue)") {
          model.expire(at: Date())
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
      Text("All clips, including pins, will be removed from memory. Your current system clipboard stays unchanged.")
    }
    .sheet(isPresented: Binding(get: { model.previewID != nil }, set: { if !$0 { model.previewID = nil } })) {
      preview
    }
  }

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 14) {
      BentoHomeButton()
      HStack {
        BentoAppBadge()
        Text("Private history").font(.headline)
      }
      Text("Clips stay in memory. Quitting BentoClip clears everything, including pins.")
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      Picker("Limit", selection: Binding(get: { model.limit }, set: { value in
        model.configure(limit: value, minutes: model.minutes)
      })) {
        ForEach(ClipModel.limits, id: \.self) { count in
          Text("\(count) clips").tag(count).disabled(count < model.clips.filter(\.pinned).count)
        }
      }
      Picker("Keep for", selection: Binding(get: { model.minutes }, set: { value in
        model.configure(limit: model.limit, minutes: value)
      })) {
        ForEach(ClipModel.durations, id: \.self) { value in
          Text(ClipModel.durationName(value)).tag(value)
        }
      }
      Text("Pins resist the clip limit. All clips expire on schedule. Changes apply immediately.")
        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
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
              Button { model.allow(id) } label: { Image(systemName: "minus.circle") }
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
      if let id = Bundle(url: url)?.bundleIdentifier { model.exclude(id) }
      else { model.notice = "Couldn’t identify an app" }
    }
  }

  private var history: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .firstTextBaseline) {
        Text("Clipboard history").font(.title.bold())
        Text("\(model.clips.count) of \(model.limit)").foregroundStyle(.secondary).monospacedDigit()
        Spacer()
        Button("Clear All…") { model.confirmingClear = true }.disabled(model.clips.isEmpty)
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
            Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill") }
              .buttonStyle(.plain).foregroundStyle(.secondary).help("Clear search")
          }
        }.padding(8).modifier(SuiteSurface())
        Picker("Filter", selection: $model.pinsOnly) {
          Text("All").tag(false)
          Text("Pinned").tag(true)
        }.pickerStyle(.segmented).labelsHidden().frame(width: 144)
      }
      if model.full {
        Label("All slots are pinned. Unpin a clip or raise the limit to save more.", systemImage: "pin.fill")
          .foregroundStyle(.orange)
      }
      let matches = model.filtered(model.query, pinsOnly: model.pinsOnly)
      if matches.isEmpty {
        emptyHistory
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(matches) { clip in
              row(clip)
              if clip.id != matches.last?.id { Divider().padding(.leading, 40) }
            }
          }.modifier(SuiteSurface()).padding(1)
        }
      }
    }.padding(SuiteStyle.inset).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private var emptyHistory: some View {
    VStack(spacing: 13) {
      if !model.clips.isEmpty {
        Image(systemName: "magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
        Text(model.query.isEmpty ? "No pinned clips" : "No matching clips").font(.title2.bold())
        Button("Show All Clips") { model.query = ""; model.pinsOnly = false }
      } else if model.access == .denied {
        Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(.orange)
        Text("Pasteboard access is denied").font(.title2.bold())
        Button("Review Access…") { model.showingAccess = true }
      } else {
        Image(systemName: "doc.on.clipboard").font(.system(size: 40)).foregroundStyle(.teal)
        Text(model.recording ? "Copy text to get started" : "Keep recent copies handy").font(.title2.bold())
        Text(model.recording
          ? "New text copies appear here and in the menu bar. BentoClip skips items marked sensitive or temporary."
          : "Start to save new text copies until you pause or quit. Unmarked passwords and other sensitive text can be captured. macOS may ask for pasteboard access.")
          .foregroundStyle(.secondary).frame(maxWidth: 360).multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
        if !model.recording {
          Button(model.actionTitle) { model.start() }.buttonStyle(.borderedProminent).controlSize(.large)
        }
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).modifier(SuiteSurface())
  }

  private func row(_ clip: Clip) -> some View {
    HStack(spacing: 14) {
      Button { model.togglePin(clip.id) } label: {
        Image(systemName: clip.pinned ? "pin.fill" : "pin")
          .foregroundStyle(clip.pinned ? Color.accentColor : .secondary)
      }.buttonStyle(.plain).help(clip.pinned ? "Unpin" : "Pin")
      Button { model.previewID = clip.id } label: {
        VStack(alignment: .leading, spacing: 5) {
          Text(verbatim: clip.preview).lineLimit(2).multilineTextAlignment(.leading)
          HStack {
            Text(clip.date, style: .time)
            Text("·")
            Text("\(clip.text.count) characters")
          }.font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
      }.buttonStyle(.plain).help("View full text")
      Button("Copy") { model.copy(clip.id) }
      Button { model.remove(clip.id) } label: {
        Image(systemName: "trash").foregroundStyle(.secondary)
      }.buttonStyle(.plain).help("Remove clip")
    }.padding(14)
  }

  private var preview: some View {
    VStack(alignment: .leading, spacing: 16) {
      let clip = model.clips.first { $0.id == model.previewID }
      Text("Clip preview").font(.title2.bold())
      ScrollView {
        Text(verbatim: clip?.text ?? "This clip has expired.").textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading).padding(14)
      }.modifier(SuiteSurface())
      HStack {
        Button("Close") { model.previewID = nil }.keyboardShortcut(.cancelAction)
        Spacer()
        Button("Copy") {
          if let clip, model.copy(clip.id) { model.previewID = nil }
        }.disabled(clip == nil).keyboardShortcut(.defaultAction)
      }
    }.padding(22).frame(width: 540, height: 380)
  }

  private var accessPanel: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Pasteboard access").font(.headline)
      Text("System setting · \(model.access.rawValue)")
      Text("macOS may ask when BentoClip reads a new copy. On supported versions, look for Paste from Other Apps in System Settings after the first prompt. Changing access won’t start recording.")
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      Button("Open System Settings…") {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
      }
    }.padding(18).frame(width: 320)
  }
}
