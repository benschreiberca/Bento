import Darwin
import Foundation

typealias Object = [String: Any]
enum Channel {
  #if BENTOPOWER
    static let appName = "BentoPower"
  #elseif BENTOBAR
    static let appName = "BentoBar"
  #elseif BENTOCLIP
    static let appName = "BentoClip"
  #elseif BENTOSNAP
    static let appName = "BentoSnap"
  #elseif LAUNCHER
    static let appName = "Bento"
  #else
    static let appName = "BentoClean"
  #endif
  static var path: String {
    #if TESTING || INTEGRATION || SUITE_TESTS
      if let test = ProcessInfo.processInfo.environment["BENTOCLEAN_TEST_SOCKET"] { return test }
    #endif
    return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library/Application Support/\(appName)/control.sock"
    ).path
  }
  static func address(path: String = Channel.path, _ op: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let length = MemoryLayout<sockaddr_un>.size
    addr.sun_len = UInt8(length)
    let bytes = Array(path.utf8) + [UInt8(0)]
    guard bytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else { return -1 }
    withUnsafeMutableBytes(of: &addr.sun_path) { ptr in ptr.copyBytes(from: bytes) }
    return withUnsafePointer(to: &addr) { p in
      p.withMemoryRebound(to: sockaddr.self, capacity: 1) { op($0, socklen_t(length)) }
    }
  }
  static let frameLimit = 4 * 1024 * 1024

  static func configure(_ fd: Int32) -> Bool {
    var uid: uid_t = 0
    var gid: gid_t = 0
    guard getpeereid(fd, &uid, &gid) == 0, uid == getuid() else { return false }
    guard fcntl(fd, F_SETFD, FD_CLOEXEC) == 0 else { return false }
    var one: Int32 = 1
    var timeout = timeval(tv_sec: 5, tv_usec: 0)
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout.size(ofValue: one)))
    for opt in [SO_RCVTIMEO, SO_SNDTIMEO] {
      setsockopt(fd, SOL_SOCKET, opt, &timeout, socklen_t(MemoryLayout.size(ofValue: timeout)))
    }
    return true
  }
  static func receive(_ fd: Int32) -> Object? {
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 16384)
    let deadline = DispatchTime.now() + .seconds(5)
    while DispatchTime.now() < deadline && data.count <= frameLimit {
      let n = Darwin.read(fd, &buffer, buffer.count)
      if n < 0 && errno == EINTR { continue }
      guard n > 0 else { return nil }
      if let end = buffer[..<n].firstIndex(of: 10) {
        guard data.count + end <= frameLimit else { return nil }
        data.append(contentsOf: buffer[..<end])
        return (try? JSONSerialization.jsonObject(with: data)) as? Object
      }
      data.append(contentsOf: buffer[..<n])
    }
    return nil
  }
  @discardableResult static func send(_ fd: Int32, _ payload: Object) -> Bool {
    guard JSONSerialization.isValidJSONObject(payload),
      var data = try? JSONSerialization.data(withJSONObject: payload)
    else { return false }
    data.append(10)
    return data.withUnsafeBytes { p in
      var offset = 0
      while offset < p.count {
        let n = Darwin.write(fd, p.baseAddress!.advanced(by: offset), p.count - offset)
        if n < 0 && errno == EINTR { continue }
        guard n > 0 else { return false }
        offset += n
      }
      return true
    }
  }
  static func call(_ object: Object) -> Object? {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return nil }
    defer { close(fd) }
    guard address({ Darwin.connect(fd, $0, $1) }) == 0, configure(fd), send(fd, object) else {
      return nil
    }
    return receive(fd)
  }
}

#if BRIDGE
  @main struct Bridge {
    #if SUITE_AGENT
    static let tools = utilityTools.map(\.schema)
    #else
    static func tool(
      _ suffix: String, _ description: String, _ fields: [String: String] = [:],
      required: [String] = [], read: Bool = false
    ) -> Object {
      let props = fields.mapValues { ["type": $0] }
      let schema: Object = [
        "type": "object", "properties": props, "required": required, "additionalProperties": false,
      ]
      return [
        "name": "bentoclean_" + suffix, "description": description, "inputSchema": schema,
        "annotations": ["readOnlyHint": read, "openWorldHint": false],
      ]
    }
    static let tools: [Object] = [
      tool(
        "status", "Read effective permissions, settings, selection and the current review ID.",
        read: true),
      tool(
        "apps",
        "List installed third-party apps with last-used dates and running status. Optional search.",
        ["search": "string"], read: true),
      tool("refresh", "Refresh installed apps, running state and last-use metadata in BentoClean."),
      tool(
        "request_open", "Prompt the user to open one installed application.",
        ["bundleID": "string"], required: ["bundleID"]),
      tool(
        "scan",
        "Scan one installed app by bundle ID. Returns review items and opaque row numbers. No UI changes.",
        ["bundleID": "string"], required: ["bundleID"], read: true),
      tool(
        "review", "Open the selected app for local review. Poll status until the scan is ready.",
        ["bundleID": "string"], required: ["bundleID"]),
      tool(
        "select",
        "Replace the current selection. Pass all, none, defaults or a comma-separated list of row numbers from status. Cannot unlock shared files.",
        ["reviewID": "string", "selection": "string"], required: ["reviewID", "selection"]),
      tool(
        "settings", "Change the launcher sort (name, newest, oldest) or runningOnly filter.",
        ["sort": "string", "runningOnly": "boolean"]),
      tool("permissions", "Show the local permissions panel. Only the user can change grants."),
      tool(
        "request_trash",
        "Ask the user to confirm the current selection in BentoClean. Cannot confirm or bypass a prompt.",
        ["reviewID": "string"], required: ["reviewID"]),
      tool(
        "request_undo", "Ask the user to restore the last batch. Requires confirmation in BentoClean."
      ),
    ]
    #endif
    // The helper and the app share a signed bundle and a single version source.
    static let version: String = {
      guard let executable = Bundle.main.executableURL else { return "development" }
      let plist = executable.resolvingSymlinksInPath().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Info.plist")
      guard let data = try? Data(contentsOf: plist),
        let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? Object
      else { return "development" }
      return info["CFBundleShortVersionString"] as? String ?? "development"
    }()
    static func main() {
      // Keep at most one bounded frame. Drain oversized lines to the next newline
      // so a bad request cannot desynchronize the rest of the stdio session.
      var bytes = [UInt8](repeating: 0, count: 16384)
      var frame = Data()
      var overflow = false
      while true {
        let count = Darwin.read(STDIN_FILENO, &bytes, bytes.count)
        if count < 0 && errno == EINTR { continue }
        guard count > 0 else {
          if overflow || !frame.isEmpty { respond(frame, overflow: overflow) }
          return
        }
        var start = 0
        while start < count {
          let end = bytes[start..<count].firstIndex(of: 10) ?? count
          if frame.count + end - start > Channel.frameLimit { overflow = true }
          if !overflow { frame.append(contentsOf: bytes[start..<end]) }
          if end < count {
            respond(frame, overflow: overflow)
            frame = Data()
            overflow = false
          }
          start = end + 1
        }
      }
    }
    static func respond(_ frame: Data, overflow: Bool) {
        autoreleasepool {
          if overflow {
            Channel.send(1, ["jsonrpc": "2.0", "id": NSNull(),
              "error": ["code": -32600, "message": "Request exceeds 4 MiB"]])
            return
          }
          guard let request = (try? JSONSerialization.jsonObject(with: frame)) as? Object
          else {
            Channel.send(
              1,
              [
                "jsonrpc": "2.0", "id": NSNull(),
                "error": ["code": -32700, "message": "Invalid JSON"],
              ])
            return
          }
          guard let id = request["id"] else { return }
          let params = request["params"] as? Object ?? [:]
          var answer: Object = ["jsonrpc": "2.0", "id": id]
          switch request["method"] as? String {
          case "initialize":
            let requested = params["protocolVersion"] as? String ?? ""
            answer["result"] = [
              "protocolVersion": ["2024-11-05", "2025-03-26", "2025-06-18", "2025-11-25"].contains(
                requested) ? requested : "2025-11-25",
              "capabilities": ["tools": ["listChanged": false]],
              "serverInfo": ["name": Channel.appName, "version": version],
            ]
          case "ping": answer["result"] = Object()
          case "tools/list": answer["result"] = ["tools": tools]
          case "tools/call":
            guard let name = params["name"] as? String,
              tools.contains(where: { $0["name"] as? String == name })
            else {
              answer["error"] = ["code": -32602, "message": "Unknown tool"]
              Channel.send(1, answer)
              return
            }
            #if SUITE_AGENT
            guard (params["arguments"] == nil || params["arguments"] is Object),
              utilityTools.first(where: { $0.name == name })?.accepts(params["arguments"] as? Object ?? [:]) == true
            else {
              answer["error"] = ["code": -32602, "message": "Invalid tool arguments"]
              Channel.send(1, answer)
              return
            }
            #endif
            let response =
              Channel.call(["name": name, "arguments": params["arguments"] as? Object ?? [:]]) ?? [
                "error":
                  "Open \(Channel.appName) and enable MCP access for this session, or retry if the app is busy."
              ]
            let text =
              String(
                data: (try? JSONSerialization.data(withJSONObject: response, options: .sortedKeys))
                  ?? Data(), encoding: .utf8) ?? "{}"
            answer["result"] = [
              "content": [["type": "text", "text": text]], "isError": response["error"] != nil,
            ]
          default: answer["error"] = ["code": -32601, "message": "Method not found"]
          }
          Channel.send(1, answer)
        }
    }
  }
#else
  // MCP and the launcher panel use separate local sockets and separate handlers.
  final class AgentListener {
    private var source: DispatchSourceRead?
    private let queue = DispatchQueue(label: "bento.accept", qos: .userInitiated)
    private let workers = DispatchQueue(label: "bento.client", qos: .userInitiated,
                                        attributes: .concurrent, autoreleaseFrequency: .workItem)
    private let slots = DispatchSemaphore(value: 16)
    private let path: String
    init(path: String = Channel.path) { self.path = path }
    func start(authorize: @escaping (Int32) -> Bool = { _ in true }, _ handler: @escaping (Object) -> Object) -> Bool {
      guard source == nil else { return false }
      let path = self.path
      let directory = (path as NSString).deletingLastPathComponent
      try? FileManager.default.createDirectory(
        atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
      )
      var info = stat()
      guard lstat(directory, &info) == 0, info.st_uid == getuid(), info.st_mode & S_IFMT == S_IFDIR,
        info.st_mode & 0o077 == 0
      else { return false }
      if lstat(path, &info) == 0 {
        guard info.st_mode & S_IFMT == S_IFSOCK, info.st_uid == getuid() else { return false }
        let existing = socket(AF_UNIX, SOCK_STREAM, 0)
        guard existing >= 0 else { return false }
        let stale =
          Channel.address(path: path) { Darwin.connect(existing, $0, $1) } != 0 && errno == ECONNREFUSED
        close(existing)
        guard stale, unlink(path) == 0 else { return false }
      }
      let fd = socket(AF_UNIX, SOCK_STREAM, 0)
      guard fd >= 0 else { return false }
      guard Channel.address(path: path, { Darwin.bind(fd, $0, $1) }) == 0, chmod(path, 0o600) == 0,
        listen(fd, 32) == 0
      else {
        close(fd)
        return false
      }
      guard fcntl(fd, F_SETFD, FD_CLOEXEC) == 0, fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else {
        close(fd)
        unlink(path)
        return false
      }
      let reader = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
      // A stalled client must not monopolize the listener. Keep a hard bound
      // across restarts. The application still serializes mutations on MainActor.
      reader.setEventHandler { [slots, workers] in
        let peer = accept(fd, nil, nil)
        guard peer >= 0 else { return }
        guard slots.wait(timeout: .now()) == .success else { close(peer); return }
        workers.async {
          defer { close(peer); slots.signal() }
          guard fcntl(peer, F_SETFL, 0) == 0, Channel.configure(peer),
            authorize(peer), let input = Channel.receive(peer) else { return }
          Channel.send(peer, handler(input))
        }
      }
      reader.setCancelHandler { close(fd) }
      source = reader
      reader.resume()
      return true
    }
    func stop() {
      guard let reader = source else { return }
      reader.cancel()
      unlink(path)
      source = nil
    }
    deinit { stop() }
  }
#endif
