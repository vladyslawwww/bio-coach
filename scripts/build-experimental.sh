#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

output="${1:-$REPO_ROOT/.build/experimental-release}"
mkdir -p "$output"
output="$(cd "$output" && pwd -P)"
cd "$REPO_ROOT"

./scripts/gen-xcode.sh

# OpenUI's macros come from a commit pinned in project.yml, so Xcode need not ask to trust them.
# One architecture is enough: the archive is named after it, and optimizing swift-syntax twice
# takes longer than the workflow allows.
build_app() {
    xcodebuild -project BioCoach.xcodeproj -scheme "$1" \
        -configuration Release -destination "generic/platform=$2" \
        -derivedDataPath "$output/derived" -skipMacroValidation \
        ARCHS="$3" CODE_SIGNING_ALLOWED=NO build
}

build_app BioCoachIOS 'iOS Simulator' "$(uname -m)"
build_app BioCoachIOS iOS arm64

products="$output/derived/Build/Products"
xcrun lipo "$products/Release-iphoneos/BioCoachIOS.app/BioCoachIOS" -verify_arch arm64
iphone_archive="BioCoachIOS-simulator-$(uname -m).zip"
stage="$(mktemp -d "$output/stage.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
ditto -c -k --keepParent "$products/Release-iphonesimulator/BioCoachIOS.app" "$stage/$iphone_archive"

(
    cd "$stage"
    unzip -tq "$iphone_archive"
    shasum -a 256 "$iphone_archive" > SHA256SUMS
    mv "$iphone_archive" SHA256SUMS "$output"
)
