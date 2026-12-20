#!/bin/bash
# Headless Metal check. Optional --preview, --4k, --movie, --output PATH.
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .build
work=$(mktemp -d "$PWD/.build/railway-check.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
ln -s "$PWD/Assets" "$work/Assets"
srcs=(Saver/SatoyamaSaver.swift Bridge/Channel.swift)
for source in Sources/*.swift; do
    [[ "$source" == Sources/main.swift ]] || srcs+=("$source")
done
xcrun swiftc -O -j 2 -parse-as-library -DRAILWAY_CHECK "${srcs[@]}" Tests/Visual/RailwayCheck.swift \
    -framework AppKit -framework Metal -framework MetalKit -framework QuartzCore -framework AVFoundation \
    -framework CoreImage -framework CoreMedia -framework CoreVideo -framework AudioToolbox \
    -framework ScreenSaver -framework UserNotifications \
    -o "$work/check"
"$work/check" "$@"
