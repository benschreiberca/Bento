#!/bin/zsh
set -eu
cd "${0:A:h}"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
folder=".build/Bento Suite"
mkdir -p "$folder"
if [[ -d "$folder/Bento.app" ]]; then
  mv "$folder/Bento.app" "$(mktemp -d .build/previous-launcher.XXXXXX)/Bento.app"
fi
flags=(-target "$(uname -m)-apple-macosx14.0" -swift-version 5 -parse-as-library -O -D SUITE_AGENT)
./build.sh
ditto .build/BentoClean.app "$folder/BentoClean.app"
swiftc Icon.swift -o .build/bento-artwork

for name in Bento BentoSnap BentoClip BentoBar; do
  kind=${(U)name}
  case "$name" in
    Bento) kind=LAUNCHER; identity=local.trail.Trail ;;
    BentoSnap) identity=local.trail.WindowTrail ;;
    BentoClip) identity=local.trail.ClipTrail ;;
    BentoBar) identity=local.trail.BarTrail ;;
    *) exit 1 ;;
  esac
  version=$(plutil -extract "$name" raw BentoVersions.json)
  build="$version"
  display="$name"
  if [[ "$name" == Bento ]]; then display="Bento Launcher"; fi
  app="$folder/$display.app"
  dst="$app/Contents"
  mkdir -p "$dst/MacOS" "$dst/Resources" ".build/$name.iconset"
  cat > "$dst/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$display</string>
  <key>CFBundleDisplayName</key><string>$display</string>
  <key>CFBundleExecutable</key><string>$display</string>
  <key>CFBundleIdentifier</key><string>$identity</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>$name.icns</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$build</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
  plutil -lint "$dst/Info.plist"
  if [[ "$name" == Bento ]]; then
    cp BentoVersions.json "$dst/Resources/BentoVersions.json"
  fi
  .build/bento-artwork ".build/$name.iconset" "$dst/Resources/$name.icns" "$name"
  swiftc "${flags[@]}" -D "$kind" SuiteUI.swift AgentTransport.swift Suite/Shared/*.swift Suite/"$name"/*.swift -o "$dst/MacOS/$display"
  bridge="$dst/MacOS/${(L)name}-mcp"
  swiftc "${flags[@]}" -D "$kind" -D BRIDGE AgentTransport.swift Suite/Shared/UtilityTool.swift Suite/"$name"/Tools.swift -o "$bridge"
  codesign --force --sign - --identifier "${identity}.mcp" "$bridge"
  codesign --force --sign - --identifier "$identity" "$app"
  codesign --verify --strict --deep "$app"
done
./build-power.sh
power=.build/power/BentoPower.app
if [[ $(uname -m) == arm64 ]]; then power=.build/power/arm64/BentoPower.app; fi
ditto "$power" "$folder/BentoPower.app"
echo "Built $PWD/$folder"
