#!/usr/bin/env bash
# Deterministic GitHub Issue coordination & handoff CLI for multi-agent work.
# Ensures any agent (large or small) can claim, pause, block, or submit an issue with zero lost state.
#
# Usage:
#   ./scripts/issue-handoff.sh claim  <issue-number> [--agent <name>]
#   ./scripts/issue-handoff.sh pause  <issue-number> --summary "..." --next "..." [--files "a,b"] [--agent <name>]
#   ./scripts/issue-handoff.sh block  <issue-number> --reason "..." [--agent <name>]
#   ./scripts/issue-handoff.sh review <issue-number> <pr-url> [--summary "..."] [--agent <name>]
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
require_cmd gh

if [[ $# -lt 2 ]]; then
    sed -n '2,10p' "$0" >&2
    exit 1
fi

action="$1"
issue_num="$2"
shift 2

agent_name="${AGENT_NAME:-agent}"
summary=""
next_step=""
reason=""
files=""
pr_url=""

if [[ "$action" == "review" && $# -gt 0 && "$1" != --* ]]; then
    pr_url="$1"
    shift
fi

while [[ $# -gt 0 ]]; do
    case "$1" in
        --agent) agent_name="$2"; shift 2 ;;
        --summary) summary="$2"; shift 2 ;;
        --next) next_step="$2"; shift 2 ;;
        --reason) reason="$2"; shift 2 ;;
        --files) files="$2"; shift 2 ;;
        *) printf "Unknown argument: %s\n" "$1" >&2; exit 1 ;;
    esac
done

branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo 'unknown')"
commit_sha="$(git rev-parse --short HEAD 2>/dev/null || echo 'none')"
timestamp="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

post_handoff() {
    local state_tag="$1"
    local body_details="$2"
    local comment
    comment="$(cat <<EOF
<!-- AGENT-HANDOFF -->
### Agent Handoff: \`${state_tag}\`

| Field | Value |
| --- | --- |
| **Agent** | \`${agent_name}\` |
| **Timestamp (UTC)** | \`${timestamp}\` |
| **Branch** | \`${branch}\` |
| **Commit** | \`${commit_sha}\` |
| **Touched Files** | ${files:-_none recorded_} |

${body_details}
EOF
)"
    gh issue comment "$issue_num" --body "$comment"
}

case "$action" in
    claim)
        gh issue edit "$issue_num" --remove-label "status:ready" --remove-label "status:blocked" --add-label "status:in-progress" >/dev/null 2>&1 || true
        post_handoff "CLAIMED" "Claimed issue #${issue_num}. Starting Research -> Plan -> Implement loop."
        ;;
    pause)
        if [[ -z "$summary" || -z "$next_step" ]]; then
            echo "ERROR: pause requires --summary and --next" >&2
            exit 1
        fi
        gh issue edit "$issue_num" --add-label "status:in-progress" --add-label "agent:claimable" >/dev/null 2>&1 || true
        post_handoff "READY_FOR_PICKUP" "**Completed:** ${summary}

**Exact Next Step:** ${next_step}"
        ;;
    block)
        if [[ -z "$reason" ]]; then
            echo "ERROR: block requires --reason" >&2
            exit 1
        fi
        gh issue edit "$issue_num" --remove-label "status:in-progress" --remove-label "status:ready" --add-label "status:blocked" >/dev/null 2>&1 || true
        post_handoff "BLOCKED" "**Blocker / Question:** ${reason}"
        ;;
    review)
        if [[ -z "$pr_url" ]]; then
            echo "ERROR: review requires <pr-url>" >&2
            exit 1
        fi
        gh issue edit "$issue_num" --remove-label "status:in-progress" --remove-label "agent:claimable" --add-label "status:in-review" >/dev/null 2>&1 || true
        post_handoff "IN_REVIEW" "**Pull Request:** ${pr_url}

**Summary:** ${summary:-Implementation verified with ./scripts/check.sh --changed and ready for review.}"
        ;;
    *)
        printf "Unknown action: %s (expected claim|pause|block|review)\n" "$action" >&2
        exit 1
        ;;
esac
