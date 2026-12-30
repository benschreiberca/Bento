import Darwin
import Foundation

/// An in-progress browser item. No access to browser history or file contents.
struct PartialDownload: Identifiable, Equatable {
  let url: URL
  let modified: Date
  let device: dev_t
  let inode: ino_t
  var id: URL { url }
  var name: String { url.deletingPathExtension().lastPathComponent }
  static func metadata(_ url: URL) -> stat? {
    var info = stat()
    guard lstat(url.path, &info) == 0 else { return nil }
    return info
  }
  init?(_ url: URL) {
    let ext = url.pathExtension.lowercased()
    guard url.isFileURL, ["crdownload", "download", "part"].contains(ext),
      let info = Self.metadata(url)
    else { return nil }
    let type = info.st_mode & S_IFMT
    guard type == S_IFREG || (type == S_IFDIR && ext == "download") else { return nil }
    self.url = url
    modified = Date(timeIntervalSince1970: TimeInterval(info.st_mtimespec.tv_sec))
    device = info.st_dev
    inode = info.st_ino
  }
  static func list(in folder: URL) throws -> [Self] {
    try FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: [],
      options: [.skipsHiddenFiles]
    ).compactMap(Self.init).sorted {
      $0.modified == $1.modified ? $0.name < $1.name : $0.modified > $1.modified
    }
  }
  func matches(_ path: URL) -> Bool {
    guard let info = Self.metadata(path) else { return false }
    return device == info.st_dev && inode == info.st_ino
  }
  var endMessage: String {
    if matches(url.deletingPathExtension()) {
      return "\(name) finished downloading. Your Mac can sleep again."
    }
    return
      "Stopped watching \(name). BentoPower couldn’t confirm whether it finished or was cancelled."
  }
}
