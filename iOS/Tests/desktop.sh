#!/bin/bash
# usage: desktop.sh fresh-output-folder [path-to-simulator-village.plist ...]
set -euo pipefail
cd "$(dirname "$0")/../.."
[ "$#" -ge 1 ] && [ ! -e "$1" ] || { echo 'Supply a new output directory.' >&2; exit 2; }
mkdir -p iOS/.build
# Use exactly the same portable model files as the desktop regression runner.
names=$(sed -n 's|.*Sources/{\([[:alnum:],_]*\)}\.swift .*|\1|p' test.sh)
[ -n "$names" ]
sources=()
for file in $(echo "$names" | tr , ' '); do
    sources+=("Sources/$file.swift")
done
xcrun --sdk macosx swiftc -O "${sources[@]}" Sources/{VillageTransfer,VillageSync}.swift iOS/Tests/DesktopExchange.swift -o iOS/.build/desktop-exchange
iOS/.build/desktop-exchange "$@"
