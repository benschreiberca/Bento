import SwiftUI
import UIKit

@MainActor final class Studio: KeyTarget {
  let recorder = Recorder()
  let editor = UITextView()
  let blank = UIView(frame: .zero)
  let file = URL.applicationSupportDirectory.appendingPathComponent("PrivateVoice/Latest.json")
  @Published var native = false
  @Published var notice = ""
  @Published var preview = ""
  @Published var working = false
  @Published var trainingAudio = false
  @Published var instruction = ""
  @Published var local = LocalState()
  @Published var teaching = false
  @Published var setup = false
  @Published var empty = true
  @Published var locale = UserDefaults.standard.string(forKey: "locale") ?? "en-CA" {
    didSet { UserDefaults.standard.set(locale, forKey: "locale") }
  }
  private var storageUnavailable = false
  override init() {
    super.init()
    recorder.studio = self
    editor.backgroundColor = .clear
    editor.font = .preferredFont(forTextStyle: .title3)
    editor.adjustsFontForContentSizeCategory = true
    editor.textContainerInset = UIEdgeInsets(top: 14, left: 12, bottom: 14, right: 12)
    editor.autocapitalizationType = .sentences
    editor.inputView = blank
    editor.accessibilityLabel = "Practice editor"
    editor.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
    reload()
  }
  func reload() {
    do {
      local = try LocalState.read(from: file)
      storageUnavailable = false
    } catch {
      storageUnavailable = true
      notice = "Couldn’t open your saved item. Unlock your phone and reopen the app."
    }
  }
  @discardableResult func update(_ change: (inout LocalState) throws -> Void) -> Bool {
    if storageUnavailable { reload() }
    guard !storageUnavailable else { return false }
    do {
      var copy = local
      try change(&copy)
      try copy.save(to: file)
      local = copy
      notice = ""
      return true
    } catch {
      notice = error.localizedDescription
      return false
    }
  }
  func saveDictation(_ text: String) -> Bool {
    let saved = update { try $0.finish(text) }
    if !saved { preview = text }
    return saved
  }
  func switchMode(native: Bool, voiceOnly: Bool) {
    settings = false
    generation += 1
    if !native { compact = voiceOnly }
    self.native = native
    editor.inputView = native ? nil : blank
    editor.becomeFirstResponder()
    editor.reloadInputViews()
  }
  override var words: [String] { local.profile.spellings.sorted { $0.key < $1.key }.map(\.value) }
  override var before: String {
    let s = editor.text as NSString
    return s.substring(to: min(s.length, editor.selectedRange.location))
  }
  override var after: String {
    let s = editor.text as NSString
    return s.substring(from: min(s.length, NSMaxRange(editor.selectedRange)))
  }
  override var selected: Bool { editor.selectedRange.length > 0 }
  override func insert(_ text: String) {
    if !editor.isFirstResponder { editor.becomeFirstResponder() }
    editor.insertText(text)
    empty = editor.text.isEmpty
    editor.scrollRangeToVisible(editor.selectedRange)
  }
  override func erase() {
    editor.deleteBackward()
    empty = editor.text.isEmpty
  }
  override func move(_ count: Int) {
    if let from = editor.selectedTextRange?.start,
      let to = editor.position(from: from, offset: count)
    {
      editor.selectedTextRange = editor.textRange(from: to, to: to)
    }
  }
  override func voice() { recorder.toggle(.dictate) }
  override func train() {
    guard !working else { return }
    instruction = ""
    editor.resignFirstResponder()
    teaching = true
  }
  func copy(_ text: String) {
    UIPasteboard.general.setItems([["public.utf8-plain-text": text]], options: [.localOnly: true])
    notice = "Copied on this iPhone."
  }
}
struct PracticeEditor: UIViewRepresentable {
  let studio: Studio
  func makeCoordinator() -> Coordinator { Coordinator(studio) }
  func makeUIView(context: Context) -> UITextView {
    studio.editor.delegate = context.coordinator
    return studio.editor
  }
  func updateUIView(_ uiView: UITextView, context: Context) {}
  @MainActor final class Coordinator: NSObject, UITextViewDelegate {
    weak var studio: Studio?
    init(_ studio: Studio) { self.studio = studio }
    func textViewDidChange(_ textView: UITextView) { studio?.empty = textView.text.isEmpty }
    func textViewDidChangeSelection(_ textView: UITextView) { studio?.objectWillChange.send() }
  }
}
