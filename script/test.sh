#!/bin/bash
# Runs Murmura's tests: the core package (Swift Testing, headless) and the app's unit tests (offline audio,
# bundled loops, design tokens, the model with fixtures). Neither drives the screen, mouse or keyboard.
set -euo pipefail
cd "$(dirname "$0")/.."
DD="$HOME/Library/Developer/Xcode/DerivedData/Murmura-local"
run() { if [ -x "$SLOT" ]; then "$SLOT" Murmura -- "$@"; else "$@"; fi; }

echo "== MurmuraCore"
(cd Packages/MurmuraCore && run swift test --scratch-path "$DD/core")
echo "== MurmuraCore (release: the CPU budget)"
(cd Packages/MurmuraCore && run swift test -c release -Xswiftc -enable-testing --scratch-path "$DD/core-release" --filter VoiceKernelTests)
echo "== App"
run xcodebuild -project Murmura.xcodeproj -scheme Murmura -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$DD" -allowProvisioningUpdates test
