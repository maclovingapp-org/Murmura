#!/bin/bash
# Builds Murmura and opens the real app bundle.
#   script/build_and_run.sh            Debug
#   script/build_and_run.sh --release  Release (arm64 only, Hardened Runtime; not notarized)
#   script/build_and_run.sh --fixtures Debug with sample mixes in a throwaway library (never your own)
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG=Debug
ARGS=()
for a in "$@"; do
  case "$a" in
    --release) CONFIG=Release ;;
    --fixtures) ARGS+=("-MurmuraFixtures") ;;
  esac
done
DD="$HOME/Library/Developer/Xcode/DerivedData/Murmura-local"
command -v xcodegen >/dev/null && xcodegen generate --quiet
build=(xcodebuild -project Murmura.xcodeproj -scheme Murmura -configuration "$CONFIG" -destination 'platform=macOS,arch=arm64'
       -derivedDataPath "$DD" -allowProvisioningUpdates build)
if [ -x "$SLOT" ]; then "$SLOT" Murmura -- "${build[@]}"; else "${build[@]}"; fi
APP="$DD/Build/Products/$CONFIG/Murmura.app"
pkill -x Murmura 2>/dev/null || true
open -n "$APP" --args "${ARGS[@]+"${ARGS[@]}"}"
echo "Opened $APP"
