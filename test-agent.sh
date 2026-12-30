#!/bin/zsh
set -eu
cd "${0:A:h}"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
mkdir -p .build
swiftc -parse-as-library -D BRIDGE -D TESTING AgentTransport.swift -o .build/mcp-test
python3 test_mcp.py
swiftc -swift-version 5 -parse-as-library -D INTEGRATION BentoClean.swift ScanCore.swift SuiteUI.swift AgentTransport.swift Suite/Shared/LauncherAccess.swift AgentControl.swift AgentTests.swift -o .build/agent-test
.build/agent-test
