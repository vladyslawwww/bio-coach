#!/usr/bin/env bash
# Non-interactive dev tool & SwiftPM dependency updater for agents and humans.
# Updates Homebrew tools (via Brewfile) and SwiftPM packages safely, then runs `./scripts/check.sh --all`.
# Automatically restores Package.resolved if any verification gate fails.
#
# Usage:
#   ./scripts/update-tools.sh --check        (report outdated tools/deps without mutating)
#   ./scripts/update-tools.sh --brew         (install/upgrade Brewfile tools + re-verify)
#   ./scripts/update-tools.sh --swift        (update SwiftPM Package.resolved + re-verify)
#   ./scripts/update-tools.sh --all          (default: update both + re-verify)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"

mode="all"
for arg in "$@"; do
    case "$arg" in
        --check|--brew|--swift|--all) mode="${arg#--}" ;;
        *) printf "Unknown flag: %s\n" "$arg" >&2; exit 1 ;;
    esac
done

if [[ "$mode" == "check" ]]; then
    echo "=== Tool Versions ==="
    for cmd in xcodegen swiftlint swiftformat lefthook gh mise swift; do
        if command -v "$cmd" >/dev/null 2>&1; then
            ver="$("$cmd" --version 2>/dev/null | head -n 1 || "$cmd" version 2>/dev/null | head -n 1 || echo installed)"
            printf "%-14s: %s\n" "$cmd" "$ver"
        else
            printf "%-14s: MISSING\n" "$cmd"
        fi
    done
    if command -v brew >/dev/null 2>&1; then
        echo "=== Brewfile Check ==="
        HOMEBREW_NO_AUTO_UPDATE=1 brew bundle check --file="$REPO_ROOT/Brewfile" || true
    fi
    exit 0
fi

resolved_backup=""
if [[ -f "$REPO_ROOT/Package.resolved" ]]; then
    resolved_backup="$(mktemp)"
    cp "$REPO_ROOT/Package.resolved" "$resolved_backup"
fi

restore_on_error() {
    if [[ -n "$resolved_backup" && -f "$resolved_backup" ]]; then
        cp "$resolved_backup" "$REPO_ROOT/Package.resolved"
        rm -f "$resolved_backup"
        echo "Rolled back Package.resolved after failed verification." >&2
    fi
}
trap restore_on_error ERR

if [[ "$mode" == "brew" || "$mode" == "all" ]]; then
    require_cmd brew
    brew bundle --file="$REPO_ROOT/Brewfile"
    lefthook install
fi

if [[ "$mode" == "swift" || "$mode" == "all" ]]; then
    swift package update
fi

./scripts/check.sh --all

if [[ -n "$resolved_backup" && -f "$resolved_backup" ]]; then
    rm -f "$resolved_backup"
fi
trap - ERR
echo "Tool and dependency update verified cleanly."
