import AppKit

// No interaction with NSPasteboard, login items or the real SQLite database.
@MainActor private final class SyntheticBoard: ClipBoard {
  var revision = 0
  var access = ClipAccess.allowed
  var frontApp: String? = "test.editor"
  var markers: Set<String> = ["public.utf8-plain-text"]
  var source: String?
  private let body = String(repeating: "a", count: 65_000)
  func text() -> String? { String(revision) + body }
  func write(_ text: String) -> Bool { false }
}

@main struct ClipFootprint {
  static func footprint() -> Double {
    var info = task_vm_info_data_t()
    let capacity = MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size
    var count = mach_msg_type_number_t(capacity)
    let status = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: capacity) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    precondition(status == KERN_SUCCESS)
    return Double(info.phys_footprint) / 1_048_576
  }

  @MainActor static func main() {
    let dir = URL(fileURLWithPath: ".build", isDirectory: true)
      .appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let board = SyntheticBoard()
    let model = ClipModel(board: board, directory: dir, historyVisible: false)
    model.configure(limit: 200)
    let initial = footprint()
    let start = ProcessInfo.processInfo.systemUptime
    for i in 1...200 {
      autoreleasepool {
        board.revision = i
        model.poll()
      }
    }
    let seconds = ProcessInfo.processInfo.systemUptime - start
    let delta = footprint() - initial
    print("200 background copies, MiB growth:", delta, "elapsed seconds:", seconds)
    precondition(model.recording && model.clips.isEmpty)
    precondition(delta < 16, "Background capture should not retain the decoded history page")
    precondition(model.menuClips(pinsOnly: false).count == 8)
    model.setHistoryVisible(true)
    precondition(model.count == 200 && model.clips.count == 200 && model.clips.first?.text == board.text())
    model.setHistoryVisible(false)
    precondition(model.clips.isEmpty)
  }
}
