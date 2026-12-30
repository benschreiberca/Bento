#!/bin/zsh
set -eu
cd "${0:A:h}"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
root=$(mktemp -d /tmp/bento-panel.XXXXXX)
export BENTO_PANEL_TEST_FOLDER="$root"
export BENTOCLEAN_TEST_SOCKET="$root/BentoBar/control.sock"
for display in 'Bento Launcher' BentoBar; do
  if [[ "$display" == BentoBar ]]; then kind=BENTOBAR; id=local.trail.BarTrail; else kind=LAUNCHER; id=local.trail.Trail; fi
  dir="$root/$display.app/Contents"
  mkdir -p "$dir/MacOS"
  cat > "$dir/Info.plist" <<EOF
<plist version="1.0"><dict><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleIdentifier</key><string>$id</string><key>CFBundleExecutable</key><string>$display</string></dict></plist>
EOF
  swiftc -target "$(uname -m)-apple-macosx14.0" -swift-version 5 -parse-as-library -D SUITE_TESTS -D SUITE_AGENT -D "$kind" AgentTransport.swift SuiteUI.swift Suite/Shared/*.swift Suite/BentoBar/Tools.swift Suite/Tests/PanelTests.swift -o "$dir/MacOS/$display"
  codesign --force --sign - "$root/$display.app"
done
"$root/BentoBar.app/Contents/MacOS/BentoBar" &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
for i in {1..40}; do [[ -S "$root/BentoBar/panel.sock" ]] && break; sleep 0.1; done
[[ -S "$root/BentoBar/panel.sock" ]]
cp -R "$root/Bento Launcher.app" "$root/Other.app"
"$root/Other.app/Contents/MacOS/Bento Launcher" --untrusted
"$root/Bento Launcher.app/Contents/MacOS/Bento Launcher"
