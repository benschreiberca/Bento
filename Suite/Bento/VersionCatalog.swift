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
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    let request = URLRequest(
      url: source, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse, http.statusCode == 200,
      http.url?.host == source.host
    else { throw URLError(.badServerResponse) }
    _ = try decode(data)
    return data
  }
}
