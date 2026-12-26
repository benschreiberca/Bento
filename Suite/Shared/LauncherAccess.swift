import AppKit
import Security

// The management channel is separate from MCP. It accepts no app name, arguments or tool calls.
enum AccessCommand: String { case status, enable, disable }

enum LauncherAccess {
  static let changed = Notification.Name("local.bento.launcher.accessChanged")
  static func notify() {
    DistributedNotificationCenter.default().postNotificationName(
      changed, object: Channel.appName, userInfo: nil, deliverImmediately: true)
  }
  static func path(for app: String) -> String {
    #if SUITE_TESTS
      if let root = ProcessInfo.processInfo.environment["BENTO_PANEL_TEST_FOLDER"] {
        return root + "/" + app + "/panel.sock"
      }
    #endif
    return FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/Application Support/" + app + "/panel.sock").path
  }

  // Check the live code on the other end, not a claimed name, PID or notification payload.
  static func isPeer(_ fd: Int32, app: URL, executable: String) -> Bool {
    var token = audit_token_t()
    var length = socklen_t(MemoryLayout.size(ofValue: token))
    guard getsockopt(fd, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &length) == 0,
      length == MemoryLayout.size(ofValue: token)
    else { return false }
    let data = withUnsafeBytes(of: token) { Data($0) }
    let attributes = [kSecGuestAttributeAudit as String: data] as CFDictionary
    var guest: SecCode?
    var code: SecStaticCode?
    var info: CFDictionary?
    guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &guest) == errSecSuccess, let guest,
      SecCodeCheckValidity(guest, [], nil) == errSecSuccess,
      SecCodeCopyStaticCode(guest, [], &code) == errSecSuccess, let code,
      SecCodeCopySigningInformation(code, [], &info) == errSecSuccess,
      let path = (info as? [String: Any])?[kSecCodeInfoMainExecutable as String] as? URL
    else { return false }
    return path.resolvingSymlinksInPath().path
      == app.resolvingSymlinksInPath().appendingPathComponent("Contents/MacOS/" + executable).path
  }

  static func request(_ command: AccessCommand, app: URL, name: String) -> Bool? {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return nil }
    defer { close(fd) }
    guard Channel.address(path: path(for: name), { Darwin.connect(fd, $0, $1) }) == 0,
      Channel.configure(fd), isPeer(fd, app: app, executable: name),
      Channel.send(fd, ["action": command.rawValue]),
      let response = Channel.receive(fd)
    else { return nil }
    return response["enabled"] as? Bool
  }
}

@MainActor final class LauncherPanel {
  private var listener: AgentListener?
  func listen(_ handle: @escaping @MainActor (AccessCommand) -> Bool) {
    guard listener == nil else { return }
    let channel = AgentListener(path: LauncherAccess.path(for: Channel.appName))
    let folders = BentoBundle.homeFolders(from: Bundle.main.bundleURL)
    let started = channel.start(authorize: { peer in
      guard let home = BentoBundle.home(in: folders) else { return false }
      return LauncherAccess.isPeer(peer, app: home, executable: "Bento Launcher")
    }) { input in
      guard input.count == 1, let action = input["action"] as? String,
        let command = AccessCommand(rawValue: action)
      else { return [:] }
      return DispatchQueue.main.sync { ["enabled": handle(command)] }
    }
    if started {
      listener = channel
      LauncherAccess.notify()
    }
  }
}
