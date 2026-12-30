import Darwin
import Foundation
import IOKit.ps
import IOKit.pwr_mgt

enum Sensors {
  static func sample() -> Reading {
    var r = Reading()
    var model = [CChar](repeating: 0, count: 128)
    var n = model.count
    if sysctlbyname("hw.model", &model, &n, nil, 0) == 0 { r.model = String(cString: model) }
    #if arch(arm64)
      if #available(macOS 26.4, *) { r.supportsLimit = true }
    #endif
    switch ProcessInfo.processInfo.thermalState {
    case .nominal: r.thermal = "Nominal"
    case .fair: r.thermal = "Fair"
    case .serious: r.thermal = "Serious"
    case .critical: r.thermal = "Critical"
    @unknown default: break
    }
    guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
      let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef]
    else { return r }
    for src in sources {
      guard
        let d = IOPSGetPowerSourceDescription(blob, src)?.takeUnretainedValue() as? [String: Any],
        d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
      else { continue }
      if let cur = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int {
        r.charge = Reading.percent(cur, max)
      }
      if let source = d[kIOPSPowerSourceStateKey] as? String {
        if source == kIOPSACPowerValue { r.ac = true }
        if source == kIOPSBatteryPowerValue { r.ac = false }
      }
      r.charging = d[kIOPSIsChargingKey] as? Bool ?? false
      r.condition =
        d[kIOPSBatteryHealthConditionKey] as? String ?? d[kIOPSBatteryHealthKey] as? String
      break
    }
    #if arch(x86_64)
      // Older Intel versions of System Information may only report mAh.
      let service = IOServiceGetMatchingService(
        kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
      if service != 0 {
        defer { IOObjectRelease(service) }
        func field(_ name: String) -> Int? {
          IORegistryEntryCreateCFProperty(service, name as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Int
        }
        r.cycles = field("CycleCount")
        if let full = field("AppleRawMaxCapacity") ?? field("MaxCapacity"),
          let design = field("DesignCapacity"), full > 100, design > 100
        {
          r.health = Reading.percent(full, design)
          r.estimated = r.health != nil
        }
      }
    #endif
    return r
  }
  // Read only health fields. Never persist the profiler output or serial numbers.
  static func health() -> (Int?, Int?, String?) {
    let p = Process()
    let out = Pipe()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
    p.arguments = ["-json", "-timeout", "10", "SPPowerDataType"]
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return (nil, nil, nil) }
    let data = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    guard let result = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let entries = result["SPPowerDataType"] as? [[String: Any]],
      let info = entries.compactMap({ $0["sppower_battery_health_info"] as? [String: Any] }).first
    else { return (nil, nil, nil) }
    func number(_ key: String) -> Int? {
      guard let v = info[key] else { return nil }
      return Int(String(describing: v).trimmingCharacters(in: CharacterSet(charactersIn: " %")))
    }
    let cycles = number("sppower_battery_cycle_count")
    let capacity = number("sppower_battery_health_maximum_capacity").flatMap {
      (0...100).contains($0) ? $0 : nil
    }
    return (cycles, capacity, info["sppower_battery_health"] as? String)
  }
}

final class IdleHold {
  private var id: IOPMAssertionID = 0
  var active: Bool { id != 0 }
  func set(_ enabled: Bool, display: Bool = false) -> Bool {
    if active == enabled { return true }
    if enabled {
      var token: IOPMAssertionID = 0
      guard
        IOPMAssertionCreateWithName(
          (display
            ? kIOPMAssertionTypePreventUserIdleDisplaySleep
            : kIOPMAssertionTypePreventUserIdleSystemSleep) as CFString,
          UInt32(kIOPMAssertionLevelOn),
          "BentoPower • Keep Awake" as CFString, &token) == kIOReturnSuccess
      else { return false }
      id = token
    } else {
      guard IOPMAssertionRelease(id) == kIOReturnSuccess else { return false }
      id = 0
    }
    return true
  }
  deinit { _ = set(false) }
}
