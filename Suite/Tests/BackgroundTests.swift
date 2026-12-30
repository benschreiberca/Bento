import SwiftUI

@main struct BackgroundTests {
  @MainActor static func main() {
    _ = NSApplication.shared
    var loads = 0
    let host = UtilityHost(title: "Test", size: NSSize(width: 320, height: 240)) {
      loads += 1
      return Text("Test")
    }
    precondition(host.window == nil && loads == 0)
    autoreleasepool {
      let first = host.makeWindow()
      precondition(first === host.makeWindow() && loads == 1)
      first.close()
      precondition(first.contentViewController == nil)
    }
    precondition(host.window == nil)
    let second = host.makeWindow()
    precondition(loads == 2)
    host.canUnload = { false }
    host.applicationDidHide(Notification(name: NSApplication.didHideNotification))
    precondition(second.contentViewController != nil)
    host.canUnload = { true }
    host.applicationDidHide(Notification(name: NSApplication.didHideNotification))
    precondition(second.contentViewController == nil && loads == 2)
    host.applicationWillUnhide(Notification(name: NSApplication.willUnhideNotification))
    precondition(second.contentViewController != nil && loads == 3)
    second.close()
    precondition(host.window == nil)
    print("PASS settings are lazy, reused while open, and released on close")
  }
}
