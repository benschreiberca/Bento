import Foundation

@main struct KeepAwakeTests {
  static func main() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    var r = Reading()
    r.ac = true
    r.charge = 88
    r.thermal = "Nominal"
    var input = AwakeInput(reading: r, now: now)
    var config = AwakeConfig()
    let timer = config.make(at: now)
    precondition(timer.deadline == now.addingTimeInterval(3600))
    precondition(timer.evaluate(input) == .keep)
    input.now = now.addingTimeInterval(3600)
    precondition(timer.evaluate(input) == .end(.time))
    input.now = now
    input.reading.ac = false
    precondition(timer.evaluate(input) == .end(.unplugged))
    config.allowBattery = true
    config.reserve = 30
    let portable = config.make(at: now)
    precondition(portable.evaluate(input) == .keep)
    input.reading.charge = 30
    precondition(portable.evaluate(input) == .end(.reserve))
    input.reading = r
    config.mode = .unlimited
    let manual = config.make(at: now)
    precondition(manual.deadline == nil && manual.evaluate(input) == .keep)
    input.reading.thermal = "Serious"
    precondition(manual.evaluate(input) == .end(.thermal))
    input.reading = r
    input.reading.condition = "Service Recommended"
    precondition(manual.evaluate(input) == .end(.service))
    input.reading = r
    input.reading.charge = nil
    precondition(manual.evaluate(input) == .end(.unknown))
    input.reading = r
    config.mode = .until
    config.until = now.addingTimeInterval(-10)
    precondition(config.make(at: now).evaluate(input) == .end(.time))
    config.mode = .application
    precondition(config.make(at: now).evaluate(input) == .end(.chooseApp))
    config.appID = "com.example.editor"
    precondition(config.make(at: now).evaluate(input) == .end(.appClosed))
    input.appRunning = true
    precondition(config.make(at: now).evaluate(input) == .keep)
    config.mode = .download
    precondition(config.make(at: now).evaluate(input) == .end(.chooseFile))
    config.file = URL(fileURLWithPath: "/tmp/example.crdownload")
    guard config.label == "Until example finishes downloading" else {
      print("FAIL expected a named download action, got", config.label)
      exit(1)
    }
    precondition(config.make(at: now).evaluate(input) == .end(.fileGone))
    input.fileExists = true
    precondition(config.make(at: now).evaluate(input) == .keep)
    config.mode = .automatic
    config.trigger = .power
    input.reading.ac = false
    precondition(config.make(at: now).evaluate(input) == .wait)
    input.reading = r
    precondition(config.make(at: now).evaluate(input) == .keep)
    config.trigger = .display
    precondition(config.make(at: now).evaluate(input) == .wait)
    input.externalDisplay = true
    precondition(config.make(at: now).evaluate(input) == .keep)
    config.trigger = .charging
    precondition(config.make(at: now).evaluate(input) == .wait)
    input.reading.charging = true
    precondition(config.make(at: now).evaluate(input) == .keep)
    config.trigger = .app
    precondition(config.make(at: now).evaluate(input) == .keep)
    input.appRunning = false
    precondition(config.make(at: now).evaluate(input) == .wait)
    config.trigger = .front
    precondition(config.make(at: now).evaluate(input) == .wait)
    input.frontmost = true
    precondition(config.make(at: now).evaluate(input) == .keep)
    config.trigger = .drive
    precondition(config.make(at: now).evaluate(input) == .end(.chooseDrive))
    config.driveID = "sample"
    precondition(config.make(at: now).evaluate(input) == .wait)
    input.driveMounted = true
    precondition(config.make(at: now).evaluate(input) == .keep)
    config.trigger = .schedule
    config.startMinute = 22 * 60
    config.endMinute = 7 * 60
    let night = config.make(at: now)
    input.minute = 23 * 60
    precondition(night.evaluate(input) == .keep)
    input.minute = 1
    precondition(night.evaluate(input) == .keep)
    input.minute = 7 * 60
    precondition(night.evaluate(input) == .wait)
    config.startMinute = config.endMinute
    precondition(config.make(at: now).evaluate(input) == .end(.schedule))
    print(
      "PASS Keep Awake timer, until, unlimited, app, download, AC, display, overnight schedule and safety stops"
    )
  }
}
