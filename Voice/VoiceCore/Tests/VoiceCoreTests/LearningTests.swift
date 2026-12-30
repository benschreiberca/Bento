import XCTest

@testable import VoiceCore

final class LearningTests: XCTestCase {
  func testTraining() throws {
    var store = LocalState()
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      .appendingPathComponent("one")
    defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    let sent = "I'm free from nine to nine thirty."
    try store.finish(sent)
    try store.save(to: file)
    store = try LocalState.read(from: file)
    let pinned = store.last
    var profile = store.profile
    profile.teachTimes()
    try store.approve(profile, pinned: pinned)
    XCTAssertEqual(store.last?.text, "I'm free from 9:00–9:30.")
    XCTAssertEqual(pinned?.text, sent)
    let data = try JSONEncoder().encode(profile)
    XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("free"))
    let clone = try VoiceProfile.decode(data)
    XCTAssertEqual(clone.render("ten to ten thirty"), "10:00–10:30")
    XCTAssertEqual(clone.render("score nine to nine thirty"), "score nine to nine thirty")
    XCTAssertThrowsError(try store.approve(profile, pinned: pinned))
    store.undo()
    XCTAssertEqual(store.last?.text, sent)
    try store.finish("A new phrase")
    XCTAssertThrowsError(try store.approve(profile, pinned: pinned))
    XCTAssertThrowsError(try store.finish(""))
    XCTAssertEqual(store.last?.text, "A new phrase")
    store.last = nil
    try store.save(to: file)
    XCTAssertNil(try LocalState.read(from: file).last)
  }
  func testNames() throws {
    var p = VoiceProfile()
    try p.teach("tess", "Tess")
    XCTAssertEqual(p.render("tess, tessellate"), "Tess, tessellate")
    XCTAssertThrowsError(try p.teach("two words", "X"))
    p.version = 999
    XCTAssertThrowsError(try VoiceProfile.decode(JSONEncoder().encode(p)))
  }
}
