#!/bin/bash
# Builds Inklings for release: a Release build signed with Developer ID, notarised by Apple,
# stapled and zipped to .build/release/Inklings.zip.
#
# Notarisation reads its Apple ID and app-specific password from a notarytool keychain profile.
# Create the profile once in Terminal, and enter an app-specific password from account.apple.com
# when it asks:
#
#   xcrun notarytool store-credentials tidy-notary --apple-id <your Apple ID> --team-id 3478YKFMRY
#
# Optional settings:
#   SIGN_IDENTITY    the signing identity (default: Developer ID Application: Rhys Ellwood (3478YKFMRY))
#   NOTARY_PROFILE   the notarytool keychain profile (default: tidy-notary, the profile Tidy uses too)

set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${SIGN_IDENTITY:-Developer ID Application: Rhys Ellwood (3478YKFMRY)}"
PROFILE="${NOTARY_PROFILE:-tidy-notary}"
APP=".build/xcode/Build/Products/Release/Inklings.app"
OUT=".build/release"
ZIP="$OUT/Inklings.zip"
UPLOAD="$OUT/Inklings-upload.zip"
CHECK="$OUT/check"

step() { printf '\n==> %s\n' "$1"; }
fail() { printf '\nRelease stopped: %s\n' "$1" >&2; exit 1; }

step "Checking the notarytool profile \"$PROFILE\""
xcrun notarytool history --keychain-profile "$PROFILE" --output-format json > /dev/null \
    || fail "notarytool cannot use the keychain profile \"$PROFILE\". See the top of this script."

step "Building Release"
xcodebuild -project Inklings.xcodeproj -scheme Inklings -configuration Release \
    -derivedDataPath .build/xcode -quiet build

step "Signing with $IDENTITY"
codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
codesign --verify --strict --deep --verbose=2 "$APP"
if codesign -d --entitlements - --xml "$APP" 2>/dev/null | grep -q "get-task-allow"; then
    fail "the app has the get-task-allow entitlement, which Apple does not notarise."
fi

step "Sending to Apple for notarisation (this usually takes a few minutes)"
mkdir -p "$OUT"
rm -f "$UPLOAD" "$ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$UPLOAD"
RESULT="$(xcrun notarytool submit "$UPLOAD" --keychain-profile "$PROFILE" --wait --timeout 30m --output-format json)" || true
rm -f "$UPLOAD"
STATUS="$(plutil -extract status raw -o - - <<< "$RESULT" 2>/dev/null || echo "unknown")"
SUBMISSION="$(plutil -extract id raw -o - - <<< "$RESULT" 2>/dev/null || echo "")"
if [ -z "$SUBMISSION" ]; then
    fail "notarytool could not send the app. Check that the keychain profile \"$PROFILE\" exists."
fi
echo "Notarisation status: $STATUS"
if [ "$STATUS" != "Accepted" ]; then
    xcrun notarytool log "$SUBMISSION" --keychain-profile "$PROFILE" || echo "$RESULT"
    fail "Apple did not accept the app."
fi

step "Stapling the notarisation ticket"
xcrun stapler staple "$APP"

step "Zipping to $ZIP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

step "Checking the zipped copy"
rm -rf "$CHECK"
mkdir -p "$CHECK"
ditto -x -k "$ZIP" "$CHECK"
xcrun stapler validate "$CHECK/Inklings.app"
spctl --assess --type execute --verbose=2 "$CHECK/Inklings.app"
rm -rf "$CHECK"

step "Done: $ZIP"
