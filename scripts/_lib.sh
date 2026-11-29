#!/usr/bin/env bash
# Shared helpers for Bio-Coach deterministic scripts.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export REPO_ROOT

# Respect active DEVELOPER_DIR (CommandLineTools or Xcode.app).
# Avoid forcing Xcode.app globally; checks that require SwiftData macros can opt in via use_xcode_if_clt_lacks_macros.
use_xcode_if_clt_lacks_macros() {
    if [[ -n "${DEVELOPER_DIR:-}" ]]; then
        return 0
    fi
    local active_dir
    active_dir="$(xcode-select -p 2>/dev/null || true)"
    if [[ "$active_dir" == *CommandLineTools* && -d "/Applications/Xcode.app/Contents/Developer" ]]; then
        if DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer" xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
            export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
        fi
    fi
}

# Context-efficient silent wrapper (HumanLayer / Dex Horthy pattern):
# Prints a single compact checkmark line on success; dumps full output ONLY on failure or VERBOSE=1.
run_silent_check() {
    local label="$1"
    shift
    local start_ts end_ts elapsed tmp_log
    start_ts="$(date +%s)"
    tmp_log="$(mktemp)"

    if "$@" >"$tmp_log" 2>&1; then
        end_ts="$(date +%s)"
        elapsed=$((end_ts - start_ts))
        if [[ "${VERBOSE:-0}" == "1" ]]; then
            cat "$tmp_log"
        fi
        rm -f "$tmp_log"
        printf "✓ %s (%ss)\n" "$label" "$elapsed"
    else
        local exit_code=$?
        printf "✗ %s failed (exit %s):\n" "$label" "$exit_code" >&2
        cat "$tmp_log" >&2
        rm -f "$tmp_log"
        return "$exit_code"
    fi
}

require_cmd() {
    local cmd="$1"
    local hint="${2:-brew install $cmd}"
    if ! command -v "$cmd" >/dev/null 2>&1; then
        printf "ERROR: '%s' is required. Install with: %s\n" "$cmd" "$hint" >&2
        exit 1
    fi
}
