#!/usr/bin/env bash
# Agentic Harness Feedback Loop CLI.
# Lets any agent (OpenCode, Codex, Antigravity, Claude Code, T3 Code) log environment friction,
# promote recurring friction into Layer 1/2 mechanical checks, and audit open harness gaps.
#
# Usage:
#   ./scripts/harness-feedback.sh log --harness <name> --category <cat> --friction "..." --cause "..." --layer <layer1-script|layer1-lint|layer2-tests|layer3-docs>
#   ./scripts/harness-feedback.sh resolve --line <row-number> --commit <sha>
#   ./scripts/harness-feedback.sh audit
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

LOG_FILE="$REPO_ROOT/.agents/harness/friction-log.tsv"
mkdir -p "$(dirname "$LOG_FILE")"
if [[ ! -f "$LOG_FILE" ]]; then
    printf "ts\tharness\tcategory\tfriction\troot_cause\tproposed_layer\tstatus\tresolution_commit\n" > "$LOG_FILE"
fi

action="${1:-audit}"
shift || true

sanitize() {
    printf "%s" "$1" | tr '\t\r\n' '   ' | sed -E 's/^[=+@-]/'\''&/'
}

case "$action" in
    log)
        harness="${AGENT_HARNESS:-unknown}"
        category="general"
        friction=""
        cause=""
        layer="layer1-script"
        while [[ $# -gt 0 ]]; do
            case "$1" in
                --harness) harness="$2"; shift 2 ;;
                --category) category="$2"; shift 2 ;;
                --friction) friction="$2"; shift 2 ;;
                --cause) cause="$2"; shift 2 ;;
                --layer) layer="$2"; shift 2 ;;
                *) printf "Unknown flag: %s\n" "$1" >&2; exit 1 ;;
            esac
        done
        if [[ -z "$friction" || -z "$cause" ]]; then
            echo "ERROR: log requires --friction and --cause" >&2
            exit 1
        fi
        ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
        printf "%s\t%s\t%s\t%s\t%s\t%s\topen\t-\n" \
            "$ts" "$(sanitize "$harness")" "$(sanitize "$category")" \
            "$(sanitize "$friction")" "$(sanitize "$cause")" "$(sanitize "$layer")" >> "$LOG_FILE"
        echo "Logged harness friction to .agents/harness/friction-log.tsv"
        ;;
    audit)
        python3 - "$LOG_FILE" <<'PY'
import csv
import sys

with open(sys.argv[1], "r", encoding="utf-8") as fh:
    rows = list(csv.DictReader(fh, delimiter="\t"))

open_rows = [r for r in rows if r.get("status") != "resolved"]
print(f"Harness friction log: {len(rows)} total entries, {len(open_rows)} open, {len(rows) - len(open_rows)} resolved.")
for idx, r in enumerate(open_rows, start=1):
    print(f"  [OPEN #{idx}] ({r['harness']}/{r['category']}) {r['friction']} -> target: {r['proposed_layer']}")
PY
        ;;
    *)
        printf "Unknown action: %s (expected log|audit)\n" "$action" >&2
        exit 1
        ;;
esac
