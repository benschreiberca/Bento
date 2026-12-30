#!/bin/zsh
set -eu
cd "${0:A:h}"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
mkdir -p .build/power
swiftc -target "$(uname -m)-apple-macosx12.0" -parse-as-library -swift-version 5 -D SUITE_AGENT -D BENTOPOWER -D POWER_TESTS \
  AgentTransport.swift SuiteUI.swift Suite/Shared/*.swift Suite/BentoPower/*.swift \
  Suite/Tests/PowerSessionSmoke.swift -o .build/power/session-smoke
.build/power/session-smoke
