import CoreGraphics
import Foundation

private final class FixtureWindow: ControllableWindow {
  var bounds: CGRect
  var minimum: CGFloat = 0
  var decline = false
  var clipAtOldOrigin: CGRect?
  init(_ frame: CGRect) { bounds = frame }
  static func == (lhs: FixtureWindow, rhs: FixtureWindow) -> Bool { lhs === rhs }
  func frame() -> CGRect? { bounds }
  func writable(_ name: String) -> Bool { true }
  func move(to frame: CGRect, resize: Bool) -> Bool {
    if decline { return false }
    let oldOrigin = bounds.origin
    bounds = frame
    // AppKit caps AXSize at the space remaining at the pre-move origin.
    if let screen = clipAtOldOrigin, resize {
      bounds.size.width = min(frame.width, screen.maxX - oldOrigin.x)
      bounds.size.height = min(frame.height, screen.maxY - oldOrigin.y)
    }
    bounds.size.width = max(minimum, bounds.width)
    return true
  }
}

@main
struct BentoSnapTests {
  @MainActor static func main() {
    // AX coordinates start at the primary screen's top edge, even on a taller display.
    let left = WindowGeometry.accessibleFrame(
      CGRect(x: -1440, y: 100, width: 1440, height: 950), primaryHeight: 900)
    precondition(left == CGRect(x: -1440, y: -150, width: 1440, height: 950))
    let main = CGRect(x: 0, y: 25, width: 1001, height: 801)
    let straddling = CGRect(x: -320, y: 100, width: 350, height: 500)
    precondition(WindowGeometry.display(for: straddling, in: [main, left]) == left)
    precondition(WindowGeometry.display(for: straddling, in: []) == nil)
    let detached = CGRect(x: -2400, y: 70, width: 100, height: 100)
    precondition(WindowGeometry.display(for: detached, in: [main, left]) == left)

    precondition(
      WindowLayout.topRight.frame(in: left, current: straddling)
        == CGRect(x: -720, y: -150, width: 720, height: 475))
    precondition(
      WindowLayout.bottomLeft.frame(in: left, current: straddling)
        == CGRect(x: -1440, y: 325, width: 720, height: 475))
    precondition(
      WindowLayout.center.frame(in: left, current: straddling)
        == CGRect(x: -895, y: 75, width: 350, height: 500))
    precondition(WindowLayout.maximize.frame(in: main, current: straddling) == main)
    precondition(WindowLayout.center.frame(in: main, current: left) == main)
    for layouts: [WindowLayout] in [[.left, .right], [.firstThird, .middleThird, .lastThird]] {
      let frames = layouts.map { $0.frame(in: main, current: straddling) }
      precondition(frames.first!.minX == 0 && frames.last!.maxX == 1001)
      for (a, b) in zip(frames, frames.dropFirst()) {
        precondition(a.maxX == b.minX && a.height == main.height && b.height == main.height)
      }
    }
    for layout in WindowLayout.allCases {
      precondition(main.contains(layout.frame(in: main, current: straddling)))
    }

    // Independent expected frames, in Accessibility coordinates, on an odd-sized display.
    // Check the physical key as well as the label, frame and same-window Undo.
    let bindings: [(String, Int, WindowLayout, CGRect)] = [
      ("←", 123, .left, CGRect(x: 0, y: 25, width: 501, height: 801)),
      ("→", 124, .right, CGRect(x: 501, y: 25, width: 500, height: 801)),
      ("↑", 126, .top, CGRect(x: 0, y: 25, width: 1001, height: 401)),
      ("↓", 125, .bottom, CGRect(x: 0, y: 426, width: 1001, height: 400)),
      ("U", 32, .topLeft, CGRect(x: 0, y: 25, width: 501, height: 401)),
      ("I", 34, .topRight, CGRect(x: 501, y: 25, width: 500, height: 401)),
      ("J", 38, .bottomLeft, CGRect(x: 0, y: 426, width: 501, height: 400)),
      ("K", 40, .bottomRight, CGRect(x: 501, y: 426, width: 500, height: 400)),
      ("1", 18, .firstThird, CGRect(x: 0, y: 25, width: 334, height: 801)),
      ("2", 19, .middleThird, CGRect(x: 334, y: 25, width: 333, height: 801)),
      ("3", 20, .lastThird, CGRect(x: 667, y: 25, width: 334, height: 801)),
      ("↩", 36, .maximize, main),
      ("C", 8, .center, CGRect(x: 301, y: 276, width: 400, height: 300)),
    ]
    precondition(Set(bindings.map { $0.2 }) == Set(WindowLayout.allCases))
    precondition(WindowShortcuts.defaults.count == bindings.count + 1)
    precondition(WindowShortcuts.defaults["undo"] == "Z" && WindowShortcuts.codes["Z"] == 6)
    precondition(WindowModifiers.controlOptionCommand.flags == 0x1900)
    let origin = CGRect(x: 90, y: 70, width: 400, height: 300)
    for (key, code, layout, expected) in bindings {
      precondition(WindowShortcuts.defaults[layout.rawValue] == key)
      precondition(WindowShortcuts.codes[key] == code)
      let target = FixtureWindow(origin)
      target.clipAtOldOrigin = main
      var check = WindowSession<FixtureWindow>()
      if let error = check.apply(layout, to: target, screens: [main]) {
        print("FAIL", layout.title, error, target.bounds, "expected", expected)
        exit(1)
      }
      precondition(target.bounds == expected, layout.title)
      precondition(check.apply(nil, to: target, screens: [main]) == nil)
      precondition(target.bounds == origin, "Undo " + layout.title)
    }
    print("PASS 13 default key mappings and frames, plus Undo after every layout")

    // Two windows of one app must never consume each other's undo target.
    var history = WindowHistory<Int>()
    history.save(main, for: 10)
    history.save(left, for: 11)
    precondition(history.frame(for: 10) == main && history.frame(for: 12) == nil)
    history.save(straddling, for: 10)
    precondition(history.frame(for: 10) == straddling)
    history.remove(10)
    precondition(history.frame(for: 10) == nil && history.frame(for: 11) == left)
    for id in 12...61 { history.save(main, for: id) }
    precondition(history.frame(for: 11) == nil && history.frame(for: 12) == main)

    // Confirm a failed or constrained restore leaves the original target available.
    var session = WindowSession<FixtureWindow>()
    let first = FixtureWindow(straddling)
    let other = FixtureWindow(straddling)
    let screens = [main, left]
    precondition(session.apply(.maximize, to: first, screens: screens) == nil)
    precondition(first.bounds == left)
    precondition(session.apply(nil, to: other, screens: screens) != nil)
    precondition(other.bounds == straddling)
    first.decline = true
    precondition(session.apply(nil, to: first, screens: screens) != nil)
    first.decline = false
    first.minimum = 450
    precondition(session.apply(nil, to: first, screens: screens) != nil)
    first.minimum = 0
    precondition(session.apply(nil, to: first, screens: screens) == nil)
    precondition(first.bounds == straddling)
    precondition(session.apply(nil, to: first, screens: screens) != nil)
    let detachedTarget = FixtureWindow(left)
    precondition(session.apply(.right, to: detachedTarget, screens: screens) == nil)
    precondition(session.apply(nil, to: detachedTarget, screens: [main]) != nil)
    precondition(session.apply(nil, to: detachedTarget, screens: screens) == nil)
    precondition(detachedTarget.bounds == left)

    let suite = "BentoSnap.tests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let model = WindowModel(defaults: defaults)
    precondition(model.handle("bentosnap_status", [:])["enabled"] as? Bool == false)
    precondition(model.handle("bentosnap_apply", ["layout": "left"])["error"] != nil)
    precondition(model.handle("bentosnap_undo", [:])["error"] != nil)
    precondition(model.handle("bentosnap_apply", ["layout": "random"])["error"] != nil)
    precondition(model.handle("bentosnap_settings", ["enabled": true])["error"] != nil)
    precondition(!model.enabled)
    precondition(model.handle("bentosnap_apply", ["layout": "undo"])["error"] != nil)
    precondition(model.handle("bentosnap_settings", ["key": "C"])["error"] != nil)
    precondition(
      model.handle("bentosnap_settings", ["layout": "left", "key": 9])["error"] != nil)
    precondition(model.handle("bentosnap_settings", ["modifiers": "none"])["error"] != nil)
    precondition(
      model.handle("bentosnap_settings", ["modifiers": "controlOption"])["error"] == nil)
    precondition(WindowModel(defaults: defaults).modifiers == .controlOption)
    precondition(
      model.handle(
        "bentosnap_settings", ["layout": "right", "key": "←", "modifiers": "optionCommand"])[
          "error"] != nil)
    precondition(model.modifiers == .controlOption && model.keys["right"] == "→")
    precondition(
      model.handle("bentosnap_settings", ["layout": "left", "key": "A"])["error"] == nil)
    precondition(WindowModel(defaults: defaults).keys["left"] == "A")
    precondition(
      model.handle("bentosnap_settings", ["layout": "undo", "key": "off"])["error"] == nil)
    precondition(model.keys["undo"] == "off")
    precondition(
      (model.handle("bentosnap_layouts", [:])["layouts"] as? [[String: String]])?.count == 13)
    print("BentoSnap geometry, per-window restore, shortcut settings and off switch passed")
  }
}
