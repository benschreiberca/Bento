import Security
import SwiftUI

// Shared presentation primitives contain no scanner or permission logic.
enum SuiteStyle {
  static let inset: CGFloat = 20
  static let radius: CGFloat = 12
  static let sidebar: CGFloat = 254
  static let statusHeight: CGFloat = 28
  static let minimumWindow = CGSize(width: 860, height: 570)
}
@available(macOS 13, *)
struct SuiteSymbol: View {
  let icon: String
  let tint: Color
  var body: some View {
    Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
      .frame(width: 27, height: 27).background(tint.gradient, in: RoundedRectangle(cornerRadius: 8))
      .accessibilityHidden(true)
  }
}
struct SuiteSurface: ViewModifier {
  func body(content: Content) -> some View {
    content.background(
      Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: SuiteStyle.radius)
    )
    .overlay(RoundedRectangle(cornerRadius: SuiteStyle.radius).stroke(.quaternary, lineWidth: 1))
  }
}
struct SuiteStatus<Content: View>: View {
  @ViewBuilder let content: Content
  var body: some View {
    HStack(spacing: 8) { content }.buttonStyle(.link).font(.system(size: 12)).lineLimit(1)
      .padding(.horizontal, 14).frame(height: SuiteStyle.statusHeight).background(.bar)
  }
}

struct BentoBundle {
  let rawValue: String
  let identifier: String
  static let launcher = BentoBundle(rawValue: "Bento Launcher", identifier: "local.trail.Trail")
  static var appDirectories: [URL] {
    [
      FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
      URL(fileURLWithPath: "/Applications", isDirectory: true),
    ]
  }
  static func home(in directories: [URL]) -> URL? {
    for folder in directories {
      if let url = launcher.sibling(in: folder), launcher.isIntact(at: url) { return url }
    }
    return nil
  }
  static func homeFolders(from app: URL) -> [URL] {
    [app.deletingLastPathComponent()]
      + appDirectories.map { $0.appendingPathComponent("Bento Suite") }
      + appDirectories
      + ["/opt/homebrew", "/usr/local"].map {
        URL(fileURLWithPath: $0 + "/opt/bento-suite/libexec", isDirectory: true)
      }
  }
  static func version(at url: URL) -> String? {
    guard let data = try? Data(contentsOf: url.appendingPathComponent("Contents/Info.plist")),
      let info = try? PropertyListSerialization.propertyList(from: data, format: nil)
        as? [String: Any]
    else { return nil }
    return info["CFBundleShortVersionString"] as? String
  }
  // Validate the code seal for local builds. Ad hoc signing provides integrity, not publisher identity.
  func isIntact(at url: URL) -> Bool {
    var code: SecStaticCode?
    guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else {
      return false
    }
    return SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSCheckNestedCode), nil)
      == errSecSuccess
  }
  func sibling(in directory: URL) -> URL? {
    let app = directory.appendingPathComponent(rawValue + ".app", isDirectory: true)
    let info = app.appendingPathComponent("Contents/Info.plist")
    let file = app.appendingPathComponent("Contents/MacOS/" + rawValue)
    let parent = directory.resolvingSymlinksInPath().path
    guard
      [app, info, file].allSatisfy({ url in
        url.resolvingSymlinksInPath().path == parent
          + String(url.path.dropFirst(directory.path.count))
      }),
      [info, file].allSatisfy({
        (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
      }),
      let data = try? Data(contentsOf: info),
      let dict = try? PropertyListSerialization.propertyList(from: data, format: nil)
        as? [String: Any],
      dict["CFBundleIdentifier"] as? String == identifier,
      dict["CFBundlePackageType"] as? String == "APPL",
      dict["CFBundleExecutable"] as? String == rawValue,
      FileManager.default.isExecutableFile(atPath: file.path)
    else { return nil }
    return app
  }
}

struct BentoHomeButton: View {
  var body: some View {
    Button {
      Self.goHome()
    } label: {
      HStack(spacing: 7) {
        Image(systemName: "chevron.left").font(.system(size: 11, weight: .bold))
        Image(systemName: "square.grid.2x2.fill").font(.system(size: 13))
        Text("Back to Bento Launcher").font(.system(size: 13, weight: .semibold))
      }.foregroundColor(.accentColor).frame(height: 24).contentShape(Rectangle())
    }.buttonStyle(.plain).frame(maxWidth: .infinity, alignment: .leading)
      .help("Open Bento Launcher without stopping this utility")
      .accessibilityLabel("Back to Bento Launcher")
  }

  @MainActor static func goHome() {
    guard let url = BentoBundle.home(in: BentoBundle.homeFolders(from: Bundle.main.bundleURL))
    else {
      let alert = NSAlert()
      alert.messageText = "Bento Launcher unavailable"
      alert.informativeText =
        "This utility can run on its own. Install the Bento suite on macOS 14 or later, or restore the original launcher."
      alert.addButton(withTitle: "View installation guide")
      alert.addButton(withTitle: "Cancel")
      if alert.runModal() == .alertFirstButtonReturn {
        NSWorkspace.shared.open(
          URL(
            string:
              "https://github.com/benschreiberca/Bento/blob/feature/bento-power/docs/BentoHome.md")!
        )
      }
      return
    }
    let options = NSWorkspace.OpenConfiguration()
    let copies = NSRunningApplication.runningApplications(
      withBundleIdentifier: BentoBundle.launcher.identifier)
    // Trail shares the launcher ID. Never redirect to another path just because the ID matches.
    options.createsNewApplicationInstance =
      !copies.isEmpty
      && !copies.contains {
        $0.bundleURL?.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path
      }
    NSWorkspace.shared.openApplication(at: url, configuration: options) { _, error in
      if let error { DispatchQueue.main.async { NSAlert(error: error).runModal() } }
    }
  }
}

// Template art stays legible on light, dark and tinted menu bars.
enum BentoMark {
  static func menu(_ symbol: String, title: String) -> NSImage {
    let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
      .withSymbolConfiguration(.init(pointSize: 13, weight: .semibold))
    let image = NSImage(size: NSSize(width: 23, height: 18), flipped: false) { _ in
      NSColor.black.setFill()
      for y: CGFloat in [1.5, 10] {
        NSBezierPath(
          roundedRect: NSRect(x: 0.5, y: y, width: 4, height: 6.5), xRadius: 1.35, yRadius: 1.35
        ).fill()
      }
      if let glyph {
        let ratio = min(16 / glyph.size.width, 16 / glyph.size.height)
        let w = glyph.size.width * ratio
        let h = glyph.size.height * ratio
        glyph.draw(in: NSRect(x: 15 - w / 2, y: 9 - h / 2, width: w, height: h))
      }
      return true
    }
    image.isTemplate = true
    image.accessibilityDescription = title
    return image
  }
}
struct BentoAppBadge: View {
  var body: some View {
    Image(nsImage: NSApplication.shared.applicationIconImage).resizable()
      .interpolation(.high).frame(width: 37, height: 37).accessibilityHidden(true)
  }
}
