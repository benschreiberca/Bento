import Foundation
import SQLite3

/// Each edit commits immediately, including while the history window is closed.
final class ClipStore {
  private let db: OpaquePointer
  // SQLite must copy Swift buffers before their temporary pointers become invalid.
  private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
  private struct StorageError: Error {}

  static var directory: URL {
    URL.applicationSupportDirectory.appending(
      path: "BentoClip/History", directoryHint: .isDirectory)
  }

  init(directory: URL) throws {
    let files = FileManager.default
    try files.createDirectory(
      at: directory, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    let path = directory.appending(path: "clips.sqlite").path
    var handle: OpaquePointer?
    let result = sqlite3_open_v2(
      path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOFOLLOW, nil)
    guard result == SQLITE_OK, let handle else {
      sqlite3_close(handle)
      throw StorageError()
    }
    db = handle
    try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
    sqlite3_busy_timeout(db, 250)
    guard
      sqlite3_exec(
        db,
        """
        PRAGMA secure_delete = ON;
        CREATE TABLE IF NOT EXISTS clips (
          sequence INTEGER PRIMARY KEY AUTOINCREMENT,
          id TEXT UNIQUE NOT NULL,
          body BLOB UNIQUE NOT NULL,
          copied REAL NOT NULL,
          pinned INTEGER NOT NULL DEFAULT 0
        );
        CREATE INDEX IF NOT EXISTS pins ON clips(sequence) WHERE pinned = 1;
        """, nil, nil, nil) == SQLITE_OK
    else { throw StorageError() }
  }

  deinit { sqlite3_close(db) }

  private func statement<T>(_ sql: String, _ run: (OpaquePointer) throws -> T) throws -> T {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement
    else { throw StorageError() }
    defer { sqlite3_finalize(statement) }
    return try run(statement)
  }

  private func bind(_ id: UUID, to statement: OpaquePointer) throws {
    guard sqlite3_bind_text(statement, 1, id.uuidString, -1, transient) == SQLITE_OK
    else { throw StorageError() }
  }

  func save(_ text: String, at date: Date) throws {
    // A byte-identical copy moves to the front without replacing its pin or identity.
    try statement(
      """
      INSERT INTO clips(id, body, copied) VALUES (?, ?, ?)
      ON CONFLICT(body) DO UPDATE SET sequence = excluded.sequence, copied = excluded.copied
      """
    ) { stmt in
      try bind(UUID(), to: stmt)
      try Data(text.utf8).withUnsafeBytes { bytes in
        guard
          sqlite3_bind_blob(stmt, 2, bytes.baseAddress, Int32(bytes.count), transient) == SQLITE_OK,
          sqlite3_bind_double(stmt, 3, date.timeIntervalSince1970) == SQLITE_OK,
          sqlite3_step(stmt) == SQLITE_DONE
        else { throw StorageError() }
      }
    }
  }

  func togglePin(_ id: UUID) throws {
    try edit("UPDATE clips SET pinned = NOT pinned WHERE id = ?", id)
  }
  func remove(_ id: UUID) throws { try edit("DELETE FROM clips WHERE id = ?", id) }
  func clear() throws { try edit("DELETE FROM clips") }

  private func edit(_ sql: String, _ id: UUID? = nil) throws {
    try statement(sql) { stmt in
      if let id { try bind(id, to: stmt) }
      guard sqlite3_step(stmt) == SQLITE_DONE else { throw StorageError() }
    }
  }

  func count() throws -> Int {
    try statement("SELECT COUNT(*) FROM clips") { stmt in
      guard sqlite3_step(stmt) == SQLITE_ROW else { throw StorageError() }
      return Int(sqlite3_column_int64(stmt, 0))
    }
  }

  func fetch(query: String = "", pinsOnly: Bool = false, limit: Int, id: UUID? = nil) throws
    -> [Clip]
  {
    let filter = id != nil ? "WHERE id = ?" : (pinsOnly ? "WHERE pinned = 1" : "")
    return try statement(
      "SELECT id, body, copied, pinned FROM clips \(filter) ORDER BY sequence DESC"
    ) { stmt in
      if let id { try bind(id, to: stmt) }
      var clips: [Clip] = []
      while clips.count < limit {
        let result = sqlite3_step(stmt)
        if result == SQLITE_DONE { break }
        guard result == SQLITE_ROW, let key = sqlite3_column_text(stmt, 0),
          let id = UUID(uuidString: String(cString: key)), let ptr = sqlite3_column_blob(stmt, 1)
        else { throw StorageError() }
        let bytes = UnsafeRawBufferPointer(start: ptr, count: Int(sqlite3_column_bytes(stmt, 1)))
        let text = String(decoding: bytes, as: UTF8.self)
        guard query.isEmpty || text.localizedStandardContains(query) else { continue }
        let date = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 2))
        clips.append(Clip(id: id, text: text, date: date, pinned: sqlite3_column_int(stmt, 3) != 0))
      }
      return clips
    }
  }
}
