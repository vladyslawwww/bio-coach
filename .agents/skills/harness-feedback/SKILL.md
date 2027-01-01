---
name: harness-feedback
description: Agentic harness feedback loop. Log environment friction, promote recurring issues into deterministic Layer 1/2 checks or scripts, and verify improvements across all supported harnesses.
---

# Harness feedback loop

Treat the agent environment (scripts, hooks, linters, skills, CI, and dev tools) as a first-class engineered product. Whenever you hit friction, improve the harness so the next agent never hits it again.

## Procedure

1. **Log the friction immediately:**
   ```bash
   ./scripts/harness-feedback.sh log \
     --harness "<opencode|codex|antigravity|claude|t3code>" \
     --category "<lint|testing|build|simulator|tools|docs>" \
     --friction "Concrete symptom" \
     --cause "Root cause" \
     --layer "<layer1-script|layer1-lint|layer2-tests|layer3-docs>"
   ```
2. **Pick the strongest rung of the Trust Pyramid (`docs/trust-pyramid.md`):**
   - Prefer a compiler invariant, `monorepo.json` rule, `.swiftlint.yml` rule, or script fix over adding prose to `AGENTS.md`.
   - Keep `AGENTS.md` inside `.agents/context-budget.json`.
3. **Verify across all checks:** Run `./scripts/check.sh --all` (including `check-agent-config.sh` and `context-budget.sh`).
4. **Commit the harness improvement separately:** Make one atomic commit (`chore(harness): ...`) and mark the entry with `./scripts/harness-feedback.sh resolve --entry <number from audit> --commit <sha or #PR>`.
5. **Audit regularly:** Run `./scripts/harness-feedback.sh audit` at the start of maintenance sessions to close open friction items.
