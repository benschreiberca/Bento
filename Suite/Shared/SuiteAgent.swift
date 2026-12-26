import SwiftUI

@MainActor final class SuiteAgent: ObservableObject {
  @Published private(set) var enabled = false {
    didSet { if oldValue != enabled { LauncherAccess.notify() } }
  }
  @Published var failure: String?
  @Published var setup = false
  private let listener = AgentListener()
  private var generation = UUID()
  private let panel = LauncherPanel()
  var handler: ((String, Object) -> Object)? {
    didSet {
      #if !LAUNCHER && !SUITE_TESTS && !POWER_TESTS
        panel.listen { [weak self] command in
          guard let self else { return false }
          switch command {
          case .enable: self.start()
          case .disable: self.stop()
          case .status: break
          }
          return self.enabled
        }
      #endif
    }
  }

  func start() {
    guard !enabled else { return }
    guard handler != nil else {
      failure = "Open this utility before enabling MCP."
      return
    }
    let session = UUID()
    generation = session
    enabled = listener.start { [weak self] request in
      DispatchQueue.main.sync {
        guard let self, self.enabled, self.generation == session, let handler = self.handler else {
          return ["error": "MCP access is off."]
        }
        guard let name = request["name"] as? String,
          let tool = utilityTools.first(where: { $0.name == name }),
          let args = request["arguments"] as? Object, tool.accepts(args)
        else {
          return ["error": "Unknown tool or invalid arguments."]
        }
        return handler(name, args)
      }
    }
    failure = enabled ? nil : "Couldn’t start the private socket. Check for another running copy."
  }

  func stop() {
    generation = UUID()
    enabled = false
    listener.stop()
    failure = nil
  }
}

struct SuiteAgentFooter<Content: View>: View {
  @ObservedObject var agent: SuiteAgent
  @ViewBuilder var content: () -> Content

  var body: some View {
    SuiteStatus {
      content()
      Spacer(minLength: 4)
      Divider().frame(height: 13)
      if agent.enabled {
        Circle().fill(.orange).frame(width: 7, height: 7)
        Text("MCP on")
        Button("Turn Off") { agent.stop() }.help("Stop local agent access for this app")
      } else {
        Button("MCP off · Set Up…") { agent.setup = true }
      }
    }
    .sheet(isPresented: $agent.setup) { AgentSetup(agent: agent) }
  }
}

struct AgentSetup: View {
  @ObservedObject var agent: SuiteAgent
  @Environment(\.dismiss) var dismiss
  private var executable: String {
    Bundle.main.bundleURL.appendingPathComponent(
      "Contents/MacOS/" + Channel.appName.lowercased() + "-mcp"
    ).path
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Label(
        "\(Channel.appName == "Bento" ? "Bento Launcher" : Channel.appName) agent access",
        systemImage: "point.3.connected.trianglepath.dotted"
      )
      .font(.title2.bold())
      Text(
        "Add this executable as a local stdio MCP server in your client. Access lasts until you turn it off or quit this app."
      )
      Text(executable).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
        .padding(10).frame(maxWidth: .infinity, alignment: .leading).modifier(SuiteSurface())
      Text("Available tools (\(utilityTools.count))").font(.headline)
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          ForEach(utilityTools, id: \.name) { tool in
            Text(tool.name).font(.system(.callout, design: .monospaced).weight(.medium))
            Text(tool.description).foregroundStyle(.secondary).fixedSize(
              horizontal: false, vertical: true)
            Divider()
          }
        }
      }.frame(maxHeight: 175)
      Text(
        "Any process running as your Mac user can call these tools while enabled. Your client may send results to its provider. Other Bento apps stay independent."
      ).font(.callout)
      if let failure = agent.failure { Text(failure).foregroundStyle(.red) }
      HStack {
        Button("Copy Path") {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(executable, forType: .string)
        }
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Button(agent.enabled ? "Done" : "Enable for This Session") {
          agent.start()
          if agent.enabled { dismiss() }
        }.buttonStyle(.borderedProminent)
      }
    }.padding(24).frame(width: 530)
  }
}
