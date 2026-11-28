#!/usr/bin/env bash
# Deterministic Stop hook: prevents an agent from ending a turn while Swift changes fail checks.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO_ROOT"

# Only enforce if Swift files, Package.swift, or project.yml were modified in the working tree.
changed="$(git status --porcelain | awk '{print $2}' | grep -E '(\.swift$|Package\.swift$|project\.yml$)' || true)"
if [[ -z "$changed" ]]; then
    exit 0
fi

if ! output="$("$REPO_ROOT/scripts/check.sh" --changed 2>&1)"; then
    echo "Cannot finish turn: deterministic verification failed." >&2
    echo "$output" >&2
    exit 2
fi
