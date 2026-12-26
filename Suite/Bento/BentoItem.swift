import Foundation
import Security

enum BentoItem: String, CaseIterable, Identifiable {
  case app = "BentoClean"
  case window = "BentoSnap"
  case clip = "BentoClip"
  case bar = "BentoBar"
  case power = "BentoPower"
  var id: String { rawValue }
  var identifier: String {
    // Keep original macOS identities so the name change retains each app's preferences.
    switch self {
    case .app: return "local.apptrail.Uninstaller"
    case .window: return "local.trail.WindowTrail"
    case .clip: return "local.trail.ClipTrail"
    case .bar: return "local.trail.BarTrail"
    case .power: return "local.bento.BentoPower"
    }
  }
  var summary: String {
    switch self {
    case .app: return "See last use and review files before removal."
    case .window: return "Snap, center and restore windows."
    case .clip: return "Find and pin recently copied text."
    case .bar: return "Group shortcuts and hide menu bar icons."
    case .power: return "Monitor battery health and keep tasks awake."
    }
  }
  var switchNote: String {
    switch self {
    case .clip: return "Save any clipboard items you need first. In-memory history will be lost."
    case .app: return "Finish pending work or undo a removal before switching."
    case .power: return "Any Keep Awake session will stop."
    case .window: return "Window shortcuts will pause during the switch."
    case .bar: return "Saved groups will carry over."
    }
  }
  var tools: String {
    switch self {
    case .app:
      return
        "Agents can list apps, read usage and scan results, adjust selections and request actions for local review."
    case .clip:
      return
        "Agents can see settings, pause recording and change retention. Clipboard contents stay private."
    case .bar: return "Agents can list apps, edit groups, change menus and operate the divider."
    case .window:
      return "Agents can change keyboard shortcuts and move or restore the focused window."
    case .power:
      return "Agents can read battery, temperature status, sleep status and usage profiles."
    }
  }
  var permission: String {
    switch self {
    case .app: return "Full Disk Access optional"
    case .window: return "Uses Accessibility"
    case .clip: return "Clipboard recording opt-in"
    case .bar: return "Uses the menu bar"
    case .power: return "Battery read-only · Keep Awake optional"
    }
  }
  private var bundle: BentoBundle { BentoBundle(rawValue: rawValue, identifier: identifier) }
  func isIntact(at url: URL) -> Bool { bundle.isIntact(at: url) }
  func sibling(in directory: URL) -> URL? { bundle.sibling(in: directory) }
  func installed(in directory: URL, extra: [URL] = BentoBundle.appDirectories) -> URL? {
    if let local = sibling(in: directory) { return local }
    guard self == .power else { return nil }
    return extra.lazy.compactMap { sibling(in: $0) }.first
  }
}
