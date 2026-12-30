#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")"
BUILD_NUMBER="$(tr -d '[:space:]' < "$ROOT_DIR/BUILD_NUMBER")"
APP="$ROOT_DIR/dist/IsLandToken.app"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
[[ "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]] || exit 1
python3 "$ROOT_DIR/script/check_localization.py"
[[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")" == "$VERSION" ]] || { echo 'Rebuild app for current VERSION'; exit 1; }
[[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$APP/Contents/Info.plist")" == "$BUILD_NUMBER" ]] || { echo 'Rebuild app for current BUILD_NUMBER'; exit 1; }
[[ "$(/usr/libexec/PlistBuddy -c 'Print IsLandTokenBuildConfiguration' "$APP/Contents/Info.plist" 2>/dev/null)" == release ]] || { echo 'Rebuild app with script/build_and_run.sh --build-only for a release configuration'; exit 1; }
[[ "$(/usr/libexec/PlistBuddy -c 'Print IsLandTokenReleaseChannel' "$APP/Contents/Info.plist" 2>/dev/null)" == online ]] || { echo 'Rebuild app with ISLANDTOKEN_RELEASE_CHANNEL=online script/build_and_run.sh --build-only for an online release'; exit 1; }
codesign --verify --deep --strict "$APP"
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
ditto "$APP" "$STAGING/IsLandToken.app"
ln -s /Applications "$STAGING/Applications"
DMG="$ROOT_DIR/dist/IsLandToken-$VERSION-$(uname -m).dmg"
hdiutil create -volname "IsLandToken $VERSION" -srcfolder "$STAGING" -format UDZO -ov "$DMG"
(cd "$ROOT_DIR/dist" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
