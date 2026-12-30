#!/bin/bash
# Only successful main builds can reach this job. Never overwrite a published asset.
set -euo pipefail
[[ "$GITHUB_REPOSITORY" == benschreiberca/Bento && "$GITHUB_REF" == refs/heads/main && "$GITHUB_EVENT_NAME" == push ]] || exit 1
cd .build/release
shasum -a 256 -c SHA256SUMS
version=$(python3 -c 'import json; print(json.load(open("BentoVersions.json"))["Bento"])')
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
tag="v$version"
if [[ "$(git ls-remote origin refs/heads/main | cut -f1)" != "$GITHUB_SHA" ]]; then
  echo "A newer main commit supersedes this build."
  exit 0
fi
if gh release view "$tag" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
  # Recover if the previous run published the assets but failed to advance main.
  [[ "$(git ls-remote origin "refs/tags/$tag" | cut -f1)" == "$GITHUB_SHA" ]] || exit 1
  gh release download "$tag" --repo "$GITHUB_REPOSITORY" --dir previous
  (cd previous && shasum -a 256 -c SHA256SUMS)
  cmp BentoVersions.json previous/BentoVersions.json
  cp previous/bento-suite.rb bento-suite.rb
else
  gh release create "$tag" --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" \
    --title "Bento $version" --notes "All six apps. The arm64 installer is locally signed, unsigned by Apple and unnotarized. Homebrew builds from source. MCP is opt-in per app." \
    "Bento-$version.tar.gz" "Bento-Suite-$version-arm64.pkg" BentoVersions.json bento-suite.rb SHA256SUMS
fi
cd ../..
cp .build/release/BentoVersions.json BentoVersions.json
cp .build/release/bento-suite.rb Formula/bento-suite.rb
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add -- BentoVersions.json Formula/bento-suite.rb
git commit -m "Release Bento $version in the launcher and Homebrew"
git push origin HEAD:main
