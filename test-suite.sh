#!/bin/zsh
set -eu
cd "${0:A:h}"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
mkdir -p .build
flags=(-target "$(uname -m)-apple-macosx14.0" -swift-version 5 -parse-as-library -D SUITE_TESTS -D SUITE_AGENT)
common=(SuiteUI.swift AgentTransport.swift Suite/Shared/*.swift)
swiftc "${flags[@]}" AgentTransport.swift Suite/Tests/ListenerTests.swift -o .build/test-listener
.build/test-listener
python3 Suite/Tests/check-bridge.py ".build/Bento Suite/BentoClip.app/Contents/MacOS/bentoclip-mcp"
swiftc "${flags[@]}" Suite/Shared/UtilityHost.swift Suite/Tests/BackgroundTests.swift -o .build/test-background
.build/test-background
swiftc "${flags[@]}" -D BENTOBAR "${common[@]}" Suite/Tests/TransportTests.swift -o .build/test-transport
.build/test-transport
for name in Bento BentoSnap BentoClip BentoBar; do
  kind=${(U)name}
  if [[ "$name" == "Bento" ]]; then kind=LAUNCHER; fi
  swiftc "${flags[@]}" -D "$kind" "${common[@]}" Suite/"$name"/*.swift Suite/Tests/"${name}Tests.swift" -o ".build/test-$name"
  ".build/test-$name"
done
python3 Suite/Tests/check-package.py ".build/Bento Suite"
swiftc "${flags[@]}" -D BENTOBAR -D BRIDGE AgentTransport.swift Suite/Shared/UtilityTool.swift Suite/BentoBar/Tools.swift -o .build/test-bar-bridge
swiftc "${flags[@]}" -D BENTOBAR "${common[@]}" Suite/BentoBar/*.swift Suite/Tests/BarConnection.swift -o .build/test-bar-connection
.build/test-bar-connection
