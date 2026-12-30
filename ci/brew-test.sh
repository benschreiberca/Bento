#!/bin/bash
# Disposable hosted runner only. Never change a developer's tap or consent.
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]] || exit 1
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1
tap=bento/verification
formula="$tap/bento-suite"
brew tap-new "$tap"
python3 ci/release.py local-formula > "$(brew --repo "$tap")/Formula/bento-suite.rb"
if brew help trust >/dev/null 2>&1; then brew trust --formula "$formula"; fi
brew install --formula --build-from-source "$formula"
brew test "$formula"
python3 Suite/Tests/check-distribution.py "$(brew --prefix "$formula")/libexec"
