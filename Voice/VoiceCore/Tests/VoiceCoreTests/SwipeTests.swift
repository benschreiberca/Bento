import XCTest

@testable import VoiceCore

final class SwipeTests: XCTestCase {
  let index = Lexicon(
    directory: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent())
  func testTraces() {
    XCTAssertGreaterThan(index.buckets.count, 400)
    let cases =
      "hello world swipe keyboard tomorrow coffee thanks typing morning great Friday tonight phone quick later yes love lunch message friend family dog coming okay work see you outside doing name home apple around schedule plan meet amazing pizza want homework perfect weekend calendar Toronto reading meetings balloon Friday lunch testing breakfast please book really doctor start address beautiful school"
      .split(separator: " ").map(String.init)
    var first = 0
    var three = 0
    let start = Date()
    for (n, w) in cases.enumerated() {
      let t = Swipe.trace(w)
      var path = [Point]()
      for i in t.indices {
        let a = t[max(0, i - 1)]
        let b = t[min(t.count - 1, i + 1)]
        let phase = Double(i * 11 + n * 7)
        let x = t[i].x * 0.84 + (a.x + b.x) * 0.08 + sin(phase) * 0.21
        let y = t[i].y * 0.84 + (a.y + b.y) * 0.08 + cos(phase) * 0.19
        path.append(Point(x: x, y: y, time: Double(i) * 0.05))
      }
      let results = index.lookup(path).map { $0.lowercased() }
      if results.first == w.lowercased() { first += 1 }
      if results.contains(w.lowercased()) {
        three += 1
      } else {
        print("Outside top three", w, results)
      }
    }
    print(
      "Synthetic paths", cases.count, "top one", first, "top three", three, "mean ms",
      Date().timeIntervalSince(start) * 1000 / Double(cases.count))
    XCTAssertGreaterThanOrEqual(first * 100 / cases.count, 80)
    XCTAssertGreaterThanOrEqual(three * 100 / cases.count, 90)
    XCTAssertEqual(index.lookup(Swipe.trace("Cazora"), custom: ["Cazora"]).first, "Cazora")
    XCTAssertEqual(index.lookup([]), [])
  }
  func testHeightsAndRotation() {
    for width in [320.0, 375, 390, 430, 852] {
      for height in [84.0, 118, 200, 246] {
        let g = KeyGeometry(width: width, height: height)
        for (r, row) in KeyGeometry.rows.enumerated() {
          for (c, key) in row.enumerated() {
            XCTAssertEqual(
              KeyGeometry.key(g.normalize(g.center(row: r, col: c))), .letter(String(key)))
          }
        }
        let normalized = Swipe.trace("hello").map {
          g.normalize(CGPoint(x: $0.x * width / 10, y: $0.y * height / 3))
        }
        XCTAssertEqual(index.lookup(normalized).first, "hello")
      }
    }
  }
  func testInteraction() {
    XCTAssertFalse(KeyGeometry.isSwipe([Point(x: 1, y: 1), Point(x: 1.3, y: 1.1)]))
    XCTAssertTrue(KeyGeometry.isSwipe(Swipe.trace("we")))
    let word = Insertion(before: "Hello", word: "world", after: "!")
    XCTAssertEqual(word.text, " world")
    XCTAssertTrue(word.matches("Hello world", "!", selection: false))
    XCTAssertFalse(word.matches("Other world", "!", selection: false))
    XCTAssertFalse(word.matches("Hello world", "?", selection: false))
    XCTAssertFalse(word.matches("Hello world", "!", selection: true))
    XCTAssertEqual(Insertion(before: "Hello ", word: "world").text, "world")
    XCTAssertEqual(Insertion(before: "Hi", word: ".").text, ".")
    XCTAssertEqual(Insertion.wordDeletion("hi there  "), 7)
    XCTAssertFalse(
      Insertion(before: "hello", word: "world").matches("hello world", " more", selection: false))
    XCTAssertTrue(Insertion.shouldShift("Okay. "))
    XCTAssertFalse(Insertion.shouldShift("Okay "))
  }
}
