import Foundation

struct VoiceProfile: Codable, Equatable {
  var version = 1
  var spellings: [String: String] = [:]
  var weights: [String: Double] = [:]
  static let hours = [
    "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven",
    "twelve",
  ]
  static let timePattern: NSRegularExpression = {
    let n = hours.dropFirst().joined(separator: "|")
    return try! NSRegularExpression(
      pattern: "\\b(\(n)) to (\\1) (fifteen|thirty|forty five)\\b", options: .caseInsensitive)
  }()
  func render(_ text: String) -> String {
    var out = text
    if !spellings.isEmpty {
      let words = try! NSRegularExpression(pattern: "[\\p{L}\\p{N}’'-]+")
      let source = text as NSString
      let matches = words.matches(in: text, range: NSRange(location: 0, length: source.length))
      for item in matches.reversed() {
        if let replacement = spellings[source.substring(with: item.range).lowercased()] {
          out = (out as NSString).replacingCharacters(in: item.range, with: replacement)
        }
      }
    }
    let source = out as NSString
    let matches = Self.timePattern.matches(
      in: out, range: NSRange(location: 0, length: source.length))
    for m in matches.reversed() {
      let prefix = source.substring(to: m.range.location).lowercased()
      guard !["score ", "ratio ", "pages ", "odds "].contains(where: prefix.hasSuffix) else {
        continue
      }
      let features = [
        "time.range", "time.sameHour",
        "minute." + source.substring(with: m.range(at: 3)).lowercased(),
      ]
      guard score(features) > 0,
        let h = Self.hours.firstIndex(of: source.substring(with: m.range(at: 1)).lowercased())
      else { continue }
      let minute = ["fifteen": "15", "thirty": "30", "forty five": "45"][
        source.substring(with: m.range(at: 3)).lowercased()]!
      out = (out as NSString).replacingCharacters(in: m.range, with: "\(h):00–\(h):\(minute)")
    }
    return out
  }
  func score(_ features: [String]) -> Double {
    features.reduce(-0.6) { $0 + (weights[$1] ?? 0) }
  }
  mutating func teachTimes() {
    let features = ["time.range", "time.sameHour"]
    let delta = 0.8 / (1 + exp(score(features)))
    for f in features { weights[f] = min(3, (weights[f] ?? 0) + delta) }
  }
  mutating func teach(_ heard: String, _ replacement: String) throws {
    let key = heard.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let value = replacement.trimmingCharacters(in: .whitespacesAndNewlines)
    guard Self.valid(key, value), spellings.count < 256 || spellings[key] != nil else {
      throw VoiceIssue.spelling
    }
    spellings[key] = value
  }
  static func valid(_ key: String, _ value: String) -> Bool {
    !key.isEmpty && key.count <= 50
      && key.allSatisfy { $0.isLetter || $0.isNumber || "’'-".contains($0) }
      && !value.isEmpty && value.count <= 60 && !value.contains(where: \.isNewline)
  }
  static func decode(_ data: Data) throws -> Self {
    guard data.count <= 100000 else { throw VoiceIssue.invalid }
    let profile = try JSONDecoder().decode(Self.self, from: data)
    guard profile.version == 1, profile.spellings.count <= 256,
      profile.spellings.allSatisfy({ valid($0.key, $0.value) }),
      profile.weights.allSatisfy({
        ["time.range", "time.sameHour"].contains($0.key) && (0...3).contains($0.value)
      })
    else { throw VoiceIssue.invalid }
    return profile
  }
}

enum VoiceIssue: LocalizedError {
  case invalid, spelling, changed, tooLong
  var errorDescription: String? {
    switch self {
    case .invalid: return "This isn't a supported BentoVoice profile."
    case .spelling: return "Use a single word for the original and a short replacement."
    case .changed: return "The last dictation changed. Reopen Train to review it."
    case .tooLong: return "The draft is empty or longer than 8,000 characters."
    }
  }
}

struct LastItem: Equatable, Codable {
  var id = UUID()
  var revision = 0
  var date = Date()
  var source: String
  var text: String
}
struct LocalState: Codable, Equatable {
  var profile = VoiceProfile()
  var previous: VoiceProfile?
  var last: LastItem?
  mutating func finish(_ text: String) throws {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty && trimmed.count <= 8000 else { throw VoiceIssue.tooLong }
    last = LastItem(source: trimmed, text: profile.render(trimmed))
  }
  mutating func approve(_ next: VoiceProfile, pinned: LastItem?) throws {
    guard last == pinned else { throw VoiceIssue.changed }
    previous = profile
    profile = next
    if let old = last {
      last?.text = next.render(old.source)
      last?.revision += 1
    }
  }
  mutating func undo() {
    guard let p = previous else { return }
    profile = p
    previous = nil
    if let old = last {
      last?.text = profile.render(old.source)
      last?.revision += 1
    }
  }
  static func read(from file: URL) throws -> LocalState {
    guard FileManager.default.fileExists(atPath: file.path) else { return .init() }
    return try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
  }
  func save(to file: URL) throws {
    var dir = file.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    #if os(iOS)
      var attrs = URLResourceValues()
      attrs.isExcludedFromBackup = true
      try dir.setResourceValues(attrs)
      let options: Data.WritingOptions = [.atomic, .completeFileProtection]
    #else
      let options: Data.WritingOptions = [.atomic]
    #endif
    try JSONEncoder().encode(self).write(to: file, options: options)
  }
}
