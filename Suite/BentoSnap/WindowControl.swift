import AppKit
import ApplicationServices

protocol ControllableWindow: Equatable {
  func frame() -> CGRect?
  func writable(_ name: String) -> Bool
  func move(to frame: CGRect, resize: Bool) -> Bool
}

private struct WindowTarget: ControllableWindow {
  let element: AXUIElement
  static func == (lhs: Self, rhs: Self) -> Bool { CFEqual(lhs.element, rhs.element) }

  static func focused() -> WindowTarget? {
    guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid()
    else { return nil }
    let owner = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(owner, 0.5)
    var value: CFTypeRef?
    guard
      AXUIElementCopyAttributeValue(owner, kAXFocusedWindowAttribute as CFString, &value)
        == .success,
      let value, CFGetTypeID(value) == AXUIElementGetTypeID()
    else { return nil }
    let target = WindowTarget(element: value as! AXUIElement)
    AXUIElementSetMessagingTimeout(target.element, 0.5)
    return target
  }

  func read(_ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else {
      return nil
    }
    return value
  }

  func frame() -> CGRect? {
    var point = CGPoint.zero
    var size = CGSize.zero
    guard let position = read(kAXPositionAttribute), let dimensions = read(kAXSizeAttribute),
      CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(dimensions) == AXValueGetTypeID(),
      AXValueGetValue(position as! AXValue, .cgPoint, &point),
      AXValueGetValue(dimensions as! AXValue, .cgSize, &size),
      point.x.isFinite, point.y.isFinite, size.width.isFinite, size.height.isFinite,
      size.width > 0, size.height > 0
    else { return nil }
    return CGRect(origin: point, size: size)
  }

  func writable(_ name: String) -> Bool {
    var result = DarwinBoolean(false)
    return AXUIElementIsAttributeSettable(element, name as CFString, &result) == .success
      && result.boolValue
  }

  func move(to frame: CGRect, resize: Bool) -> Bool {
    var point = frame.origin
    var size = frame.size
    guard let position = AXValueCreate(.cgPoint, &point),
      let dimensions = AXValueCreate(.cgSize, &size)
    else { return false }
    if resize
      && AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, dimensions) != .success
    {
      return false
    }
    return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, position)
      == .success
  }
}

@MainActor final class WindowControl {
  private var session = WindowSession<WindowTarget>()

  func run(_ layout: WindowLayout?) -> String? {
    guard let target = WindowTarget.focused() else {
      return "Focus a window in another app first."
    }
    guard target.read("AXFullScreen") as? Bool != true else { return "Exit full screen first." }
    let displays = NSScreen.screens
    guard let height = displays.first?.frame.height else { return "No display available." }
    let screens = displays.map {
      WindowGeometry.accessibleFrame($0.visibleFrame, primaryHeight: height)
    }
    return session.apply(layout, to: target, screens: screens)
  }
}

struct WindowSession<Target: ControllableWindow> {
  private var history = WindowHistory<Target>()

  mutating func apply(_ layout: WindowLayout?, to target: Target, screens: [CGRect]) -> String? {
    guard let before = target.frame() else { return "This window has no readable frame." }
    let after: CGRect
    if let layout {
      guard let screen = WindowGeometry.display(for: before, in: screens) else {
        return "No display available."
      }
      after = layout.frame(in: screen, current: before)
    } else if let saved = history.frame(for: target) {
      guard screens.contains(where: { $0.intersects(saved) }) else {
        return "Reconnect the original display to undo."
      }
      after = saved
    } else {
      return "No previous position for this window."
    }
    if after == before {
      if layout == nil { history.remove(target) }
      return nil
    }
    let resize = before.size != after.size
    guard target.writable(kAXPositionAttribute), !resize || target.writable(kAXSizeAttribute) else {
      return "This window cannot be moved or resized."
    }
    guard target.move(to: after, resize: resize) else {
      if let changed = target.frame(), changed != before {
        if !target.move(to: before, resize: changed.size != before.size), layout != nil {
          history.save(before, for: target)
        }
      }
      return "The app declined the window change."
    }
    var actual = target.frame()
    // AppKit can clamp AXSize to the space remaining at the old origin.
    // Retry once from the destination, keeping a single undo entry.
    if resize, before.origin != after.origin, let moved = actual,
      moved.origin == after.origin, moved.size != after.size
    {
      _ = target.move(to: after, resize: true)
      actual = target.frame()
    }
    if layout != nil && actual != before { history.save(before, for: target) }
    guard actual == after else { return "The app did not accept the exact size or position." }
    if layout == nil { history.remove(target) }
    return nil
  }
}
