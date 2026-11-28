#!/usr/bin/env bash
# Deterministic PreToolUse guardrail hook for Claude Code / compatible harnesses.
# Reads tool invocation JSON on stdin; exits 2 with a clear reason to block unsafe actions.
set -euo pipefail

payload="$(cat)"

python3 - "$payload" <<'PY'
import json
import re
import sys

raw = sys.argv[1] if len(sys.argv) > 1 else ""
if not raw.strip():
    sys.exit(0)

try:
    data = json.loads(raw)
except json.JSONDecodeError:
    sys.exit(0)

tool_name = data.get("tool_name", "")
tool_input = data.get("tool_input", {}) or {}

if tool_name in ("Write", "Edit"):
    path = str(tool_input.get("file_path") or tool_input.get("path") or "")
    if ".xcodeproj" in path:
        sys.stderr.write(
            "BLOCKED: Never edit .xcodeproj directly. Edit project.yml and run ./scripts/gen-xcode.sh.\n"
        )
        sys.exit(2)

if tool_name == "Bash":
    cmd = str(tool_input.get("command") or "")
    blocked_patterns = [
        (r"\bpkill\s+-f\b", "Never kill processes by pattern (`pkill -f`). Kill only explicit child PIDs."),
        (r"git\s+push\s+.*(--force|-f)\b", "Force-pushing is blocked by repo guardrails."),
        (r"git\s+push\s+\S+\s+(main|develop)\b", "Never push directly to protected branches (`main`/`develop`). Open a PR instead."),
        (r"git\s+commit\s+.*--no-verify\b", "Never bypass git hooks with --no-verify."),
        (r"rm\s+-rf\s+(/|~|\$HOME|\.\.)", "Destructive rm -rf outside workspace is blocked."),
    ]
    for pattern, reason in blocked_patterns:
        if re.search(pattern, cmd):
            sys.stderr.write(f"BLOCKED: {reason}\n")
            sys.exit(2)

sys.exit(0)
PY
