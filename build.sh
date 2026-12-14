#!/bin/bash
set -e
cd "$(dirname "$0")"
export PATH=/opt/homebrew/bin:$PATH
# The personal build has its own bundle ID, settings, save folder and sockets.
# Never write to the installed application from a compiler invocation.
derived=.build
app=Satoyama.app
bundle=run.kan.satoyama
[ "$#" -le 1 ] || { echo 'usage: ./build.sh [--play]' >&2; exit 2; }
options=()
swiftflags=()
case "${1:-}" in
    --play)
        derived=.build/Play
        app=.build/Play/里山.app
        bundle=run.kan.satoyama.play
        options=(PRODUCT_BUNDLE_IDENTIFIER="$bundle" SWIFT_ACTIVE_COMPILATION_CONDITIONS=SATOYAMA_PLAY)
        swiftflags=(-D SATOYAMA_PLAY)
        ;;
    "") ;;
    *) echo 'usage: ./build.sh [--play]' >&2; exit 2 ;;
esac
xcodegen generate
xcodebuild -project Satoyama.xcodeproj -scheme Satoyama -configuration Release -derivedDataPath "$derived" -destination 'platform=macOS,arch=arm64' build -quiet "${options[@]}"
stage=$(mktemp -d "$derived/pack.XXXXXXXX")
cleanup() {
    if [ -d "$stage/previous.app" ] && [ ! -e "$app" ];then
        mv "$stage/previous.app" "$app" || { echo "Previous build at $stage/previous.app" >&2; return 1; }
    fi
    rm -rf "$stage"
}
trap cleanup EXIT
export SAT_APP_PATH="$PWD/$stage/Satoyama.app"
ditto "$derived/Build/Products/Release/Satoyama.app" "$SAT_APP_PATH"
mkdir -p "$SAT_APP_PATH/Contents/Helpers"
helper="$SAT_APP_PATH/Contents/Helpers/satoyama"
xcrun swiftc -O -target arm64-apple-macosx27.0 "${swiftflags[@]}" Bridge/*.swift -o "$helper"
codesign --force --sign - "$helper"
bash Bridge/Inference/build
codesign --force --sign - "$SAT_APP_PATH"
codesign --verify --deep --strict "$SAT_APP_PATH"
identity() {
    /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist"
}
test "$(identity "$SAT_APP_PATH")" = "$bundle" || exit 1
test ! -L "$app" || exit 1
if [ -e "$app" ];then
    test "$(identity "$app")" = "$bundle" || { echo "Unexpected bundle at $app" >&2; exit 1; }
    mv "$app" "$stage/previous.app"
fi
mv "$SAT_APP_PATH" "$app"
printf '%s\n' "$app"
