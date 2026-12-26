#!/bin/zsh
set -eu
cd "${0:A:h}"
# Some Apple silicon command line tools omit Intel back-deployment libraries.
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
out=".build/power"
app="$out/BentoPower.app"
dst="$app/Contents"
mkdir -p "$dst/MacOS" "$dst/Resources/Linux" "$out/BentoPower.iconset"
cat > "$dst/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>BentoPower</string>
<key>CFBundleDisplayName</key><string>BentoPower</string>
<key>CFBundleExecutable</key><string>BentoPower</string>
<key>CFBundleIdentifier</key><string>local.bento.BentoPower</string>
<key>CFBundleIconFile</key><string>BentoPower.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.5.0</string>
<key>CFBundleVersion</key><string>6</string>
<key>LSMinimumSystemVersion</key><string>12.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
plutil -lint "$dst/Info.plist"
swiftc Icon.swift -o "$out/icon"
"$out/icon" "$out/BentoPower.iconset" "$dst/Resources/BentoPower.icns" BentoPower
for arch in arm64 x86_64; do
  flags=(-swift-version 5 -parse-as-library -O -target "$arch-apple-macosx12.0" -D BENTOPOWER -D SUITE_AGENT)
  swiftc "${flags[@]}" SuiteUI.swift AgentTransport.swift Suite/Shared/*.swift Suite/BentoPower/*.swift -o "$out/app-$arch"
  swiftc "${flags[@]}" -D BRIDGE AgentTransport.swift Suite/Shared/UtilityTool.swift Suite/BentoPower/Tools.swift -o "$out/mcp-$arch"
done
lipo -create "$out/app-arm64" "$out/app-x86_64" -output "$dst/MacOS/BentoPower"
lipo -create "$out/mcp-arm64" "$out/mcp-x86_64" -output "$dst/MacOS/bentopower-mcp"
cp Linux/{README.md,bentopower.py} "$dst/Resources/Linux/"
codesign --force --sign - --identifier local.bento.BentoPower.mcp "$dst/MacOS/bentopower-mcp"
codesign --force --sign - "$app"
codesign --verify --deep --strict --all-architectures "$app"
