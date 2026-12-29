#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ $# != 1 || ( "$1" != --check && "$1" != --submit ) ]]; then
    echo "Usage: Scripts/notarize.sh --check | --submit" >&2
    exit 2
fi

version="$(plutil -extract CFBundleShortVersionString raw App/Info.plist)"
output="dist/DocFlow-$version-notarized.zip"
identity=-
timestamp=--timestamp=none
if [[ "$1" == --submit ]]; then
    : "${DOCFLOW_SIGN_IDENTITY:?Set the Developer ID Application certificate fingerprint}"
    : "${DOCFLOW_NOTARY_PROFILE:?Set the name of the notarytool Keychain profile}"
    identity="$DOCFLOW_SIGN_IDENTITY"
    if [[ ! "$identity" =~ ^[0-9A-F]{40}$ ]] ||
        ! security find-identity -v -p codesigning | awk -v id="$identity" '
            $2 == id && /"Developer ID Application: / { found=1 } END { exit !found }'; then
        echo "No matching Developer ID Application identity in the Keychain." >&2
        exit 1
    fi
    [[ ! -e "$output" && ! -L "$output" ]] || { echo "Already exists: $output" >&2; exit 1; }
    timestamp=--timestamp
    xcrun --find notarytool >/dev/null
    xcrun --find stapler >/dev/null
fi

work="$(mktemp -d "${TMPDIR%/}/DocFlow-sign.XXXXXX")"
trap 'rm -rf "$work"' EXIT
# Keep the signing input private and leave the local development app untouched.
TMPDIR="$work/" Scripts/build.sh "$work/stage"
ditto -xk "$work/stage/DocFlow.zip" "$work"
app="$work/DocFlow.app"
codesign --force --options runtime "$timestamp" --sign "$identity" --entitlements App/DocFlow.entitlements "$app"
codesign --verify --strict --verbose=2 "$app"
codesign -dvv "$app" 2>&1 | grep 'flags=.*runtime'
ditto -ck --keepParent "$app" "$work/submission.zip"

if [[ "$1" == --check ]]; then
    ditto -xk "$work/submission.zip" "$work/check"
    codesign --verify --strict --verbose=2 "$work/check/DocFlow.app"
    echo "Local hardened runtime check passed. Ad-hoc signature only. Nothing submitted."
    exit 0
fi

xcrun notarytool submit "$work/submission.zip" --keychain-profile "$DOCFLOW_NOTARY_PROFILE" \
    --wait --output-format json > "$work/result.json"
plutil -extract id raw "$work/result.json"
status="$(plutil -extract status raw "$work/result.json")"
[[ "$status" == Accepted ]] || { echo "Notarisation status: $status" >&2; exit 1; }
xcrun stapler staple "$app"
ditto -ck --keepParent "$app" "$work/release.zip"
ditto -xk "$work/release.zip" "$work/check"
verified="$work/check/DocFlow.app"
codesign --verify --strict --verbose=2 "$verified"
xcrun stapler validate "$verified"
syspolicy_check distribution "$verified"
mkdir -p dist
cp -n "$work/release.zip" "$output"
cmp "$work/release.zip" "$output"
echo "Verified archive: $output"
