#!/usr/bin/env bash
# Runs the interface tests of SpindleIOS on an iPhone Simulator. They answer real notifications, which no
# unit test can do because only iOS creates the response.
#
# Usage: ./scripts/test-interface.sh [<simulator-udid>]
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
udid="${1:-$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys

runtimes = json.load(sys.stdin)["devices"]
phones = [
    (tuple(map(int, version[1].split("-"))), device["udid"])
    for runtime, devices in runtimes.items()
    if (version := re.search(r"\.iOS-(\d+(?:-\d+)*)", runtime))
    for device in devices if device["name"].startswith("iPhone")
]
if not phones:
    sys.exit("INTERFACE-TEST ERROR: no iPhone Simulator is available.")
print(max(phones, key=lambda phone: phone[0])[1])
')}"

./scripts/gen-xcode.sh
xcrun simctl bootstatus "$udid" -b >/dev/null
# CI keeps it when a test fails, because it holds a picture of the screen.
result_bundle="$REPO_ROOT/.build/reports/interface-tests.xcresult"
rm -rf "$result_bundle"
mkdir -p "$(dirname "$result_bundle")"
# A slow runner can miss a banner once. A crash fails every attempt.
if ! xcodebuild \
    -quiet \
    -project Spindle.xcodeproj \
    -scheme SpindleIOS \
    -destination "platform=iOS Simulator,id=$udid" \
    -resultBundlePath "$result_bundle" \
    -skipMacroValidation \
    -retry-tests-on-failure \
    -test-iterations 2 \
    CODE_SIGNING_ALLOWED=NO \
    test; then
    if [[ -d "$result_bundle" ]]; then
        xcrun xcresulttool get test-results summary --path "$result_bundle" >&2 || true
    fi
    exit 1
fi
echo "Interface tests passed."
