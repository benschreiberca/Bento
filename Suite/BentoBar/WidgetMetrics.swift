import AppKit
import Combine
import Darwin

enum WidgetKind: String, CaseIterable, Codable {
  case apps, network, utilities
  var title: String {
    switch self {
    case .apps: return "App activity"
    case .network: return "Network"
    case .utilities: return "CPU & storage"
    }
  }
}

extension BarGroup {
  var widgetKind: WidgetKind {
    if let widget { return widget }
    switch name.lowercased() {
    case "network", "network monitoring", "network monitors": return .network
    case "utilities", "system stats", "system": return .utilities
    default: return .apps
    }
  }
  func widgetRows(running: Set<String>, runningOnly: Bool) -> [BarMember] {
    let items = visibleMembers.filter { !runningOnly || running.contains($0.id) }
    return items.filter { $0.pinned == true } + items.filter { $0.pinned != true }
  }
}

struct TransferRate: Equatable {
  let down, up: Double
  static func formatted(_ value: Double) -> String {
    let units = ["B/s", "KB/s", "MB/s", "GB/s"]
    var scaled = value
    var index = 0
    while scaled >= 1000 && index < units.count - 1 {
      scaled /= 1000
      index += 1
    }
    return scaled.formatted(.number.precision(.fractionLength(scaled < 10 && index > 0 ? 1 : 0)))
      + " " + units[index]
  }
}

struct TrafficSample {
  let time: TimeInterval
  let links: [String: (UInt64, UInt64)]
  static func read() -> Self {
    // Read local interface totals only. Skip loopback, tunnels and bridges to avoid counting VPN traffic twice.
    var links: [String: (UInt64, UInt64)] = [:]
    var first: UnsafeMutablePointer<ifaddrs>?
    if getifaddrs(&first) == 0, let head = first {
      defer { freeifaddrs(head) }
      var cursor: UnsafeMutablePointer<ifaddrs>? = head
      while let current = cursor {
        let item = current.pointee
        cursor = item.ifa_next
        guard item.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
          item.ifa_flags & UInt32(IFF_UP | IFF_RUNNING) == UInt32(IFF_UP | IFF_RUNNING),
          let raw = item.ifa_data
        else { continue }
        let key = String(cString: item.ifa_name)
        guard key.hasPrefix("en") || key.hasPrefix("pdp_ip") else { continue }
        let data = raw.assumingMemoryBound(to: if_data.self).pointee
        links[key] = (UInt64(data.ifi_ibytes), UInt64(data.ifi_obytes))
      }
    }
    return Self(time: ProcessInfo.processInfo.systemUptime, links: links)
  }
  func rate(since older: Self) -> TransferRate? {
    let dt = time - older.time
    guard dt > 0, dt < 5 else { return nil }
    var down = 0.0
    var up = 0.0
    var matched = false
    for (key, pair) in links {
      guard let old = older.links[key], pair.0 >= old.0, pair.1 >= old.1 else { continue }
      matched = true
      down += Double(pair.0 - old.0)
      up += Double(pair.1 - old.1)
    }
    return matched ? TransferRate(down: down / dt, up: up / dt) : nil
  }
}

struct CPUReading {
  let active, total: UInt64
  static func read() -> Self? {
    var info = host_cpu_load_info_data_t()
    var count = mach_msg_type_number_t(
      MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size)
    let capacity = Int(count)
    let host = mach_host_self()
    defer { mach_port_deallocate(mach_task_self_, host) }
    let result = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
        host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
      }
    }
    guard result == KERN_SUCCESS else { return nil }
    let ticks = info.cpu_ticks
    let active = UInt64(ticks.0) + UInt64(ticks.1) + UInt64(ticks.3)
    return Self(active: active, total: active + UInt64(ticks.2))
  }
  func percent(since old: Self) -> Double? {
    guard total > old.total, active >= old.active, active - old.active <= total - old.total else {
      return nil
    }
    return 100 * Double(active - old.active) / Double(total - old.total)
  }
}

@MainActor final class WidgetMetrics: ObservableObject {
  @Published var traffic: [TransferRate] = []
  @Published var cpu: [Double] = []
  @Published var disk: (free: Int64, total: Int64)?
  @Published var noLink = false

  @Published var readings: [String: AppReading] = [:]

  func watchApps(_ ids: Set<String>) async {
    guard !ids.isEmpty else { readings = [:]; return }
    while !Task.isCancelled {
      readings = AppReading.read(ids)
      do { try await Task.sleep(for: .seconds(3)) } catch { return }
    }
  }

  func watch(_ demand: DashboardDemand) async {
    traffic = []
    cpu = []
    disk = nil
    noLink = false
    guard demand.network || demand.utilities else { return }
    var prior: TrafficSample?
    var ticks: CPUReading?
    var step = 0
    while !Task.isCancelled {
      if demand.network {
        let current = TrafficSample.read()
        if noLink != current.links.isEmpty { noLink = current.links.isEmpty }
        if let prior, let rate = current.rate(since: prior) {
          traffic = Array((traffic + [rate]).suffix(30))
        } else {
          traffic = []
        }
        prior = current
      }
      if demand.utilities {
        let current = CPUReading.read()
        if let current, let ticks, let value = current.percent(since: ticks) {
          cpu = Array((cpu + [value]).suffix(30))
        } else {
          cpu = []
        }
        ticks = current
        if step % 15 == 0 {
          let result = await Task.detached(priority: .utility) { () -> (Int64, Int64)? in
            let path = FileManager.default.homeDirectoryForCurrentUser
            guard
              let values = try? path.resourceValues(forKeys: [
                .volumeAvailableCapacityKey, .volumeTotalCapacityKey,
              ]),
              let free = values.volumeAvailableCapacity, let total = values.volumeTotalCapacity,
              total > 0
            else { return nil }
            return (Int64(free), Int64(total))
          }.value
          guard !Task.isCancelled else { return }
          disk = result
        }
      }
      step += 1
      do { try await Task.sleep(for: .seconds(1)) } catch { return }
    }
  }
}
