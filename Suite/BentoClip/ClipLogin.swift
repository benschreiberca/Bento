import AppKit
import ServiceManagement

@MainActor final class ClipLogin: ObservableObject {
  @Published private(set) var status = SMAppService.mainApp.status
  @Published private(set) var failed = false

  static var launchedAtLogin: Bool {
    let event = NSAppleEventManager.shared().currentAppleEvent
    return event?.eventID == kAEOpenApplication
      && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue
        == keyAELaunchedAsLogInItem
  }

  func registerFirstLaunch() {
    // Respect subsequent changes in System Settings, including removal of the login item.
    guard !UserDefaults.standard.bool(forKey: "loginConfigured") else { return }
    // A first install may have no background task record yet.
    if status == .notRegistered || status == .notFound { setEnabled(true) }
    if status == .enabled || status == .requiresApproval {
      UserDefaults.standard.set(true, forKey: "loginConfigured")
    }
  }

  func refresh() {
    status = SMAppService.mainApp.status
  }

  func setEnabled(_ enabled: Bool) {
    do {
      if enabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      UserDefaults.standard.set(true, forKey: "loginConfigured")
      failed = false
    } catch {
      failed = true
      NSLog("BentoClip login item: %@", error.localizedDescription)
    }
    refresh()
  }

  func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}
