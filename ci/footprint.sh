#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -O -parse-as-library -swift-version 5 Suite/BentoClip/{ClipModel,ClipStore}.swift \
  Suite/Tests/ClipFootprint.swift -o .build/test-clip-footprint
.build/test-clip-footprint
