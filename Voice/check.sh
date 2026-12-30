#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# Let SwiftPM select the XCTest runner and runtime search paths instead of linking
# a standalone XCTest executable to one particular Xcode installation layout.
if [[ -z "${DEVELOPER_DIR:-}" ]]; then
  selected=$(xcode-select -p)
  if [[ "$selected" == */CommandLineTools && -d /Applications/Xcode.app/Contents/Developer ]]; then
    selected=/Applications/Xcode.app/Contents/Developer
  fi
  export DEVELOPER_DIR="$selected"
fi
B=$(mktemp -d "${TMPDIR:-/tmp}/BentoVoiceTests.XXXXXX")
trap 'rm -rf "$B"' EXIT
xcrun swift test -c debug --package-path VoiceCore --scratch-path "$B"
