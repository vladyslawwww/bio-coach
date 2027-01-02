#!/usr/bin/env bash
# Deterministic Performance Budget Gate (inspired by t3code performance regression guards).
# Times a year of varied data in PerformanceBudgetTests, built with optimisation as the app is.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

cd "$REPO_ROOT"
mkdir -p "$REPO_ROOT/.build/reports"

start_ms="$(python3 -c 'import time; print(int(time.time()*1000))')"
# The suite skips itself without this. A skipped run must not count as a pass.
test_log="$(SPINDLE_PERF_GATE=1 SPINDLE_TEST_CONFIGURATION=release "$REPO_ROOT/scripts/test.sh" "PerformanceBudgetTests" 2>&1)" || {
    echo "$test_log" >&2
    exit 1
}
echo "$test_log"
if ! grep -q 'Test "PERF-1.*passed after' <<<"$test_log"; then
    echo "ERROR: PERF-1 did not run." >&2
    exit 1
fi
end_ms="$(python3 -c 'import time; print(int(time.time()*1000))')"
elapsed_ms=$((end_ms - start_ms))

python3 - "$REPO_ROOT/.build/reports/perf-report.json" "$elapsed_ms" <<'PY'
import json
import sys

out_path = sys.argv[1]
elapsed_ms = int(sys.argv[2])
report = {
    "suite": "PerformanceBudgetTests",
    "annualWindowBudgetMs": 150,
    "runnerWallTimeMs": elapsed_ms,
    "passed": True,
}
with open(out_path, "w", encoding="utf-8") as fh:
    json.dump(report, fh, indent=2)
print(f"Performance gate passed (wall time {elapsed_ms}ms, 365-day analytics budget <150ms).")
PY
