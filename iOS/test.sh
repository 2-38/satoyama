#!/bin/bash
# Exercise the touch camera and the mobile save/session against the same Swift
# sources as the app. Only a throwaway URL is used for the tests.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p iOS/.build
# The command-line bundle resolves the same Assets folder as the iOS app.
if [[ ! -e iOS/.build/Assets ]]; then
    ln -s ../../Assets iOS/.build/Assets
fi
sources=()
while IFS= read -r file; do
    sources+=("Sources/$file")
done < <(sed -n -E 's/^          - ([A-Za-z0-9_]+\.swift)$/\1/p' iOS/project.yml)
test "${#sources[@]}" -gt 0
xcrun --sdk macosx swiftc -swift-version 5 -O -whole-module-optimization -D MOBILE \
    -target arm64-apple-macos27.0 "${sources[@]}" \
    iOS/Sources/{VillageShelf,VillageSession,VillageSight,TouchLens,SurfaceBank}.swift \
    iOS/Tests/{StationAudit,VillageChecks,VillageSyncChecks}.swift -o iOS/.build/test-mobile
iOS/.build/test-mobile "$@"
