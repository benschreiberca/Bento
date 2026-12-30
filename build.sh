#!/bin/zsh
set -eu
cd "${0:A:h}"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
out=".build/BentoClean.app"
contents="$out/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" ".build/BentoClean.iconset"
plutil -lint Info.plist
cp Info.plist "$contents"
version=$(plutil -extract BentoClean raw BentoVersions.json)
plutil -replace CFBundleShortVersionString -string "$version" "$contents/Info.plist"
plutil -replace CFBundleVersion -string "$version" "$contents/Info.plist"
swift Icon.swift .build/BentoClean.iconset "$contents/Resources/BentoClean.icns"
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -parse-as-library -O BentoClean.swift ScanCore.swift SuiteUI.swift AgentTransport.swift Suite/Shared/LauncherAccess.swift Suite/Shared/UtilityHost.swift AgentControl.swift -o "$contents/MacOS/BentoClean"
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -parse-as-library -O -D BRIDGE AgentTransport.swift -o "$contents/MacOS/bentoclean-mcp"
codesign --force --sign - --identifier local.apptrail.mcp "$contents/MacOS/bentoclean-mcp"
codesign --force --sign - --identifier local.apptrail.Uninstaller "$out"
codesign --verify --strict --verbose=2 "$out"
echo "Built $PWD/$out"
