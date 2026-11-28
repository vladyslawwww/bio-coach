---
name: show-me-your-work
description: Maintain a concise TSV decision trail for long-running or multi-phase autonomous runs so humans and incoming agents can audit what was decided, why, and on what evidence.
---

# Show me your work

Adapted from Lauren Tan's `pstack/show-me-your-work` skill. Use for multi-phase or autonomous issue work where a human reviews after stepping away.

## Format

Keep a local append-only TSV file at `.agents/artifacts/issue-<N>/decisions.tsv` (gitignored by default; summarize key rows in the PR or `<!-- AGENT-HANDOFF -->` comment when reviewers need the trail):

```tsv
ts	phase	decision	why	evidence	result
```

- **ts:** UTC ISO8601 timestamp.
- **phase:** `research`, `plan`, `implement`, `verify`, or `ship`.
- **decision:** One plain-language line stating what changed or was chosen.
- **why:** Concrete reason in plain words (no jargon tags, apply `unslop`).
- **evidence:** Commit SHA, `file:line`, test filter, or script output path. Never prose.
- **result:** Concrete state (`tests green`, `mutation 92%`, `reverted`, `blocked`).

## Rules

1. Log decision points, pivots, reverts, blockers, and verified milestones. Skip trivial file reads.
2. Append only. If a call turns out wrong, append a new row noting the revert and trigger.
3. Audit every row against actual git commits and command results before handing back. Cut any unverified claim.
