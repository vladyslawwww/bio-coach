#!/usr/bin/env bash
# Deterministic PostToolUse hook: immediately formats, lints, and runs arch-check on edited Swift files.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
payload="$(cat)"

file_path="$(python3 - "$payload" <<'PY'
import json, sys
raw = sys.argv[1] if len(sys.argv) > 1 else ""
try:
    data = json.loads(raw)
    ti = data.get("tool_input", {}) or {}
    print(ti.get("file_path") or ti.get("path") or "")
except Exception:
    print("")
PY
)"

if [[ -z "$file_path" || "$file_path" != *.swift || ! -f "$file_path" ]]; then
    exit 0
fi

cd "$REPO_ROOT"
./scripts/format.sh --fix "$file_path" >/dev/null 2>&1 || true
if ! output="$("$REPO_ROOT/scripts/lint.sh" "$file_path" 2>&1)"; then
    echo "Post-edit SwiftLint failure on $file_path:" >&2
    echo "$output" >&2
    exit 2
fi
if ! output="$("$REPO_ROOT/scripts/arch-check.sh" 2>&1)"; then
    echo "Post-edit architecture guardrail failure:" >&2
    echo "$output" >&2
    exit 2
fi
