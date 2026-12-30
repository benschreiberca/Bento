// Optional AC-only integration check. No persistent change to Mac power settings.
import AppKit
import Foundation

@main struct SessionSmoke {
  @MainActor static func main() throws {
    _ = NSApplication.shared
    let model = PowerModel()
    model.monitor()
    let limit = Date().addingTimeInterval(12)
    while model.loading && Date() < limit {
      RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }
    guard model.reading.canHold(.server) else {
      print("SKIP • connect external power and check battery and thermal status")
      exit(2)
    }
    defer { model.stopSession() }
    func checkOS(_ kind: String?) throws {
      let p = Process()
      let output = Pipe()
      p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
      p.arguments = ["-g", "assertions"]
      p.standardOutput = output
      try p.run()
      let raw = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
      p.waitUntilExit()
      precondition(p.terminationStatus == 0)
      let lines = raw.split(separator: "\n").filter {
        $0.contains("pid \(getpid())(") && $0.contains("BentoPower")
      }
      if let kind {
        precondition(lines.count == 1 && lines[0].contains(kind), "Expected \(kind)")
      } else {
        precondition(lines.isEmpty, "A sleep request was not released")
      }
    }
    try checkOS(nil)
    model.startSession(AwakeConfig(mode: .until, until: Date().addingTimeInterval(1.5)))
    precondition(model.awake)
    try checkOS("PreventUserIdleSystemSleep")
    RunLoop.main.run(until: Date().addingTimeInterval(2.0))
    precondition(!model.awake && model.session == nil)
    try checkOS(nil)
    model.startSession(AwakeConfig(mode: .timer, minutes: 1, displayOn: true))
    let initial = model.session!.deadline!
    try checkOS("PreventUserIdleDisplaySleep")
    model.extendSession()
    precondition(model.session?.deadline == initial.addingTimeInterval(900))
    precondition(model.session?.config.minutes == 16)
    let status = model.handle("bentopower_status", [:])
    precondition(status["displayHold"] as? Bool == true && status["idleHold"] as? Bool == true)
    model.stopSession()
    try checkOS(nil)
    var config = AwakeConfig(
      mode: .automatic, appID: "local.bento.test.notinstalled", trigger: .app)
    model.startSession(config)
    precondition(!model.awake && model.session != nil)
    try checkOS(nil)
    model.stopSession()
    config.trigger = .power
    model.startSession(config)
    try checkOS("PreventUserIdleSystemSleep")
    model.stopSession()
    try checkOS(nil)
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: dir) }
    let partial = dir.appendingPathComponent("Project.zip.crdownload")
    let final = dir.appendingPathComponent("Project.zip")
    let other = dir.appendingPathComponent("Other.part")
    let safari = dir.appendingPathComponent("Movie.mp4.download", isDirectory: true)
    try fm.createDirectory(at: safari, withIntermediateDirectories: false)
    try Data([1]).write(to: partial)
    try Data([2]).write(to: other)
    try Data().write(to: dir.appendingPathComponent("ordinary.pdf"))
    try fm.createSymbolicLink(
      at: dir.appendingPathComponent("link.part"), withDestinationURL: other)
    let found = try PartialDownload.list(in: dir)
    precondition(Set(found.map { $0.name }) == ["Project.zip", "Other", "Movie.mp4"])
    let download = AwakeConfig(mode: .download, file: partial)
    model.startSession(download)
    try checkOS("PreventUserIdleSystemSleep")
    precondition(model.sessionStatus == "Until Project.zip finishes downloading")
    precondition(
      !String(describing: model.handle("bentopower_status", [:])).contains("Project.zip"))
    try fm.removeItem(at: other)
    model.refresh()
    precondition(model.awake)
    func waitForRelease() throws {
      let end = Date().addingTimeInterval(3)
      while model.session != nil && Date() < end {
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
      }
      precondition(!model.awake && model.session == nil)
      try checkOS(nil)
    }
    try fm.moveItem(at: partial, to: final)
    try waitForRelease()
    precondition(model.sessionNote?.contains("Project.zip finished") == true)
    try Data([3]).write(to: partial)
    model.startSession(download)
    try checkOS("PreventUserIdleSystemSleep")
    try fm.removeItem(at: partial)
    try waitForRelease()
    precondition(model.sessionNote?.contains("couldn’t confirm") == true)
    model.startSession(AwakeConfig(mode: .download, file: safari))
    try checkOS("PreventUserIdleSystemSleep")
    try fm.removeItem(at: safari)
    try waitForRelease()
    print(
      "PASS download picker, named task, private status, unrelated changes, rename and cancellation"
    )
    print(
      "PASS macOS verified system and display requests, timed release, extension, waiting, AC automation and final release"
    )
  }
}
