import AppKit

struct DashboardLayout {
  let size: CGSize
  let columns: Int
  let rows: Int
  let cardHeight: CGFloat
  var overviewHeight: CGFloat { CGFloat(rows) * (cardHeight + 8) - 8 }

  init(count: Int, available: CGSize) {
    let width = min(1010, max(1, available.width - 48))
    let capacity = max(1, Int((width - 32) / 130))
    rows = max(1, (count + capacity - 1) / capacity)
    // Balance wrapped rows so the last group is not stranded on its own.
    columns = max(1, (count + rows - 1) / rows)
    let limit = max(1, available.height - 52)
    cardHeight = rows > 2 || limit < 520 ? 52 : 94
    size = CGSize(width: width, height: min(limit, 552 + CGFloat(rows - 1) * 74))
  }

  static func current(_ count: Int, screen: NSScreen? = nil) -> Self {
    Self(
      count: count,
      available: (screen ?? NSScreen.main)?.visibleFrame.size ?? CGSize(width: 1200, height: 800))
  }
}

struct AppReading {
  let started: Date?
  let bytes: UInt64?
  let hidden: Bool
  let frontmost: Bool

  static func read(_ ids: Set<String>) -> [String: Self] {
    var results: [String: Self] = [:]
    for app in NSWorkspace.shared.runningApplications {
      guard let id = app.bundleIdentifier, ids.contains(id), !app.isTerminated,
        results[id] == nil || app.isActive
      else { continue }
      var info = proc_taskinfo()
      let size = Int32(MemoryLayout<proc_taskinfo>.size)
      let read = proc_pidinfo(app.processIdentifier, PROC_PIDTASKINFO, 0, &info, size)
      results[id] = Self(
        started: app.launchDate, bytes: read == size ? info.pti_resident_size : nil,
        hidden: app.isHidden, frontmost: app.isActive)
    }
    return results
  }

  static func memory(_ bytes: UInt64) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .memory)
  }

  func duration(now: Date) -> String {
    guard let started else { return "—" }
    let minutes = max(0, Int(now.timeIntervalSince(started) / 60))
    if minutes >= 1440 { return "\(minutes / 1440)d \(minutes % 1440 / 60)h" }
    if minutes >= 60 { return "\(minutes / 60)h \(minutes % 60)m" }
    return minutes > 0 ? "\(minutes)m" : "<1m"
  }
}

struct DashboardDemand: Equatable {
  let ids: Set<String>
  let network: Bool
  let utilities: Bool

  init(groups: [BarGroup], selected: String? = nil) {
    let visible = groups.filter(\.visible)
    let group = visible.first { $0.id == selected } ?? visible.first
    ids = Set(group?.visibleMembers.map(\.id) ?? [])
    network = visible.contains { $0.widgetKind == .network }
    utilities = visible.contains { $0.widgetKind == .utilities }
  }
}
