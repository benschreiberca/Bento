import Foundation

enum Profile: String, CaseIterable {
  case server = "Home server"
  case headless = "Headless Mac"
  case desk = "At my desk"
  case everyday = "Everyday"
  case travel = "Travel"
  var recommendationTitle: String {
    switch self {
    case .server: return "Recommended for a home server"
    case .headless: return "Recommended for remote access"
    case .desk: return "Recommended for desk use"
    case .everyday: return "Recommended for everyday use"
    case .travel: return "Recommended for travel"
    }
  }
  var icon: String {
    switch self {
    case .server: return "server.rack"
    case .headless: return "network"
    case .desk: return "display"
    case .everyday: return "laptopcomputer"
    case .travel: return "airplane"
    }
  }
  var detail: String {
    switch self {
    case .server: return "Always plugged in"
    case .headless: return "Remote access"
    case .desk: return "External display"
    case .everyday: return "Mixed use"
    case .travel: return "Longer runtime"
    }
  }
  var guidance: String {
    switch self {
    case .server:
      return
        "Keep the vents clear. Test network access and safe shutdown on power loss before leaving the server unattended."
    case .headless:
      return
        "Without a display, leave the lid open. Test remote access after idle and restart. The screen can sleep independently."
    case .desk:
      return
        "For closed-display use, connect power, a display, a keyboard and a pointing device. Check that the Mac wakes."
    case .everyday:
      return
        "Let the display sleep when idle. Recharge when convenient. There’s no need to run the battery flat."
    case .travel:
      return
        "Allow a full charge before departure. Use Low Power Mode if available. End any unneeded Keep Awake session."
    }
  }
  var allowsHold: Bool { self == .server || self == .headless || self == .desk }
}

struct Reading: Equatable {
  var charge: Int?
  var ac: Bool?
  var charging = false
  var cycles: Int?
  var health: Int?
  var estimated = false
  var condition: String?
  var thermal = "Unknown"
  var supportsLimit = false
  var model = "Unknown Mac"
  var power: String {
    guard let ac = ac else { return "Power unknown" }
    if !ac { return "On battery" }
    if charging { return "Charging on AC" }
    return charge == 100 ? "Fully charged on AC" : "On AC · Not charging"
  }
  var needsService: Bool {
    guard let status = condition?.lowercased() else { return false }
    return ["service", "replace", "poor", "bad", "failure", "check battery"].contains {
      status.contains($0)
    }
  }
  var heatRisk: Bool { thermal == "Serious" || thermal == "Critical" }
  func canHold(_ profile: Profile) -> Bool {
    profile.allowsHold && charge != nil && ac == true && !needsService
      && (thermal == "Nominal" || thermal == "Fair")
  }
  static func percent(_ n: Int, _ d: Int) -> Int? {
    guard d > 0, n >= 0, n <= d else { return nil }
    return Int((Double(n) / Double(d) * 100).rounded())
  }
  func advice(_ profile: Profile) -> String {
    if needsService {
      return "macOS reports a battery issue. Arrange service before relying on this Mac unattended."
    }
    if heatRisk {
      return
        "Reduce the workload and improve ventilation. BentoPower has released idle sleep control."
    }
    if charge == nil {
      return "No battery reading available. Check the power source before applying a profile."
    }
    if profile == .travel { return "Charge to full before leaving if you need the extra runtime." }
    if profile == .everyday {
      return "Use Optimized Battery Charging if available. Let macOS learn your daily routine."
    }
    if supportsLimit {
      return
        "Consider an 80% limit in Battery settings if you rarely unplug. Verify the chosen limit there."
    }
    return
      "Use Optimized Battery Charging if offered. This Mac has no Apple setting for a fixed 70% ceiling."
  }
}

struct History: Codable {
  struct Sample: Codable {
    let time: Date
    let percent: Int
    let ac: Bool
  }
  var values: [Sample] = []
  mutating func add(_ percent: Int, _ ac: Bool, _ now: Date) {
    values.removeAll { now.timeIntervalSince($0.time) > 86400 || $0.time > now }
    if let last = values.last, now.timeIntervalSince(last.time) < 300 && last.ac == ac { return }
    values.append(.init(time: now, percent: percent, ac: ac))
    if values.count > 576 { values.removeFirst(values.count - 576) }
  }
}

struct PlanStep {
  enum Action { case settings, hold, guide, health, none }
  let symbol: String
  let title: String
  let reason: String
  var action: Action = .none
  init(_ symbol: String, _ title: String, _ reason: String, _ action: Action = .none) {
    self.symbol = symbol
    self.title = title
    self.reason = reason
    self.action = action
  }
}
struct PowerPlan {
  let goal: String
  let steps: [PlanStep]
  var warning: String? = nil
}
extension Reading {
  func plan(_ profile: Profile) -> PowerPlan {
    if heatRisk || needsService || charge == nil {
      let issue =
        heatRisk
        ? "Let this Mac cool down"
        : needsService ? "Check the battery before continuing" : "Check the power source"
      let why =
        heatRisk
        ? "High thermal pressure can shorten battery life. Reduce the workload and leave the vents clear."
        : needsService
          ? "macOS reports a battery issue. Arrange service before leaving this Mac unattended."
          : "There’s no current battery reading. Recommendations will return when it’s available."
      return PowerPlan(
        goal: issue, steps: [PlanStep("exclamationmark.triangle", "What to do next", why, .health)],
        warning: why)
    }
    let optimized = PlanStep(
      "battery.100", "Use Optimized Battery Charging",
      "If available, macOS learns when you unplug and can delay charging past 80% to reduce wear.",
      .settings)
    let ceiling =
      supportsLimit
      ? PlanStep(
        "battery.100", "Set a charge limit of 80%",
        "Long stretches at full charge can age the battery faster. A lower ceiling helps when you rarely unplug.",
        .settings)
      : PlanStep(
        "battery.100", "Check Optimized Battery Charging",
        "If offered, it can delay the last part of charging while plugged in. This Mac has no fixed charge limit in macOS.",
        .settings)
    let screen = PlanStep(
      "display", "Let the display sleep",
      "Turning off an unused display saves energy without interrupting tasks running on your Mac.")
    let live = PlanStep(
      "moon.zzz", "Stay awake while plugged in",
      "Prevent idle sleep so remote connections stay available even when the screen goes dark.",
      .hold)
    switch profile {
    case .server:
      return PowerPlan(
        goal: "Keep services online with less battery wear",
        steps: [
          ceiling, live,
          PlanStep(
            "laptopcomputer", "Leave the lid open without a display",
            "Closing the lid can put macOS to sleep. Linux has a separate lid policy for a plugged-in server.",
            .guide),
        ])
    case .headless:
      return PowerPlan(
        goal: "Stay reachable without running a display",
        steps: [
          ceiling, live,
          PlanStep(
            "network", "Keep the lid open and test remote access",
            "A closed lid can suspend a Mac without a monitor. Check you can reconnect after it sits idle."
          ),
        ])
    case .desk:
      return PowerPlan(
        goal: "Protect the battery during long days at your desk",
        steps: [
          ceiling, screen,
          PlanStep(
            "laptopcomputer", "Use an external display before closing the lid",
            "Connect power, a display, a keyboard and a mouse so you can keep working with the lid closed."
          ),
        ])
    case .everyday:
      return PowerPlan(
        goal: "Balance battery health and time away from an outlet",
        steps: [
          optimized,
          PlanStep(
            "moon.zzz", "Allow idle sleep",
            "Letting your Mac sleep between tasks saves power and keeps it cooler."),
          PlanStep(
            "bolt", "Top up when it’s convenient",
            "Partial charges are fine. Running the battery down on purpose adds unnecessary cycles."
          ),
        ])
    case .travel:
      return PowerPlan(
        goal: "Make one charge last longer on the road",
        steps: [
          PlanStep(
            "battery.100", "Charge to 100% before you leave",
            "Choose Charge to Full Now if charging is on hold. The extra capacity gives you more time off power.",
            .settings),
          PlanStep(
            "leaf", "Use Low Power Mode if available",
            "Reducing background energy use can extend runtime when outlets are scarce."),
          PlanStep(
            "sun.min", "Dim the display and let it sleep",
            "Reducing screen brightness saves energy throughout the trip."),
        ])
    }
  }
}

extension History {
  // Count observed intervals only. Gaps while asleep or closed are not evidence of AC use.
  func deskSuggestion(at now: Date) -> Int? {
    var covered = 0.0
    var plugged = 0.0
    for (a, b) in zip(values, values.dropFirst()) {
      let dt = b.time.timeIntervalSince(a.time)
      guard dt > 0, dt <= 660, now.timeIntervalSince(a.time) <= 86400, b.time <= now else {
        continue
      }
      covered += dt
      if a.ac { plugged += dt }
    }
    guard covered >= 7200, plugged / covered >= 0.9 else { return nil }
    return Int((100 * plugged / covered).rounded())
  }
}
