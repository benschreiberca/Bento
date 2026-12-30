// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "VoiceCore", platforms: [.iOS("18.0"), .macOS(.v13)],
  products: [.library(name: "VoiceCore", targets: ["VoiceCore"])],
  targets: [
    .target(name: "VoiceCore"), .testTarget(name: "VoiceCoreTests", dependencies: ["VoiceCore"]),
  ])
