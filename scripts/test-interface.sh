#!/usr/bin/env bash
# Runs the interface tests of SpindleIOS on an iPhone Simulator. They answer real notifications, which no
# unit test can do because only iOS creates the response.
#
# Usage: ./scripts/test-interface.sh [<simulator-udid>]
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
udid="${1:-$(xcrun simctl list devices available -j | python3 -c '
import json, sys

runtimes = json.load(sys.stdin)["devices"]
phones = [
    (runtime, device["udid"])
    for runtime, devices in runtimes.items() if "iOS" in runtime
    for device in devices if device["name"].startswith("iPhone")
]
if not phones:
    sys.exit("INTERFACE-TEST ERROR: no iPhone Simulator is available.")
print(max(phones, key=lambda phone: [int(part) for part in phone[0].split("iOS-")[1].split("-")])[1])
')}"

./scripts/gen-xcode.sh
xcrun simctl bootstatus "$udid" -b >/dev/null
# A slow runner can miss a banner once. A crash fails every attempt.
xcodebuild \
    -quiet \
    -project Spindle.xcodeproj \
    -scheme SpindleIOS \
    -destination "platform=iOS Simulator,id=$udid" \
    -skipMacroValidation \
    -retry-tests-on-failure \
    -test-iterations 2 \
    CODE_SIGNING_ALLOWED=NO \
    test
echo "Interface tests passed."
