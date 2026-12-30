import Foundation

@main struct BentoTests {
  @MainActor static func main() async throws {
    var seen = [BentoItem: Int]()
    let failures = await Launcher.batch(targets: BentoItem.allCases, launcherOK: true) { item in
      seen[item, default: 0] += 1
      return item != .clip && item != .power
    }
    precondition(seen.count == 5 && seen.values.allSatisfy { $0 == 1 })
    precondition(failures == ["BentoClip", "BentoPower"])
    let empty = await Launcher.batch(targets: [], launcherOK: false) { _ in
      fatalError("No utilities installed")
    }
    precondition(empty == ["Bento Launcher"])
    let success = await Launcher.batch(targets: [.app, .bar], launcherOK: true) { _ in true }
    precondition(success.isEmpty)
    precondition(Set(utilityTools.map(\.name)) == ["bento_status", "bento_request_open"])
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    guard Set(BentoItem.allCases.map(\.identifier)).count == 5 else {
      print("FAIL home does not include all five utilities")
      exit(1)
    }
    let versions = try VersionCatalog.decode(
      Data(contentsOf: URL(fileURLWithPath: "BentoVersions.json")))
    let current = versions.apps["Bento"]!
    for name in ["Bento"] + BentoItem.allCases.map(\.rawValue) {
      precondition(versions.status(name, installed: current) == .current)
      precondition(versions.status(name, installed: "2.0.0") == .update(current))
      precondition(versions.status(name, installed: "999.99.99") == .newer)
    }
    precondition(versions.status("BentoPower", installed: nil) == .unknown)
    precondition(versions.status("BentoPower", installed: "0.x") == .unknown)
    precondition((try? VersionCatalog.decode(Data("{}".utf8))) == nil)
    var bad = versions.apps
    bad["BentoPower"] = "https://invalid.example/"
    let invalid = try JSONEncoder().encode(bad)
    precondition((try? VersionCatalog.decode(invalid)) == nil)
    precondition(BentoItem.power.installed(in: root, extra: []) == nil)
    let item = BentoItem.bar
    precondition(item.sibling(in: root) == nil)
    let dest = root.appendingPathComponent("BentoBar.app")
    let contents = dest.appendingPathComponent("Contents")
    let binary = contents.appendingPathComponent("MacOS/BentoBar")
    try fm.createDirectory(
      at: binary.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("test".utf8).write(to: binary)
    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
    func writeInfo(_ id: String) throws {
      try PropertyListSerialization.data(
        fromPropertyList: [
          "CFBundleIdentifier": id, "CFBundleExecutable": "BentoBar", "CFBundlePackageType": "APPL",
        ], format: .binary, options: 0
      ).write(to: contents.appendingPathComponent("Info.plist"))
    }
    try writeInfo("incorrect.id")
    precondition(item.sibling(in: root) == nil)
    try writeInfo(item.identifier)
    precondition(item.sibling(in: root)?.path == dest.path)
    if item.isIntact(at: dest) {
      print("FAIL — unsigned executable")
      exit(1)
    }
    let parent = URL(fileURLWithPath: ".build/Bento Suite", isDirectory: true)
    precondition(BentoBundle.home(in: [root]) == nil)
    guard BentoBundle.home(in: [root, parent])?.lastPathComponent == "Bento Launcher.app" else {
      print("FAIL expected Bento Launcher.app")
      exit(1)
    }
    for name in BentoItem.allCases.map(\.rawValue) {
      let utility = parent.appendingPathComponent(name + ".app")
      precondition(
        BentoBundle.home(in: BentoBundle.homeFolders(from: utility))?.lastPathComponent
          == "Bento Launcher.app")
    }
    precondition(BentoItem.power.installed(in: root, extra: [parent]) != nil)
    let dashboard = Launcher(directory: parent)
    precondition(dashboard.icons.isEmpty, "Background launch should defer icons")
    dashboard.refresh()
    precondition(dashboard.icons.count == 5)
    for installed in BentoItem.allCases {
      guard let path = installed.sibling(in: parent), installed.isIntact(at: path) else {
        print("FAIL — could not verify", installed.rawValue)
        exit(1)
      }
    }
    let power = URL(fileURLWithPath: ".build/power", isDirectory: true)
    if fm.fileExists(atPath: power.appendingPathComponent("BentoPower.app").path) {
      precondition(
        BentoItem.power.installed(in: root, extra: [power])?.lastPathComponent == "BentoPower.app")
    }
    let outside = root.appendingPathComponent("Outside.app")
    try fm.moveItem(at: dest, to: outside)
    try fm.createSymbolicLink(at: dest, withDestinationURL: outside)
    precondition(item.sibling(in: root) == nil)
    print(
      "PASS — launcher discovery, five utilities, missing, mismatched and linked bundles, version checks"
    )
  }
}
