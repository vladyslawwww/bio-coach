#!/usr/bin/env bash
# Cross-harness runtime verification & scenario sweep for SpindleIOS on the iOS Simulator.
# Works from T3 Code (paired with device_open / agent-device), OpenCode, Codex, Antigravity, and Claude Code.
#
# Usage:
#   ./scripts/verify-ios-app.sh doctor
#   ./scripts/verify-ios-app.sh [--scenario <id>] [--out-dir .agents/artifacts/verify-ios]
#   ./scripts/verify-ios-app.sh --sweep-scenarios [--out-dir .agents/artifacts/verify-ios]
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

check_env_only=0
sweep_scenarios=0
scenario="populated"
out_dir="$REPO_ROOT/.agents/artifacts/verify-ios"

while [[ $# -gt 0 ]]; do
    case "$1" in
        doctor|--check-env) check_env_only=1; shift ;;
        --scenario) scenario="$2"; shift 2 ;;
        --sweep-scenarios) sweep_scenarios=1; shift ;;
        --out-dir) out_dir="$2"; shift 2 ;;
        *) printf "Unknown flag: %s\n" "$1" >&2; exit 1 ;;
    esac
done

# Preflight: ensure full Xcode.app is active and license is accepted (never hang on interactive prompt).
if [[ ! -d "/Applications/Xcode.app/Contents/Developer" ]]; then
    echo "VERIFY-IOS ERROR: /Applications/Xcode.app is not installed." >&2
    exit 1
fi

export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
if ! xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
    echo "VERIFY-IOS BLOCKED: Xcode license or first-launch components are not accepted yet." >&2
    echo "Run once in a terminal: sudo xcode-select -s /Applications/Xcode.app && sudo xcodebuild -license accept && xcodebuild -runFirstLaunch" >&2
    exit 2
fi

if [[ "$check_env_only" == "1" ]]; then
    echo "iOS Simulator verification environment is ready."
    ./scripts/verify-feature-map.sh
    xcrun simctl list devices available iPhone | head -n 10
    exit 0
fi

mkdir -p "$out_dir"
./scripts/verify-feature-map.sh
./scripts/gen-xcode.sh

udid="$(xcrun simctl list devices booted -j | python3 -c '
import json, sys
data = json.load(sys.stdin)
for runtime, devs in data.get("devices", {}).items():
    if "iOS" not in runtime:
        continue
    for d in devs:
        if d.get("state") == "Booted" and "iPhone" in d.get("name", ""):
            print(d["udid"])
            sys.exit(0)
')"

if [[ -z "$udid" ]]; then
    udid="$(xcrun simctl list devices available -j | python3 -c '
import json, sys
data = json.load(sys.stdin)
for runtime, devs in sorted(data.get("devices", {}).items(), reverse=True):
    if "iOS" not in runtime:
        continue
    for d in devs:
        if d.get("isAvailable") and "iPhone" in d.get("name", ""):
            print(d["udid"])
            sys.exit(0)
')"
    if [[ -z "$udid" ]]; then
        echo "VERIFY-IOS ERROR: No available iPhone Simulator found." >&2
        exit 1
    fi
    xcrun simctl boot "$udid"
    xcrun simctl bootstatus "$udid" -b
fi

derived_dir="$REPO_ROOT/.build/ios-sim-derived"
xcodebuild \
    -project "$REPO_ROOT/Spindle.xcodeproj" \
    -scheme SpindleIOS \
    -destination "platform=iOS Simulator,id=$udid" \
    -derivedDataPath "$derived_dir" \
    -skipMacroValidation \
    CODE_SIGNING_ALLOWED=NO \
    build

app_path="$derived_dir/Build/Products/Debug-iphonesimulator/SpindleIOS.app"
xcrun simctl install "$udid" "$app_path"

launch_and_capture() {
    local scen="$1"
    xcrun simctl terminate "$udid" io.github.vladyslawwww.spindle >/dev/null 2>&1 || true
    local pid
    pid="$(xcrun simctl launch "$udid" io.github.vladyslawwww.spindle --spindle-scenario "$scen" | awk '{print $2}')"
    if [[ -z "$pid" ]]; then
        echo "VERIFY-IOS ERROR: Failed to launch io.github.vladyslawwww.spindle for scenario '${scen}'." >&2
        return 1
    fi

    # Wait until the launched PID is running in foreground AND (when agent-device is available)
    # the app's root element is visible in the accessibility hierarchy. Fail on timeout.
    local ready=0
    local waited=0
    while [[ "$waited" -lt 20 ]]; do
        if xcrun simctl spawn "$udid" launchctl list | awk -v p="$pid" '$1 == p && $3 ~ /io\.github\.vladyslawwww\.spindle/ { found=1 } END { exit(found ? 0 : 1) }'; then
            if command -v agent-device >/dev/null 2>&1; then
                if agent-device --platform ios --udid "$udid" snapshot 2>/dev/null | grep -q '"Spindle"'; then
                    ready=1
                    break
                fi
            else
                ready=1
                break
            fi
        fi
        sleep 0.5
        waited=$((waited + 1))
    done

    if [[ "$ready" != "1" ]]; then
        echo "VERIFY-IOS ERROR: Timed out waiting for scenario '${scen}' (pid ${pid}) to become foreground and visible." >&2
        return 1
    fi

    if ! command -v agent-device >/dev/null 2>&1; then
        # Wait briefly for initial SwiftUI layout pass before confirming PID is still live.
        sleep 1
    fi

    # Always confirm the exact launched PID is still alive immediately prior to screenshot capture.
    if ! xcrun simctl spawn "$udid" launchctl list | awk -v p="$pid" '$1 == p && $3 ~ /io\.github\.vladyslawwww\.spindle/ { found=1 } END { exit(found ? 0 : 1) }'; then
        echo "VERIFY-IOS ERROR: Scenario '${scen}' (pid ${pid}) exited before screenshot capture." >&2
        return 1
    fi

    local shot="$out_dir/scenario-${scen}.png"
    xcrun simctl io "$udid" screenshot "$shot"
    if [[ ! -s "$shot" ]]; then
        echo "VERIFY-IOS ERROR: Screenshot capture produced empty file for scenario '${scen}'." >&2
        return 1
    fi
    echo "Captured scenario '${scen}' (pid ${pid}) on simulator ${udid}: ${shot}"
}

if [[ "$sweep_scenarios" == "1" ]]; then
    while IFS= read -r scen; do
        [[ -z "$scen" ]] && continue
        launch_and_capture "$scen"
    done < <(python3 - "$REPO_ROOT/specs/feature-map.json" <<'PY'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as fh:
    fmap = json.load(fh)
seen = []
for sc in fmap.get("screens", []):
    for st in sc.get("states", []):
        s = st.get("scenario", "")
        if s and s not in seen:
            seen.append(s)
for s in seen:
    print(s)
PY
)
else
    launch_and_capture "$scenario"
fi
