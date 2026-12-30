#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
version=$(python3 ci/release.py version)
python3 ci/test-publish.py
./build-suite.sh
./test.sh
./test-agent.sh
./test-suite.sh
bash ci/footprint.sh
./test-launcher-access.sh
./test-power.sh
python3 Suite/Tests/check-distribution.py ".build/Bento Suite"
for bridge in ".build/Bento Suite"/*.app/Contents/MacOS/*-mcp; do
  python3 Suite/Tests/check-bridge.py "$bridge"
done
./package-suite.sh ".build/Bento Suite"
python3 ci/release.py bundle
cp ".build/installers/Bento-Suite-$version-$(uname -m).pkg" .build/release/
cd .build/release
shasum -a 256 "Bento-$version.tar.gz" "Bento-Suite-$version-$(uname -m).pkg" BentoVersions.json bento-suite.rb > SHA256SUMS
shasum -a 256 -c SHA256SUMS
