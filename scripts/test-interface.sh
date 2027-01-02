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
mkdir -p "$(dirname "$result_bundle")"
xcode() {
    xcodebuild \
        -quiet \
        -project Spindle.xcodeproj \
        -scheme SpindleIOS \
        -destination "platform=iOS Simulator,id=$udid" \
        -skipMacroValidation \
        CODE_SIGNING_ALLOWED=NO \
        "$@"
}
xcode build-for-testing
# iOS 27 refuses every notification until the simulator restarts after the permission was given.
xcode -only-testing:SpindleIOSInterfaceTests/NotificationAnswerTests/testPermissionCanBeGiven test-without-building ||
    echo "The permission was not given yet. The tests ask for it again." >&2
for attempt in 1 2; do
    # It fails when the simulator stopped by itself, and the next line starts it in any case.
    xcrun simctl shutdown "$udid" || true
    xcrun simctl bootstatus "$udid" -b >/dev/null
    rm -rf "$result_bundle"
    if xcode -resultBundlePath "$result_bundle" test-without-building; then
        echo "Interface tests passed."
        exit 0
    fi
    echo "Interface tests failed in attempt $attempt of 2." >&2
done
if [[ -d "$result_bundle" ]]; then
    xcrun xcresulttool get test-results summary --path "$result_bundle" >&2 || true
fi
exit 1
