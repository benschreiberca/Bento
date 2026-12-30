#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export SDKROOT="$DEVELOPER_DIR/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
export PATH="$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin:$PATH"
F="$DEVELOPER_DIR/Platforms/MacOSX.platform/Developer/Library/Frameworks"
U="$DEVELOPER_DIR/Platforms/MacOSX.platform/Developer/usr/lib"
B=$(mktemp -d "${TMPDIR:-/tmp}/BentoTests.XXXXXX")
trap 'rm -rf "$B"' EXIT
mkdir -p "$B"
swiftc -O -enable-testing -emit-library -emit-module -module-name VoiceCore VoiceCore/Sources/VoiceCore/*.swift -o "$B/libVoiceCore.dylib" -emit-module-path "$B/VoiceCore.swiftmodule"
cat > "$B/main.swift" <<'SWIFT'
import XCTest
let suite = XCTestSuite.default
suite.run()
guard let run = suite.testRun,run.totalFailureCount == 0,run.executionCount > 0 else {exit(1)}
print("Passed",run.executionCount)
SWIFT
swiftc -O -F "$F" -I "$U" -L "$U" -Xlinker -rpath -Xlinker "$U" -Xlinker -rpath -Xlinker "$F" -I "$B" -L "$B" -lVoiceCore "$PWD"/VoiceCore/Tests/VoiceCoreTests/*.swift "$B/main.swift" -o "$B/Test"
"$B/Test"
