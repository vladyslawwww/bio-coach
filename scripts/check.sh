#!/usr/bin/env bash
# Master deterministic verification gate for Bio-Coach (Agent Trust Pyramid Layers 1 + 2).
# Usage:
#   ./scripts/check.sh --changed   (fast agent gate: config, arch, unslop, format, lint, typecheck, tests)
#   ./scripts/check.sh --all       (full CI gate: adds mutation testing and XcodeGen verification)
#   VERBOSE=1 ./scripts/check.sh --all
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

mode="changed"
for arg in "$@"; do
    case "$arg" in
        --all) mode="all" ;;
        --changed) mode="changed" ;;
        --verbose) export VERBOSE=1 ;;
        *)
            printf "Unknown flag: %s\nUsage: %s [--changed|--all] [--verbose]\n" "$arg" "$0" >&2
            exit 1
            ;;
    esac
done

cd "$REPO_ROOT"

run_silent_check "agent-config" "$REPO_ROOT/scripts/check-agent-config.sh"
run_silent_check "arch-check" "$REPO_ROOT/scripts/arch-check.sh"
run_silent_check "unslop" "$REPO_ROOT/scripts/unslop-check.sh" --repo
run_silent_check "swiftformat" "$REPO_ROOT/scripts/format.sh" --check
run_silent_check "swiftlint" "$REPO_ROOT/scripts/lint.sh"
run_silent_check "typecheck" "$REPO_ROOT/scripts/typecheck.sh"
run_silent_check "swift-test" "$REPO_ROOT/scripts/test.sh"

if [[ "$mode" == "all" ]]; then
    run_silent_check "mutation-test" "$REPO_ROOT/scripts/mutation-test.sh" --min-score 80 --max-mutants 24
    run_silent_check "xcodegen" "$REPO_ROOT/scripts/gen-xcode.sh"
fi

printf "All %s checks passed.\n" "$mode"
