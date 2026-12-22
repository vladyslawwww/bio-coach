#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

output="${1:-$REPO_ROOT/.build/experimental-release}"
mkdir -p "$output"
output="$(cd "$output" && pwd -P)"
cd "$REPO_ROOT"

./scripts/gen-xcode.sh

build_app() {
    xcodebuild -project BioCoach.xcodeproj -scheme "$1" \
        -configuration Release -destination "generic/platform=$2" \
        -derivedDataPath "$output/derived" CODE_SIGNING_ALLOWED=NO build
}

build_app BioCoachIOS 'iOS Simulator'
build_app BioCoachIOS iOS
build_app BioCoachMacBridgeApp macOS

products="$output/derived/Build/Products"
xcrun lipo -verify_arch arm64 "$products/Release-iphoneos/BioCoachIOS.app/BioCoachIOS"
iphone_archive="BioCoachIOS-simulator-$(uname -m).zip"
mac_archive="BioCoachMacBridge-$(uname -m).zip"
stage="$(mktemp -d "$output/stage.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
ditto -c -k --keepParent "$products/Release-iphonesimulator/BioCoachIOS.app" "$stage/$iphone_archive"
ditto -c -k --keepParent "$products/Release/BioCoachMacBridge.app" "$stage/$mac_archive"

(
    cd "$stage"
    unzip -tq "$iphone_archive"
    unzip -tq "$mac_archive"
    shasum -a 256 "$iphone_archive" "$mac_archive" > SHA256SUMS
    mv "$iphone_archive" "$mac_archive" SHA256SUMS "$output"
)
