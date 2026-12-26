import Foundation

enum VersionStatus: Equatable {
  case unknown, current, newer
  case update(String)
}

struct VersionCatalog {
  let apps: [String: String]
  static let source = URL(
    string:
      "https://raw.githubusercontent.com/benschreiberca/Bento/feature/bento-power/BentoVersions.json"
  )!
  static let guide = URL(
    string: "https://github.com/benschreiberca/Bento/blob/feature/bento-power/docs/BentoHome.md")!

  // Only accept numeric, non-negative release versions. Never accept launch paths or commands.
  private static func parts(_ input: String) -> [Int]? {
    let tokens = input.split(separator: ".", omittingEmptySubsequences: false)
    guard (2...3).contains(tokens.count),
      tokens.allSatisfy({
        !$0.isEmpty && $0.count <= 9 && $0.allSatisfy { $0.isASCII && $0.isNumber }
      })
    else { return nil }
    let values = tokens.compactMap { Int($0) }
    return values.count == 2 ? values + [0] : values
  }
  static func decode(_ data: Data) throws -> VersionCatalog {
    guard data.count <= 16384 else { throw URLError(.dataLengthExceedsMaximum) }
    let apps = try JSONDecoder().decode([String: String].self, from: data)
    let required = ["Bento"] + BentoItem.allCases.map(\.rawValue)
    guard required.allSatisfy({ apps[$0].flatMap(parts) != nil }) else {
      throw URLError(.cannotParseResponse)
    }
    return VersionCatalog(apps: apps)
  }
  func status(_ name: String, installed: String?) -> VersionStatus {
    guard let current = installed.flatMap(Self.parts), let target = apps[name],
      let latest = Self.parts(target)
    else { return .unknown }
    if current == latest { return .current }
    return current.lexicographicallyPrecedes(latest) ? .update(target) : .newer
  }
  static func fetch() async throws -> Data {
    do { return try await fetchDirect() } catch let error as URLError
      where [.timedOut, .networkConnectionLost, .cannotConnectToHost].contains(error.code)
    {
      return try await Task.detached(priority: .utility) {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        // No shell, curlrc, redirects, credentials, installed app information or arbitrary URLs.
        task.arguments = [
          "--disable", "--proto", "=https", "--silent", "--fail",
          "--connect-timeout", "4", "--max-time", "8", "--max-filesize", "16384",
          source.absoluteString,
        ]
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        task.standardInput = FileHandle.nullDevice
        try task.run()
        var payload = Data()
        while payload.count < 16385,
          let chunk = try pipe.fileHandleForReading.read(upToCount: 16385 - payload.count),
          !chunk.isEmpty
        {
          payload.append(chunk)
        }
        if payload.count > 16384 {
          if task.isRunning { task.terminate() }
          throw URLError(.dataLengthExceedsMaximum)
        }
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { throw URLError(.badServerResponse) }
        _ = try decode(payload)
        return payload
      }.value
    }
  }

  private static func fetchDirect() async throws -> Data {
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    let request = URLRequest(
      url: source, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse, http.statusCode == 200,
      http.url?.host == source.host
    else { throw URLError(.badServerResponse) }
    _ = try decode(data)
    return data
  }
}
