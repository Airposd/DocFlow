#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
build="$TMPDIR/docflow-$(pwd | cksum | cut -d' ' -f1)"
# Swift Build can record the deployment target as the SDK, opting out of current system controls.
minimum="$(plutil -extract LSMinimumSystemVersion raw App/Info.plist)"
sdk="$(xcrun --sdk macosx --show-sdk-version)"
swift build -c release --product DocFlow --scratch-path "$build" \
    -Xlinker -platform_version -Xlinker macos -Xlinker "$minimum" -Xlinker "$sdk"
bin="$(swift build -c release --show-bin-path --scratch-path "$build")"
app="$build/DocFlow.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" dist
swift Scripts/icon.swift "$build/DocFlow.iconset"
iconutil -c icns "$build/DocFlow.iconset" -o "$app/Contents/Resources/DocFlow.icns"
cp -X App/Info.plist "$app/Contents/"
for language in App/*.lproj; do
    plutil -lint "$language/Localizable.strings"
    cp -RX "$language" "$app/Contents/Resources/"
done
executable="$app/Contents/MacOS/DocFlow"
cp -X "$bin/DocFlow" "$executable"
# Remove the linker's local object-file paths before signing the finished bundle.
codesign --remove-signature "$executable"
xcrun strip -S -x "$executable"
if LC_ALL=C grep -aFq -e "$HOME/" -e '/var/folders/' "$executable"; then
    echo "Unexpected local path in release executable" >&2
    exit 1
fi
codesign --force --sign - --entitlements App/DocFlow.entitlements "$app"
codesign --verify --strict --verbose=2 "$app"
ditto -ck --norsrc --keepParent "$app" dist/DocFlow.zip
ditto --noextattr "$app" dist/DocFlow.app
# File Provider may add FinderInfo to a loose app under Documents. Check the ZIP independently.
codesign --verify --verbose=2 dist/DocFlow.app
verify="$(mktemp -d "$build/verify.XXXXXX")"
trap 'rm -rf "$verify"' EXIT
ditto -xk dist/DocFlow.zip "$verify"
codesign --verify --strict --verbose=2 "$verify/DocFlow.app"
