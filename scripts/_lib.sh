#!/usr/bin/env bash
# Shared helpers for Bio-Coach deterministic scripts.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export REPO_ROOT

# Respect active DEVELOPER_DIR (prefer Xcode.app when available for SwiftData macros and simulator support).
if [[ -z "${DEVELOPER_DIR:-}" && -d "/Applications/Xcode.app/Contents/Developer" ]]; then
    export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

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
