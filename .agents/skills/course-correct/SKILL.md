---
name: course-correct
description: Triggered whenever the owner corrects an agent mistake or redirects behavior. Analyzes root cause and encodes the fix at the strongest possible rung of Lauren Tan's Trust Pyramid.
---

# Course correct (turn owner feedback into permanent rules)

Whenever the owner corrects you ("never do X", "always check Y", "you missed Z"), do not merely apologize and fix the one instance. Permanently prevent any future agent (including small models) from repeating it.

## Procedure

1. **Diagnose root cause:** Why did the mistake happen? Missing type invariant, missing lint/arch/symbol check, missing behavioral/regression/formal test, missing ADR, or ambiguous doc?
2. **Choose the strongest rung on Lauren Tan's Trust Pyramid (`docs/trust-pyramid.md`):**
   - **Layer 1 (Always prefer):** Make the invalid state uncompileable in Swift 6, add a rule to `monorepo.json`, `.swiftlint.yml`, `scripts/arch-check.sh`, `scripts/symbol-check.sh`, `scripts/unslop-check.sh`, or `.claude/hooks/pre-tool-guard.sh`.
   - **Layer 2 (Next best):** Add a failing-first regression test, property invariant, formal TLA+ invariant, or CI workflow guard.
   - **Layer 3 (Last resort, judgment only):** Record a concise ADR (`record-adr`) or add one crisp bullet in the relevant package `AGENTS.md` (staying within `.agents/context-budget.json`).
3. **Log the correction:** Record it in `.agents/harness/friction-log.tsv` via:
   ```bash
   ./scripts/harness-feedback.sh log \
     --harness "<harness>" \
     --category "user-correction" \
     --friction "<what went wrong>" \
     --cause "<root cause>" \
     --layer "<layer1-lint|layer1-script|layer2-tests|layer3-adr>"
   ```
4. **Implement and prove the new guard:** Verify that `./scripts/check.sh --changed` catches the bad pattern and passes on the fixed code.
5. **Commit cleanly:** Commit the permanent guard as its own atomic commit (`chore(harness): ...` or `docs(adr): ...`) and mark the friction row with `./scripts/harness-feedback.sh resolve`.
