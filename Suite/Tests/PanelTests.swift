import AppKit
import Foundation

@main struct PanelTests {
  @MainActor static func main() async throws {
    let root = Bundle.main.bundleURL.deletingLastPathComponent()
    guard let tmp = ProcessInfo.processInfo.environment["BENTO_PANEL_TEST_FOLDER"],
      tmp.hasPrefix("/tmp/bento-panel.")
    else { exit(2) }
    #if BENTOBAR
      let panel = LauncherPanel()
      let agent = SuiteAgent()
      agent.handler = { _, _ in ["ok": true] }
      panel.listen { cmd in
        switch cmd {
        case .enable: agent.start()
        case .disable: agent.stop()
        case .status: break
        }
        return agent.enabled
      }
      try await Task.sleep(for: .seconds(20))
    #else
      let url = root.appendingPathComponent("BentoBar.app")
      func request(_ cmd: AccessCommand) -> Bool? {
        LauncherAccess.request(cmd, app: url, name: "BentoBar")
      }
      if CommandLine.arguments.contains("--untrusted") {
        guard request(.enable) == nil else { exit(3) }
        print("PASS another executable cannot grant access")
        return
      }
      guard request(.status) == false else {
        print("FAIL status")
        exit(4)
      }
      guard request(.enable) == true, request(.status) == true else {
        print("FAIL enable")
        exit(5)
      }
      guard Channel.call(["name": "bentobar_status", "arguments": [:]])?["ok"] as? Bool == true
      else {
        print("FAIL round trip")
        exit(6)
      }
      guard request(.disable) == false, request(.status) == false, Channel.call([:]) == nil else {
        print("FAIL disable")
        exit(7)
      }
      print("PASS signed launcher peer, status, opt-in, MCP call, revoke and confirmed disconnect")
    #endif
  }
}
