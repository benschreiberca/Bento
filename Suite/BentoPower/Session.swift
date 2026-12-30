import AppKit
import Combine
import IOKit.ps

extension PowerModel {
  func monitor() {
    guard !isMonitoring else { return }
    isMonitoring = true
    // React promptly to unplug events, including while the window is closed.
    if let source = IOPSNotificationCreateRunLoopSource(
      { _ in
        NotificationCenter.default.post(
          name: Notification.Name("BentoPowerSupplyChange"), object: nil)
      }, nil)?.takeRetainedValue()
    {
      CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
      powerSource = source
    }
    Timer.publish(every: 15, on: .main, in: .common).autoconnect()
      .sink { [weak self] _ in self?.refresh() }.store(in: &observations)
    for name in [
      NSWorkspace.didWakeNotification, NSWorkspace.didLaunchApplicationNotification,
      NSWorkspace.didTerminateApplicationNotification,
      NSWorkspace.didActivateApplicationNotification,
      NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification,
    ] {
      NSWorkspace.shared.notificationCenter.publisher(for: name)
        .receive(on: RunLoop.main).sink { [weak self] _ in
          guard let self else { return }
          switch name {
          case NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
               NSWorkspace.didActivateApplicationNotification:
            guard self.session?.config.watchesApp == true else { return }
          case NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification:
            guard self.session?.config.trigger == .drive else { return }
          default: break
          }
          self.refresh()
        }.store(in: &observations)
    }
    for name in [
      NSApplication.didChangeScreenParametersNotification,
      ProcessInfo.thermalStateDidChangeNotification, Notification.Name("BentoPowerSupplyChange"),
    ] {
      NotificationCenter.default.publisher(for: name)
        .receive(on: RunLoop.main).sink { [weak self] _ in self?.refresh() }.store(
          in: &observations)
    }
  }

  func input(for config: AwakeConfig, now: Date) -> AwakeInput {
    var i = AwakeInput(reading: reading, now: now)
    if config.mode == .automatic, config.trigger == .drive, let id = config.driveID {
      let mounts =
        FileManager.default.mountedVolumeURLs(
          includingResourceValuesForKeys: [.volumeUUIDStringKey], options: [.skipHiddenVolumes])
        ?? []
      i.driveMounted = mounts.contains {
        (try? $0.resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString) == id
      }
    }
    if config.watchesApp, let id = config.appID {
      i.frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == id
      i.appRunning = NSRunningApplication.runningApplications(withBundleIdentifier: id).contains {
        !$0.isTerminated
      }
    }
    if config.mode == .download, let url = config.file {
      i.fileExists = watchedDownload?.matches(url) ?? (PartialDownload(url) != nil)
    }
    if config.mode == .automatic && config.trigger == .display {
      i.externalDisplay = NSScreen.screens.contains { screen in
        guard
          let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")]
            as? NSNumber
        else { return false }
        return CGDisplayIsBuiltin(number.uint32Value) == 0
      }
    }
    return i
  }
  func startSession(_ config: AwakeConfig) {
    guard session == nil else { return }
    refresh()
    sessionNote = nil
    error = nil
    let now = Date()
    if config.mode == .download, let url = config.file, let item = PartialDownload(url) {
      watch(item)
    }
    let next = config.make(at: now)
    session = next
    reconcile(next, now: now)
    if session != nil, let end = next.deadline {
      let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in
        Task { @MainActor in self?.refresh() }
      }
      deadlineTimer = timer
      RunLoop.main.add(timer, forMode: .common)
    }
  }
  private func watch(_ item: PartialDownload) {
    watchedDownload = item
    // Observe the selected file only. The regular refresh also checks its identity.
    let fd = open(item.url.path, O_EVTONLY | O_NOFOLLOW | O_CLOEXEC)
    guard fd >= 0 else { return }
    let source = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: fd,
      eventMask: [.rename, .delete, .revoke], queue: .main)
    source.setCancelHandler { close(fd) }
    source.setEventHandler { [weak self] in
      guard let self, self.watchedDownload == item else { return }
      self.refresh()
    }
    fileEvents = source
    source.resume()
  }
  func extendSession() {
    guard let running = session, let end = running.deadline, end > Date() else { return }
    let extended = end.addingTimeInterval(900)
    var config = running.config
    if config.mode == .timer { config.minutes += 15 }
    if config.mode == .until { config.until = extended }
    session = AwakeSession(config: config, deadline: extended)
    deadlineTimer?.fireDate = extended
  }
  func stopSession(_ reason: String? = nil) {
    deadlineTimer?.invalidate()
    deadlineTimer = nil
    guard hold.set(false) else {
      error = "macOS couldn’t release the sleep request. Stop again or quit BentoPower."
      return
    }
    fileEvents?.cancel()
    fileEvents = nil
    watchedDownload = nil
    if session?.config.mode == .download { draft.file = nil }
    session = nil
    awake = false
    error = nil
    sessionNote = reason
  }
  func reconcile(_ current: AwakeSession, now: Date) {
    let decision = current.evaluate(input(for: current.config, now: now))
    if case .end(let reason) = decision {
      if reason == .fileGone, let item = watchedDownload {
        stopSession(item.endMessage)
      } else if reason == .appClosed, awake, let name = current.config.appName {
        stopSession("\(name) quit. Your Mac can sleep again.")
      } else {
        stopSession(reason.rawValue)
      }
      return
    }
    let requested = decision == .keep
    guard hold.set(requested, display: current.config.displayOn) else {
      if requested {
        stopSession("macOS declined the Keep Awake request.")
      } else {
        error = "The request could not be released. Stop again or quit BentoPower."
      }
      return
    }
    if awake != hold.active { awake = hold.active }
    if error != nil { error = nil }
  }
  var sessionStatus: String {
    guard let current = session else { return "No active session" }
    if !awake { return "Waiting for the trigger" }
    if current.config.mode == .download || current.config.mode == .application {
      return current.config.label
    }
    if let until = current.deadline {
      return "Awake until " + until.formatted(date: .omitted, time: .shortened)
    }
    return current.config.displayOn ? "Mac and display awake" : "Keeping this Mac awake"
  }
}
