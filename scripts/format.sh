#!/usr/bin/env bash
# Deterministic SwiftFormat wrapper (--check or --fix).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
require_cmd swiftformat

mode="check"
if [[ "${1:-}" == "--fix" ]]; then
    mode="fix"
    shift
elif [[ "${1:-}" == "--check" ]]; then
    mode="check"
    shift
fi

targets=("$@")
if [[ ${#targets[@]} -eq 0 ]]; then
    targets=("$REPO_ROOT/Packages" "$REPO_ROOT/Apps" "$REPO_ROOT/Package.swift")
fi

if [[ "$mode" == "fix" ]]; then
    swiftformat --config "$REPO_ROOT/.swiftformat" "${targets[@]}"
else
    swiftformat --lint --config "$REPO_ROOT/.swiftformat" "${targets[@]}"
fi
