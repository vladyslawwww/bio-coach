---
name: record-adr
description: Record durable architectural or owner product decisions as concise ADRs under docs/decisions/ without creating ADR spam for trivial changes.
---

# Record ADR

ADRs explain past choices and bind nobody. Override one without approval when a better option or need appears, and update it in the same PR. If a new ADR replaces an old one, delete the old file and its index row. Write one when the reason for a choice would otherwise be lost. Follow the threshold in `docs/decisions/README.md`.

## Decision filter (avoid ADR spam)

- **Write an ADR for:** New modules or layer boundaries (`monorepo.json`), persistence/sync/privacy/BYO-Sub changes, new third-party dependencies, GitOps/release changes, or owner decisions whose reason is not obvious from the code.
- **Skip an ADR for:** Routine feature slices, UI tweaks, bug fixes, test additions, or formatting changes.

## Procedure

1. Read `docs/decisions/README.md` to pick the next sequential number (`ADR-000N-<kebab-slug>.md`).
2. Write a short, unslopped ADR (target under 45 lines) with:
   - Status, Date, Decided by
   - Context (2 to 4 sentences)
   - Decision (concrete numbered points)
   - Alternatives rejected (and why)
   - Consequences
3. Add one row to the index table in `docs/decisions/README.md`.
4. Verify with `./scripts/unslop-check.sh --repo` and commit as `docs(adr): record ADR-000N <short title>`.
