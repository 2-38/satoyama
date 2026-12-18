#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .build
ln -sfn "$PWD/Assets" .build/Assets
SRCS=(Saver/SatoyamaSaver.swift Bridge/Channel.swift)
for f in Sources/*.swift; do
  [[ "$f" == "Sources/main.swift" ]] && continue
  SRCS+=("$f")
done
xcrun swiftc -O -parse-as-library "${SRCS[@]}" Tests/Visual/WaterworksCheck.swift \
  -framework AppKit -framework Metal -framework MetalKit -framework QuartzCore -framework AVFoundation \
  -framework CoreImage -framework CoreMedia -framework CoreVideo -framework AudioToolbox \
  -framework ScreenSaver -framework UserNotifications \
  -o .build/waterworks-visual-check
.build/waterworks-visual-check "$@"
