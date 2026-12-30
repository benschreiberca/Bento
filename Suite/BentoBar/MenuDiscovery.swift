import Foundation
import Combine

/// MenuBarAgent persists a position per status item, including items from regular
/// foreground apps. These records may outlive an installation or an app session.
enum MenuDiscovery {
  private static let bento: Set<String> = [
    "local.trail.Trail", "local.trail.BarTrail", "local.trail.WindowTrail",
    "local.trail.ClipTrail", "local.bento.BentoPower", "local.apptrail.Uninstaller",
  ]

  static func eligible(_ id: String) -> Bool {
    !id.isEmpty && !id.hasPrefix("com.apple.") && !bento.contains(id)
  }

  static func owners<S: Sequence>(_ keys: S) -> Set<String> where S.Element == String {
    Set(keys.compactMap { key in
      guard key.hasPrefix("status:"), let split = key.range(of: "::"),
        split.upperBound < key.endIndex else { return nil }
      let id = String(key.dropFirst(7).prefix { $0 != ":" })
      return eligible(id) && key.hasPrefix("status:" + id + "::") ? id : nil
    })
  }

  static let file = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Preferences/com.apple.MenuBarAgent.plist")

  static func recorded(_ id: String, in owners: Set<String>) -> Bool {
    // Some native replacements retain the previous app's menu position (e.g. Loom).
    owners.contains(id) || (id.hasSuffix(".native") && owners.contains(String(id.dropLast(7))))
  }

  static func matches(_ candidates: Set<String>) -> Set<String> {
    let positions = (try? Data(contentsOf: file)).flatMap {
      try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any]
    }?["TrailingItemPreferredPositions"] as? [String: Any] ?? [:]
    let positionsByApp = owners(positions.keys)
    return candidates.filter { id in
      guard eligible(id) else { return false }
      if recorded(id, in: positionsByApp) { return true }
      // Older macOS versions save these in the host app's domain.
      return ["NSStatusItem Preferred Position Item-0", "NSStatusItem Visible Item-0"].contains {
        CFPreferencesCopyAppValue($0 as CFString, id as CFString) != nil
      }
    }
  }

  // Preferences are usually replaced atomically. Reattach to the new file after a change.
  static func watch(_ changed: @escaping () -> Void) -> AnyCancellable? {
    let fd = open(file.path, O_EVTONLY)
    guard fd >= 0 else { return nil }
    let source = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: fd, eventMask: [.write, .delete, .rename, .revoke], queue: .main)
    source.setEventHandler(handler: changed)
    source.setCancelHandler { close(fd) }
    source.resume()
    return AnyCancellable { source.cancel() }
  }
}

extension BarState {
  var autoGrouping: Bool { autoGroup ?? true }
  var inbox: Int? {
    if let inboxID { return groups.firstIndex { $0.id == inboxID } }
    return groups.firstIndex { $0.name.localizedCaseInsensitiveCompare("Menu Bar") == .orderedSame }
  }

  mutating func include(_ ids: [String]) {
    guard enabled, autoGrouping else { return }
    let existing = Set(groups.flatMap { $0.members.map(\.id) })
    let added = ids.filter { !existing.contains($0) && excluded?.contains($0) != true }
    if inbox == nil && !added.isEmpty && groups.count < 24 {
      groups.insert(BarGroup(name: "Menu Bar", symbol: "star"), at: 0)
      collapsed = false
    }
    guard let index = inbox else { return }
    inboxID = groups[index].id
    groups[index].members += added.map { BarMember(id: $0) }
  }
}
