import Combine
import SwiftUI
import UIKit

typealias Local<T> = SwiftUI.State<T>

@MainActor class KeyTarget: ObservableObject {
  var before: String { "" }
  var after: String { "" }
  var selected: Bool { false }
  var words: [String] { [] }
  var needsGlobe: Bool { false }
  func nextKeyboard() {}
  func insert(_ text: String) {}
  func erase() {}
  func move(_ count: Int) {}
  func resize(_ height: CGFloat) {}
  func voice() {}
  func train() {}
  @Published var voiceLabel = "Dictate"
  @Published var recording = false
  @Published var hint = ""
  @Published var generation = 0
  @Published var settings = false
  @Published var compact = UserDefaults.standard.bool(forKey: "compact") {
    didSet { UserDefaults.standard.set(compact, forKey: "compact") }
  }
  @Published var tall = (UserDefaults.standard.object(forKey: "fullHeight") as? Double) ?? 254 {
    didSet { UserDefaults.standard.set(tall, forKey: "fullHeight") }
  }
  @Published var short = (UserDefaults.standard.object(forKey: "barHeight") as? Double) ?? 66 {
    didSet { UserDefaults.standard.set(short, forKey: "barHeight") }
  }
  func height(landscape: Bool) -> Double {
    if settings { return landscape ? 188 : 232 }
    return compact ? short : (landscape ? min(202, tall * 0.75) : tall)
  }
  func commit(_ text: String) {
    insert(Insertion(before: before, word: text, after: after).text)
    generation += 1
  }
}
struct BentoBoard: View {
  @ObservedObject var target: KeyTarget
  var landscape: Bool
  @AppStorage("gap") var gap: Double = 5
  @AppStorage("haptic") var haptic = true
  @AppStorage("whole") var whole = true
  @GestureState private var touching = false
  @Local private var trail = [Point]()
  @Local private var choices = [String]()
  @Local private var recent: Insertion?
  @Local private var shifted: Bool?
  @Local private var caps = false
  @Local private var symbols = 0
  @Local private var shiftTime = 0.0
  @Local private var spaceTime = 0.0
  @GestureState private var touchingSpace = false
  @Local private var track = 0
  @Local private var tracking = false
  @Local private var spaceStart: Date?
  @Local private var pressingDelete: Task<Void, Never>?
  @Local private var repeating = false
  @Local private var wordErased = false
  @Local private var layoutChanged = false
  var upper: Bool { caps || (shifted ?? Insertion.shouldShift(target.before)) }
  var rows: [String] {
    switch symbols {
    case 1: return ["1234567890", "-/:;()$&@", ".,?!'\"#"]
    case 2: return ["[]{}#%^*+=", "_\\|~<>€£¥", ".,?!'\"•"]
    default: return KeyGeometry.rows
    }
  }
  var height: CGFloat { target.height(landscape: landscape) }
  var body: some View {
    VStack(spacing: 0) {
      if target.settings {
        panel
      } else {
        strip.frame(height: target.compact ? height - 8 : (landscape ? 36 : 44))
        if !target.compact {
          letters
          bottom.frame(height: landscape ? 35 : min(52, max(39, height * 0.18)))
        }
      }
    }
    .padding(.horizontal, 5).padding(.vertical, 4)
    .frame(maxWidth: .infinity).frame(height: height)
    .background(Color(uiColor: .systemGray4).opacity(0.68))
    .buttonStyle(.plain)
    .environment(\.dynamicTypeSize, .medium)
    .onAppear {
      target.resize(height)
      forget()
    }
    .onChange(of: height) { _, h in
      target.resize(h)
      trail = []
      cancelRepeat()
    }
    .onChange(of: target.generation) { _, _ in
      forget()
      shifted = nil
    }
    .onDisappear { cancelRepeat() }
  }
  var strip: some View {
    HStack(spacing: 2) {
      if target.compact && target.needsGlobe { globe }
      icon(target.compact ? "keyboard" : "waveform", target.compact ? "Show keys" : "Voice only") {
        target.compact.toggle()
        forget()
      }
      if !choices.isEmpty && !target.compact && !target.recording {
        ForEach(choices, id: \.self) { word in
          Button {
            replace(word)
          } label: {
            Text(word).font(.system(size: 16, weight: .medium)).lineLimit(1).minimumScaleFactor(
              0.55
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
          }
        }
      } else {
        if target.hint.isEmpty {
          #if !KEYBOARD
            Button("Train") { target.train() }.font(.subheadline.weight(.medium)).disabled(
              target.recording
            )
            .frame(minWidth: 46, maxHeight: .infinity)
          #else
            if !target.compact {
              Text("BentoVoice").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            }
          #endif
          Spacer(minLength: 0)
        } else {
          Text(target.hint).font(.footnote).lineLimit(2).minimumScaleFactor(0.75).frame(
            maxWidth: .infinity)
        }
      }
      if target.compact { icon("delete.left", "Delete") { delete() } }
      if choices.isEmpty || target.compact {
        icon("slider.horizontal.3", "Keyboard settings") {
          forget()
          target.settings = true
        }
      }
      Button {
        forget()
        target.voice()
      } label: {
        HStack(spacing: 5) {
          Image(
            systemName: target.recording
              ? "stop.fill" : (target.voiceLabel == "Insert" ? "arrow.down.doc.fill" : "mic.fill"))
          if choices.isEmpty || target.compact {
            Text(target.voiceLabel).lineLimit(1).minimumScaleFactor(0.65)
          }
        }.font(.subheadline.bold()).foregroundStyle(.white).padding(.horizontal, 12)
          .frame(minWidth: 44, maxHeight: .infinity)
          .background(
            target.recording ? Color.red : Color(red: 0.02, green: 0.38, blue: 0.34), in: Capsule())
      }.padding(.vertical, 3).accessibilityLabel(target.voiceLabel)
    }
  }
  var panel: some View {
    VStack(spacing: 6) {
      HStack {
        Text("Keyboard").bold()
        Spacer()
        Button("Reset") {
          target.short = 66
          target.tall = 254
          gap = 5
          whole = true
          haptic = true
        }
        Button("Done") { target.settings = false }.bold().padding(.leading, 10)
      }
      Picker("Layout", selection: $target.compact) {
        Text("Swipe & type").tag(false)
        Text("Voice only").tag(true)
      }.pickerStyle(.segmented)
      HStack {
        Text("Height").frame(width: 65, alignment: .leading)
        Slider(
          value: target.compact ? $target.short : $target.tall,
          in: target.compact ? 56...128 : 212...340, step: 2
        )
        .accessibilityLabel("Height in points")
        Text("\(Int(target.compact ? target.short:target.tall)) pt").monospacedDigit().frame(
          width: 59)
      }
      if !target.compact {
        HStack {
          Text("Key gap").frame(width: 65, alignment: .leading)
          Slider(value: $gap, in: 2...9, step: 1).accessibilityLabel("Key spacing")
          Text("\(Int(gap)) pt").monospacedDigit().frame(width: 59)
        }
        HStack {
          Toggle("Haptics", isOn: $haptic)
          Spacer(minLength: 14)
          Toggle("Delete word", isOn: $whole)
        }
      } else {
        Text("Hides every letter row. Tap the keyboard icon to bring them back.").font(.footnote)
          .foregroundStyle(.secondary)
      }
    }.font(.subheadline).padding(.horizontal, 10).tint(.teal)
  }
  func icon(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: name).font(.system(size: 18, weight: .medium)).frame(width: 39).frame(
        maxHeight: .infinity
      ).contentShape(Rectangle())
    }.accessibilityLabel(label)
  }
  var globe: some View { icon("globe", "Next keyboard") { target.nextKeyboard() } }
  func keyBackground(_ primary: Bool = true) -> some View {
    RoundedRectangle(cornerRadius: 7).fill(
      Color(uiColor: primary ? .systemBackground : .systemGray3)
    )
    .shadow(color: .black.opacity(0.23), radius: 0, y: 1)
  }
  var bottom: some View {
    HStack(spacing: gap) {
      Button(symbols == 0 ? "123" : "ABC") {
        symbols = symbols == 0 ? 1 : 0
        forget()
      }
      .frame(width: 57).frame(maxHeight: .infinity).background(keyBackground(false))
      if target.needsGlobe { globe }
      Text(tracking ? "◀︎   ▶︎" : "space").frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(keyBackground())
        .contentShape(Rectangle()).gesture(
          DragGesture(minimumDistance: 0).updating($touchingSpace) { _, held, _ in held = true }
            .onChanged { v in
              if spaceStart == nil { spaceStart = v.time }
              let units = Int(v.translation.width / 10)
              if tracking || abs(v.translation.width) >= 12
                || v.time.timeIntervalSince(spaceStart!) >= 0.34
              {
                if !tracking {
                  pulse()
                  forget()
                }
                tracking = true
                if units != track {
                  target.move(units - track)
                  track = units
                }
              }
            }.onEnded { v in
              if !tracking && v.time.timeIntervalSince(spaceStart ?? v.time) < 0.38 { space() }
              tracking = false
              track = 0
              spaceStart = nil
            }
        ).onChange(of: touchingSpace) { _, active in
          if !active {
            tracking = false
            track = 0
            spaceStart = nil
          }
        }.accessibilityAddTraits(.isButton).accessibilityAction { space() }
      Button("return") { type("\n") }.frame(width: 81).frame(maxHeight: .infinity).background(
        keyBackground(false))
    }.font(.system(size: 16)).padding(.vertical, 3).padding(.horizontal, gap / 2)
  }
  var letters: some View {
    GeometryReader { box in
      let geo = KeyGeometry(width: box.size.width, height: box.size.height)
      let dx = geo.width / 10
      let dy = geo.height / 3
      let layout = rows
      let showUpper = upper
      ZStack(alignment: .topLeading) {
        ForEach(0..<3, id: \.self) { i in
          ForEach(0..<layout[i].count, id: \.self) { j in
            let key = String(Array(layout[i])[j])
            let label = showUpper ? key.uppercased() : key
            Text(label).font(.system(size: min(24, max(17, dy * 0.5))))
              .frame(width: max(1, dx - gap), height: max(1, dy - gap))
              .background(keyBackground()).position(geo.center(row: i, col: j))
              .accessibilityAddTraits(.isButton).accessibilityAction { type(label) }
          }
        }
        Group {
          if symbols != 0 {
            Text(symbols == 1 ? "#+=" : "123")
          } else {
            Image(systemName: caps ? "capslock.fill" : (showUpper ? "shift.fill" : "shift"))
          }
        }.frame(width: max(1, dx * 1.5 - gap), height: max(1, dy - gap))
          .background(keyBackground(showUpper && symbols == 0)).position(x: dx * 0.75, y: dy * 2.5)
          .accessibilityLabel("Shift").accessibilityAddTraits(.isButton).accessibilityAction {
            shift()
          }
        Image(systemName: "delete.left").frame(
          width: max(1, dx * 1.5 - gap), height: max(1, dy - gap)
        )
        .background(keyBackground(false)).position(x: dx * 9.25, y: dy * 2.5)
        .accessibilityLabel("Delete").accessibilityAddTraits(.isButton).accessibilityAction {
          delete()
        }
        Path { path in path.addLines(trail.suffix(44).map { CGPoint(x: $0.x * dx, y: $0.y * dy) }) }
          .stroke(
            .teal.opacity(0.85), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
          ).allowsHitTesting(false)
      }.frame(width: geo.width, height: geo.height).contentShape(Rectangle())
        .gesture(
          DragGesture(minimumDistance: 0).updating($touching) { _, held, _ in held = true }
            .onChanged { value in
              if layoutChanged { return }
              if trail.isEmpty {
                let start = geo.normalize(
                  value.startLocation, at: value.time.timeIntervalSinceReferenceDate)
                trail.append(start)
                if KeyGeometry.key(start) == .delete { beginRepeat() }
              }
              let p = geo.normalize(value.location, at: value.time.timeIntervalSinceReferenceDate)
              if let a = trail.first, KeyGeometry.key(a) == .delete, a.x - p.x > 1.1, !repeating,
                !wordErased
              {
                cancelRepeat()
                wordErased = true
                deleteWord()
              }
              if trail.count < 768 { trail.append(p) }
            }.onEnded { value in
              guard !layoutChanged, !trail.isEmpty else { return }
              let p = geo.normalize(value.location, at: value.time.timeIntervalSinceReferenceDate)
              let path = trail + [p]
              trail = []
              finish(path)
            }
        ).onChange(of: box.size) { _, _ in
          layoutChanged = touching
          trail = []
          cancelRepeat()
        }.onChange(of: touching) { _, active in
          if !active {
            cancelRepeat()
            trail = []
            wordErased = false
            repeating = false
            layoutChanged = false
          }
        }
    }
  }
  func finish(_ path: [Point]) {
    defer {
      cancelRepeat()
      wordErased = false
      repeating = false
    }
    guard let first = path.first, let last = path.last, path.count > 1 else { return }
    switch KeyGeometry.key(first, rows: rows) {
    case .delete: if !wordErased && !repeating { delete() }
    case .shift:
      if case .letter(let c) = KeyGeometry.key(last, rows: rows) {
        type(c.uppercased())
      } else {
        shift()
      }
    case .letter(let key):
      if symbols == 0 && KeyGeometry.isSwipe(path) {
        let before = target.before
        let prior = before.split(whereSeparator: { !$0.isLetter }).last.map(String.init) ?? ""
        let uppercase = upper
        let results = Lexicon.bundled.lookup(path, custom: target.words, prior: prior).map {
          caps ? $0.uppercased() : (uppercase ? $0.prefix(1).uppercased() + $0.dropFirst() : $0)
        }
        if let word = results.first {
          let insertion = Insertion(before: before, word: word, after: target.after)
          recent = insertion
          choices = results
          target.insert(insertion.text)
          shifted = nil
          pulse()
          return
        }
      }
      type(upper ? key.uppercased() : key)
    }
  }
  func pulse() {
    if haptic { UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.5) }
  }
  func forget() {
    recent = nil
    choices = []
  }
  func type(_ key: String) {
    if let r = recent, key.first?.isLetter == true,
      r.matches(target.before, target.after, selection: target.selected)
    {
      target.insert(" ")
    }
    forget()
    pulse()
    target.insert(key)
    shifted = nil
    if key == " " || key == "'" || key == "\n" { symbols = 0 }
  }
  func space() {
    let now = Date.timeIntervalSinceReferenceDate
    let before = target.before
    if now - spaceTime < 0.35 && before.hasSuffix(" ") && before.dropLast().last?.isLetter == true
      && !target.selected
    {
      target.erase()
      type(". ")
      spaceTime = 0
    } else {
      type(" ")
      spaceTime = now
    }
  }
  func shift() {
    if symbols != 0 {
      symbols = symbols == 1 ? 2 : 1
      return
    }
    let now = Date.timeIntervalSinceReferenceDate
    if now - shiftTime < 0.33 {
      caps = true
      shifted = true
      shiftTime = 0
    } else {
      shifted = !upper
      caps = false
      shiftTime = now
    }
    forget()
    pulse()
  }
  func replace(_ word: String) {
    guard let old = recent, old.matches(target.before, target.after, selection: target.selected)
    else {
      forget()
      return
    }
    for _ in old.text { target.erase() }
    let new = Insertion(before: target.before, word: word, after: target.after)
    target.insert(new.text)
    recent = new
    pulse()
  }
  func delete() {
    if whole, let old = recent, old.matches(target.before, target.after, selection: target.selected)
    {
      for _ in old.text { target.erase() }
    } else {
      target.erase()
    }
    forget()
    shifted = nil
    pulse()
  }
  func deleteWord() {
    let n = target.selected ? 1 : Insertion.wordDeletion(target.before)
    for _ in 0..<n { target.erase() }
    forget()
    shifted = nil
    pulse()
  }
  func beginRepeat() {
    cancelRepeat()
    repeating = false
    wordErased = false
    pressingDelete = Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(430))
      while !Task.isCancelled && touching && !trail.isEmpty {
        repeating = true
        delete()
        try? await Task.sleep(for: .milliseconds(92))
      }
    }
  }
  func cancelRepeat() {
    pressingDelete?.cancel()
    pressingDelete = nil
  }
}
