import SwiftUI
import UIKit

@MainActor final class DocumentTarget: KeyTarget {
  weak var controller: KeyboardController?
  private var proxy: UITextDocumentProxy? { controller?.textDocumentProxy }
  override var before: String { proxy?.documentContextBeforeInput ?? "" }
  override var after: String { proxy?.documentContextAfterInput ?? "" }
  override var selected: Bool { proxy?.selectedText?.isEmpty == false }
  override var needsGlobe: Bool { controller?.needsInputModeSwitchKey == true }
  override func nextKeyboard() { controller?.advanceToNextInputMode() }
  override func insert(_ text: String) { proxy?.insertText(text) }
  override func erase() { proxy?.deleteBackward() }
  override func move(_ count: Int) { proxy?.adjustTextPosition(byCharacterOffset: count) }
  override func resize(_ height: CGFloat) { controller?.height.constant = height }
  var linked: Bool {
    #if LINKED
      return controller?.hasFullAccess == true
    #else
      return false
    #endif
  }
  func check() {
    guard linked else {
      if voiceLabel != "Voice" {
        voiceLabel = "Voice"
        recording = false
        hint = ""
      }
      return
    }
    let p = VoiceLink.read()
    let label = p == nil ? "Voice" : (p?.result == nil ? "Stop" : "Insert")
    if voiceLabel != label {
      voiceLabel = label
      recording = label == "Stop"
      hint = label == "Stop" ? "Recording" : ""
    }
  }
  override func voice() {
    guard linked, let p = VoiceLink.read() else {
      #if LINKED
        hint = linked ? "Start Link in BentoVoice" : "Link needs Full Access"
      #else
        hint = "Dictate in BentoVoice, then copy & paste"
      #endif
      return
    }
    if let text = p.result {
      guard voiceLabel == "Insert" else {
        check()
        return
      }
      commit(text)
      VoiceLink.clear()
      check()
    } else if voiceLabel == "Stop" {
      VoiceLink.requestStop(p.id)
      hint = "Finishing…"
    }
  }
}

final class KeyboardController: UIInputViewController {
  let target = DocumentTarget()
  var height: NSLayoutConstraint!
  var timer: Timer?
  var host: UIHostingController<BentoBoard>!
  var landscape: Bool { traitCollection.verticalSizeClass == .compact }
  override func viewDidLoad() {
    super.viewDidLoad()
    target.controller = self
    height = view.heightAnchor.constraint(equalToConstant: target.height(landscape: landscape))
    height.priority = .init(999)
    host = UIHostingController(rootView: BentoBoard(target: target, landscape: landscape))
    addChild(host)
    host.view.translatesAutoresizingMaskIntoConstraints = false
    host.view.backgroundColor = .clear
    view.addSubview(host.view)
    NSLayoutConstraint.activate([
      host.view.topAnchor.constraint(equalTo: view.topAnchor),
      host.view.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
      host.view.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
      host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])
    host.didMove(toParent: self)
    registerForTraitChanges([UITraitVerticalSizeClass.self]) {
      (vc: KeyboardController, _: UITraitCollection) in
      vc.host.rootView = BentoBoard(target: vc.target, landscape: vc.landscape)
      vc.height.constant = vc.target.height(landscape: vc.landscape)
    }
  }
  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    height.isActive = true
    target.generation += 1
    target.check()
    timer?.invalidate()
    if target.linked {
      timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
        Task { @MainActor in self?.target.check() }
      }
    }
  }
  override func viewWillDisappear(_ animated: Bool) {
    timer?.invalidate()
    timer = nil
    target.generation += 1
    super.viewWillDisappear(animated)
  }
  override func textDidChange(_ textInput: UITextInput?) {
    super.textDidChange(textInput)
    target.objectWillChange.send()
  }
}
