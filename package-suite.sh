#!/bin/zsh
# Create a local component installer. Only the six expected bundles are packaged.
set -eu
cd "${0:A:h}"
if [[ $# == 0 ]]; then
  ./build-suite.sh
  source_dir=".build/Bento Suite"
elif [[ $# == 1 ]]; then
  source_dir="$1"
else
  echo "Usage: ./package-suite.sh [verified-suite-directory]" >&2
  exit 2
fi
mkdir -p .build/installers
work=$(mktemp -d "$PWD/.build/installer.XXXXXXXX")
version=$(plutil -extract Bento raw BentoVersions.json)
dest="$PWD/.build/installers/Bento-Suite-${version}-$(uname -m).pkg"
mkdir "$work/apps"
for name in "Bento Launcher" BentoClean BentoClip BentoSnap BentoBar BentoPower; do
  ditto --noextattr --norsrc "$source_dir/$name.app" "$work/apps/$name.app"
done
python3 Suite/Tests/check-distribution.py "$work/apps"
pkgbuild --analyze --root "$work/apps" "$work/components.plist"
python3 - "$work/components.plist" <<'PY'
import plistlib,sys
from pathlib import Path
file = Path(sys.argv[1])
entries = plistlib.loads(file.read_bytes())
assert len(entries) == 6
for entry in entries:
    entry["BundleIsRelocatable"] = False
    entry["BundleHasStrictIdentifier"] = True
    entry["BundleIsVersionChecked"] = True
file.write_bytes(plistlib.dumps(entries))
PY
pkgbuild --root "$work/apps" --component-plist "$work/components.plist" \
  --identifier local.trail.suite --version "$version" --ownership recommended \
  --install-location "/Applications/Bento Suite" "$work/Bento.pkg"
pkgutil --expand-full "$work/Bento.pkg" "$work/check"
python3 - "$work/check/PackageInfo" <<'PY'
from xml.etree import ElementTree as ET
import sys
root = ET.parse(sys.argv[1]).getroot()
assert root.get("install-location") == "/Applications/Bento Suite"
assert root.get("identifier") == "local.trail.suite"
assert root.find("scripts") is None
assert len(root.findall("bundle-version/bundle")) == 6
assert len(root.findall("relocate/bundle")) == 0
PY
python3 Suite/Tests/check-distribution.py "$work/check/Payload"
mv "$work/Bento.pkg" "$dest"
shasum -a 256 "$dest"
