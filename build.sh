#!/bin/bash
set -eu
cd "$(dirname "$0")"
export PATH=/opt/homebrew/bin:$PATH
xcodegen generate
xcodebuild -project Satoyama.xcodeproj -scheme Satoyama -configuration Release -derivedDataPath .build -destination 'platform=macOS,arch=arm64' build -quiet
ditto .build/Build/Products/Release/Satoyama.app Satoyama.app
