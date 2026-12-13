#!/bin/bash
set -eu
cd "$(dirname "$0")"
export PATH=/opt/homebrew/bin:$PATH
xcodegen generate
xcodebuild -project Satoyama.xcodeproj -scheme Satoyama -configuration Release -derivedDataPath .build -destination 'platform=macOS,arch=arm64' build -quiet
ditto .build/Build/Products/Release/Satoyama.app Satoyama.app
mkdir -p Satoyama.app/Contents/Helpers
helper=Satoyama.app/Contents/Helpers/satoyama
xcrun swiftc -O -target arm64-apple-macosx27.0 Bridge/*.swift -o "$helper"
codesign --force --sign - "$helper"
bash Bridge/Inference/build
codesign --force --sign - Satoyama.app
codesign --verify --deep --strict Satoyama.app
