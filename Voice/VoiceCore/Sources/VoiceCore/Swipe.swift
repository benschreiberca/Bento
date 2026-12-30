import Foundation

struct Point: Equatable {
  var x: Double, y: Double
  var time: Double = 0
  func d(_ other: Self) -> Double { hypot(x - other.x, y - other.y) }
}

struct KeyGeometry {
  static let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
  static let offsets = [0.5, 1.0, 2.0]
  let width: Double, height: Double
  func normalize(_ point: CGPoint, at time: Double = 0) -> Point {
    Point(x: point.x * 10 / max(width, 1), y: point.y * 3 / max(height, 1), time: time)
  }
  func center(row: Int, col: Int) -> CGPoint {
    CGPoint(x: (Double(col) + Self.offsets[row]) * width / 10, y: (Double(row) + 0.5) * height / 3)
  }
  enum Key: Equatable {
    case shift, delete
    case letter(String)
  }
  static func key(_ p: Point, rows: [String] = rows) -> Key {
    let row = min(2, max(0, Int(p.y)))
    if row == 2 && p.x < 1.5 { return .shift }
    if row == 2 && p.x >= 8.5 { return .delete }
    let letters = Array(rows[row])
    let col = min(letters.count - 1, max(0, Int(p.x - offsets[row] + 0.5)))
    return .letter(String(letters[col]))
  }
  static func isSwipe(_ path: [Point]) -> Bool {
    guard let start = path.first, path.count > 1 else { return false }
    return path.contains { $0.d(start) > 0.76 }
  }
}

// Arc-length sampling ignores the touch sampling rate. Repeated letters can be
// traversed without lifting or drawing a loop. Dwell is an optional extra signal.
enum Swipe {
  static let keys: [Character: Point] = {
    var result: [Character: Point] = [:]
    for (r, row) in KeyGeometry.rows.enumerated() {
      for (c, letter) in row.enumerated() {
        result[letter] = Point(x: Double(c) + KeyGeometry.offsets[r], y: Double(r) + 0.5)
      }
    }
    return result
  }()
  static func trace(_ word: String) -> [Point] { word.lowercased().compactMap { keys[$0] } }
  private static func sample(_ path: [Point]) -> ([Point], Double) {
    guard path.count > 1 else { return (path, 0) }
    var lengths = [0.0]
    for i in 1..<path.count { lengths.append(lengths[i - 1] + path[i].d(path[i - 1])) }
    let total = lengths.last!
    var result = [Point]()
    var j = 1
    result.reserveCapacity(24)
    for i in 0..<24 {
      let t = total * Double(i) / 23
      while j < path.count - 1 && lengths[j] < t { j += 1 }
      let a = path[j - 1]
      let b = path[j]
      let f = (t - lengths[j - 1]) / max(0.0001, lengths[j] - lengths[j - 1])
      result.append(Point(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f))
    }
    return (result, total)
  }
  static let pairs: Set<String> = [
    "thank you", "see you", "love you", "good morning", "good night", "on my", "my way", "to the",
    "at home", "i am", "i will", "how are", "are you", "see ya", "can you", "talk later",
    "right now", "hello world", "see tomorrow", "meet me", "sounds good",
  ]
  static func rank(
    _ path: [Point], common: [String], buckets: [Substring], custom: [String], prior: String
  ) -> [String] {
    guard path.count > 1 else { return [] }
    let (samples, length) = sample(path)
    guard length > 0.6 else { return [] }
    var dwell = [Point]()
    var anchor = path[0]
    for p in path {
      if p.d(anchor) > 0.30 {
        anchor = p
      } else if p.time - anchor.time > 0.085 {
        dwell.append(anchor)
        anchor = p
      }
    }
    var scores = [String: (Double, String)]()
    func consider(_ word: String, bias: Double) {
      let lower = word.lowercased()
      guard lower.count <= 25, let first = lower.first, let last = lower.last,
        let start = keys[first], let end = keys[last]
      else { return }
      let ends = path[0].d(start) + path.last!.d(end)
      guard ends < 2.05 else { return }
      let ideal = lower.compactMap { keys[$0] }
      guard ideal.count > 1 else { return }
      let (target, size) = sample(ideal)
      guard size > 0, size < length * 2.8 + 2, size > length * 0.3 - 1 else { return }
      var error = 0.0
      var direction = 0.0
      for i in samples.indices {
        error += samples[i].d(target[i])
        if i >= 3 {
          let a = samples[i - 3]
          let b = samples[i]
          let c = target[i - 3]
          let d = target[i]
          let dot = (b.x - a.x) * (d.x - c.x) + (b.y - a.y) * (d.y - c.y)
          direction += 1 - min(1, dot / max(0.001, a.d(b) * c.d(d)))
        }
      }
      var score =
        error / 24 + 0.26 * ends + 0.27 * abs(log((size + 1) / (length + 1))) + direction * 0.009
        - bias
      if pairs.contains(prior + " " + lower) { score -= 0.14 }
      for hold in dwell.prefix(3) {
        if zip(ideal, ideal.dropFirst()).contains(where: { $0 == $1 && $0.d(hold) < 0.45 }) {
          score -= 0.075
        }
      }
      if score < (scores[lower]?.0 ?? 1.38) { scores[lower] = (score, word) }
    }
    for word in custom.prefix(256) { consider(word, bias: 0.31) }
    for (rank, word) in common.enumerated() { consider(word, bias: rank < 200 ? 0.23 : 0.19) }
    for bucket in buckets {
      for word in bucket.split(separator: " ") { consider(String(word), bias: 0) }
    }
    return scores.values.sorted { $0.0 == $1.0 ? $0.1 < $1.1 : $0.0 < $1.0 }.prefix(3).map(\.1)
  }
}
struct Lexicon {
  static let bundled = Lexicon(directory: Bundle.main.resourceURL ?? URL(fileURLWithPath: "."))
  let common: [String]
  let buckets: [(Point, Point, Substring)]
  init(directory: URL) {
    func read(_ name: String) -> String {
      (try? String(contentsOf: directory.appendingPathComponent(name + ".txt"), encoding: .utf8))
        ?? ""
    }
    var seen = Set<String>()
    common = read("common").split(whereSeparator: \.isWhitespace).map(String.init).filter {
      seen.insert($0.lowercased()).inserted
    }
    buckets = read("Lexicon").split(separator: "\n").compactMap { line in
      guard let a = line.first, let b = line.dropFirst().first, let start = Swipe.keys[a],
        let end = Swipe.keys[b]
      else { return nil }
      return (start, end, line.dropFirst(3))
    }
  }
  func lookup(_ path: [Point], custom: [String] = [], prior: String = "") -> [String] {
    guard let first = path.first, let last = path.last else { return [] }
    let selected = buckets.compactMap { first.d($0.0) + last.d($0.1) < 1.62 ? $0.2 : nil }
    return Swipe.rank(
      path, common: common, buckets: selected, custom: custom, prior: prior.lowercased())
  }
}

struct Insertion: Equatable {
  var prefix: String
  var text: String
  var after: String
  init(before: String, word: String, after: String = "") {
    prefix = String(before.suffix(12))
    self.after = String(after.prefix(12))
    let separator =
      before.last.map { $0.isLetter || $0.isNumber || ".,!?;:)]}”".contains($0) } ?? false
    let punctuation = word.first.map { ".,!?;:)]}’'".contains($0) || $0.isWhitespace } ?? false
    text = (separator && !punctuation ? " " : "") + word
  }
  func matches(_ before: String, _ following: String, selection: Bool) -> Bool {
    !selection && before.hasSuffix(prefix + text) && String(following.prefix(12)) == after
  }
  static func shouldShift(_ before: String) -> Bool {
    if before.isEmpty || before.last == "\n" { return true }
    return before.last(where: { !$0.isWhitespace }).map { "!?.".contains($0) } ?? true
  }
  static func wordDeletion(_ before: String) -> Int {
    let part = before.reversed().prefix(while: { $0 != "\n" })
    let spaces = part.prefix(while: \.isWhitespace).count
    let word = part.dropFirst(spaces).prefix(while: { !$0.isWhitespace })
    return min(64, spaces + word.count)
  }
}
