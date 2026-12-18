#!/bin/bash
set -euo pipefail
mkdir -p .build
SRCS=()
for f in Sources/*.swift; do
  [[ "$f" == "Sources/main.swift" ]] && continue
  SRCS+=("$f")
done
xcrun swiftc -O -parse-as-library "${SRCS[@]}" Tests/Visual/WaterworksCheck.swift \
  -framework AppKit -framework Metal -framework MetalKit -framework QuartzCore -framework AVFoundation \
  -framework CoreImage -framework CoreMedia -framework CoreVideo -framework AudioToolbox \
  -o .build/waterworks-visual-check
.build/waterworks-visual-check "$@"
