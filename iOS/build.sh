#!/bin/bash
# Build into this target's own DerivedData. Device artifacts are unsigned
# until the developer selects their team in Xcode. No personal app is installed.
set -eu
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:$PATH"
[ "$#" -le 1 ] || { echo 'usage: iOS/build.sh [--project|--simulator|--device|--study]' >&2; exit 2; }
options=(-quiet)
folder=.build
case "${1:---simulator}" in
    --project) exec xcodegen generate ;;
    --simulator) platform='iOS Simulator'; sdk=iphonesimulator ;;
    --study)
        platform='iOS Simulator'; sdk=iphonesimulator; folder=.build-study
        options+=("SWIFT_ACTIVE_COMPILATION_CONDITIONS=MOBILE MOBILE_STUDY"
                 PRODUCT_BUNDLE_IDENTIFIER=run.kan.satoyama.ios-study
                 SWIFT_COMPILATION_MODE=incremental SWIFT_ENABLE_BATCH_MODE=YES
                 SWIFT_BATCH_COUNT=10 -jobs 10) ;;
    --device) platform=iOS; sdk=iphoneos ;;
    *) echo 'usage: iOS/build.sh [--project|--simulator|--device|--study]' >&2; exit 2 ;;
esac
xcodegen generate
xcodebuild -project SatoyamaMobile.xcodeproj -scheme SatoyamaMobile \
    -configuration Release -derivedDataPath "$folder" -destination "generic/platform=$platform" \
    -sdk "$sdk" ARCHS=arm64 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO "${options[@]}" build
app="$folder/Build/Products/Release-$sdk/SatoyamaMobile.app"
test -x "$app/SatoyamaMobile"
test -f "$app/Assets/Scene.msl"
test -f "$app/Assets/Audio/sparrow_01.m4a"
plutil -lint "$app/PrivacyInfo.xcprivacy" >/dev/null
plutil -lint "$app/Info.plist" >/dev/null
echo "$PWD/$app"
