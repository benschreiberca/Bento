import Foundation

// Only the explicitly started Linked session can write a message. The extension
// can stop an existing session but cannot start a microphone or read history.
enum VoiceLink {
  struct Packet: Codable {
    let id: UUID
    let deadline: Date
    let result: String?
  }
  static var directory: URL? {
    #if LINKED
      guard let group = Bundle.main.object(forInfoDictionaryKey: "BentoLinkGroup") as? String else {
        return nil
      }
      return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
        .appendingPathComponent("Session", isDirectory: true)
    #else
      return nil
    #endif
  }
  static func clear() {
    guard let dir = directory else { return }
    for file in ["current", "stop"] {
      try? FileManager.default.removeItem(at: dir.appendingPathComponent(file))
    }
  }
  static func publish(_ id: UUID, result: String? = nil) throws {
    guard var dir = directory else { throw CocoaError(.fileWriteNoPermission) }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var attrs = URLResourceValues()
    attrs.isExcludedFromBackup = true
    try dir.setResourceValues(attrs)
    let packet = Packet(
      id: id, deadline: Date().addingTimeInterval(result == nil ? 55 : 60), result: result)
    try JSONEncoder().encode(packet).write(
      to: dir.appendingPathComponent("current"), options: [.atomic, .completeFileProtection])
  }
  static func read() -> Packet? {
    guard let url = directory?.appendingPathComponent("current"),
      let data = try? Data(contentsOf: url),
      let p = try? JSONDecoder().decode(Packet.self, from: data)
    else { return nil }
    if p.deadline <= Date() {
      clear()
      return nil
    }
    return p
  }
  static func requestStop(_ id: UUID) {
    guard let url = directory?.appendingPathComponent("stop") else { return }
    try? Data(id.uuidString.utf8).write(to: url, options: [.atomic, .completeFileProtection])
  }
  static func shouldStop(_ id: UUID) -> Bool {
    guard let url = directory?.appendingPathComponent("stop") else { return false }
    return (try? Data(contentsOf: url)) == Data(id.uuidString.utf8)
  }
}
