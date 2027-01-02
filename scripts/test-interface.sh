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
# CI keeps what a failed attempt saw, because it holds a picture of the screen and what iOS logged.
reports="$REPO_ROOT/.build/reports/interface-tests"
rm -rf "$reports"
mkdir -p "$reports"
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
run() {
    local report="$reports/$1"
    if xcode -resultBundlePath "$report.xcresult" "${@:2}" test-without-building; then
        rm -rf "$report.xcresult"
        return 0
    fi
    xcrun simctl spawn "$udid" log show --last 5m --style compact \
        --predicate 'process == "SpindleIOS" OR process == "usernotificationsd" OR eventMessage CONTAINS "spindle"' \
        >"$report.log" 2>&1 || true
    return 1
}
permission=SpindleIOSInterfaceTests/NotificationAnswerTests/testPermissionCanBeGiven

xcode build-for-testing
# iOS 27 refuses every notification until the simulator restarts after the permission was given.
run first-permission "-only-testing:$permission" || true
failures=0
for start in 1 2 3; do
    # It fails when the simulator stopped by itself, and the next line starts it in any case.
    xcrun simctl shutdown "$udid" || true
    xcrun simctl bootstatus "$udid" -b >/dev/null
    # After some starts iOS answers no app about notifications. Another start is the only way out.
    if ! run "start-$start-permission" "-only-testing:$permission"; then
        echo "iOS gave no permission after start $start of 3." >&2
        continue
    fi
    if run "start-$start-tests" "-skip-testing:$permission"; then
        echo "Interface tests passed after start $start."
        exit 0
    fi
    echo "Interface tests failed after start $start." >&2
    failures=$((failures + 1))
    if ((failures == 2)); then
        break
    fi
done
for bundle in "$reports"/*.xcresult; do
    xcrun xcresulttool get test-results summary --path "$bundle" >&2 || true
done
exit 1
