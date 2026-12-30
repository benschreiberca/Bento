import Foundation

enum AwakeMode: String, CaseIterable {
  case timer = "Duration"
  case until = "Until"
  case unlimited = "Indefinite"
  case application = "App"
  case download = "Download"
  case automatic = "Automatic"
}
enum AwakeTrigger: String, CaseIterable {
  case power = "When plugged in"
  case display = "With an external display"
  case charging = "While charging"
  case app = "When an app is running"
  case front = "When an app is frontmost"
  case drive = "When a drive is mounted"
  case schedule = "On a daily schedule"
}
struct AwakeInput {
  var reading: Reading
  var now: Date
  var frontmost = false
  var driveMounted = false
  var appRunning = false
  var fileExists = false
  var externalDisplay = false
  var minute: Int
  init(reading: Reading, now: Date) {
    self.reading = reading
    self.now = now
    minute = Self.minute(of: now)
  }
  static func minute(of date: Date) -> Int {
    let t = Calendar.current.dateComponents([.hour, .minute], from: date)
    return (t.hour ?? 0) * 60 + (t.minute ?? 0)
  }
}
enum AwakeEnd: String {
  case time = "The session timer has ended."
  case unplugged = "Connect the power adapter or allow battery use."
  case reserve = "The battery has reached your reserve."
  case thermal = "Let this Mac cool down before starting a session."
  case service = "Check the battery service warning first."
  case unknown = "Waiting for reliable power and thermal readings."
  case chooseApp = "Choose an app to watch."
  case appClosed = "The selected app isn’t running."
  case chooseDrive = "Choose a drive with a persistent volume identifier."
  case chooseFile = "Choose a partial download to watch."
  case fileGone = "The partial download is no longer available."
  case schedule = "Select different start and end times."
}
enum AwakeDecision: Equatable {
  case keep, wait
  case end(AwakeEnd)
}
struct AwakeConfig {
  var mode: AwakeMode = .timer
  var minutes = 60
  var until = Date().addingTimeInterval(3600)
  var appID: String?
  var appName: String?
  var driveID: String?
  var driveName: String?
  var file: URL?
  var trigger: AwakeTrigger = .power
  var startMinute = 540
  var endMinute = 1020
  var displayOn = false
  var allowBattery = false
  var reserve = 25
  var powerOnly: Bool {
    !allowBattery || (mode == .automatic && (trigger == .power || trigger == .charging))
  }
  var watchesApp: Bool {
    mode == .application || (mode == .automatic && (trigger == .app || trigger == .front))
  }
  func make(at now: Date) -> AwakeSession {
    let end: Date? =
      mode == .timer
      ? now.addingTimeInterval(TimeInterval(minutes) * 60) : mode == .until ? until : nil
    return AwakeSession(config: self, deadline: end)
  }
  var label: String {
    switch mode {
    case .timer:
      if minutes % 60 == 0 { return minutes == 60 ? "1 hour" : "\(minutes/60) hours" }
      return minutes == 1 ? "1 minute" : "\(minutes) minutes"
    case .until: return "Until \(until.formatted(date:.abbreviated,time:.shortened))"
    case .unlimited: return "Until I stop it"
    case .application: return "Until \(appName ?? "an app") quits"
    case .download:
      guard let file else { return "Until a download finishes" }
      return "Until \(file.deletingPathExtension().lastPathComponent) finishes downloading"
    case .automatic: return trigger.rawValue
    }
  }
}
struct AwakeSession {
  let config: AwakeConfig
  let deadline: Date?
  func evaluate(_ input: AwakeInput) -> AwakeDecision {
    let r = input.reading
    if let deadline, input.now >= deadline { return .end(.time) }
    if r.needsService { return .end(.service) }
    if r.heatRisk { return .end(.thermal) }
    guard let ac = r.ac, let level = r.charge, (0...100).contains(level),
      ["Nominal", "Fair"].contains(r.thermal)
    else { return .end(.unknown) }
    if config.mode == .automatic {
      if config.watchesApp && config.appID == nil { return .end(.chooseApp) }
      if config.trigger == .drive && config.driveID == nil { return .end(.chooseDrive) }
      if config.trigger == .schedule && config.startMinute == config.endMinute {
        return .end(.schedule)
      }
      if config.powerOnly && !ac { return .wait }
    }
    if !ac {
      if config.powerOnly { return .end(.unplugged) }
      if level <= config.reserve { return .end(.reserve) }
    }
    switch config.mode {
    case .application:
      if config.appID == nil { return .end(.chooseApp) }
      return input.appRunning ? .keep : .end(.appClosed)
    case .download:
      if config.file == nil { return .end(.chooseFile) }
      return input.fileExists ? .keep : .end(.fileGone)
    case .automatic:
      switch config.trigger {
      case .power: return ac ? .keep : .wait
      case .charging: return r.charging && ac ? .keep : .wait
      case .app: return input.appRunning ? .keep : .wait
      case .front: return input.frontmost ? .keep : .wait
      case .drive: return input.driveMounted ? .keep : .wait
      case .display: return input.externalDisplay ? .keep : .wait
      case .schedule:
        let a = config.startMinute
        let b = config.endMinute
        let m = input.minute
        return (a < b ? (a <= m && m < b) : (m >= a || m < b)) ? .keep : .wait
      }
    default: return .keep
    }
  }
}
