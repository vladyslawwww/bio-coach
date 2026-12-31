## Linked issue

Closes #

## Agent signature (mandatory)

Agent-Model:
Agent-Harness:

## Summary

<!-- Short, concrete, unslopped explanation of what changed in place of what. -->

## Mandatory acceptance criteria proof

| AC | Behavioral proof (test name, property, or capture) | Result |
| --- | --- | --- |
| AC-1 | | pass |

## Proof it works (verification pyramid)

- [ ] `./scripts/check.sh --changed` passed locally (same checks as CI, including security scan)
- [ ] `./scripts/mutation-test.sh` passed (>= 80% kill score) for domain/analytics/sync/coach changes
- [ ] Every commit is atomic, unslopped, points to an issue (`Refs #N`), and signed with `Agent-Model` + `Agent-Harness`
- [ ] Reviewer is a different model than `Agent-Model` above, or a declared fresh-context fallback (ADR-0006)
- [ ] No `.xcodeproj` files committed

## Hit every surface checklist

Mark every surface as handled or explicitly `N/A (reason)`:

- [ ] **Domain and analytics (`BioCoachDomain` / `BioCoachAnalytics`):**
- [ ] **iOS (`Apps/BioCoachIOS`, Apple HIG components, Dynamic Type, Dark Mode, AuDHD <=2-tap):**
- [ ] **Apple Watch (`Apps/BioCoachWatch`):**
- [ ] **Sync and deduplication (`BioCoachSync`, HealthKit / Fitatu):**
- [ ] **BYOK and privacy (`BioCoachCoach`, offline fallback + PII redaction):**
- [ ] **Reverse states (edit / undo / delete):**
- [ ] **Docs, briefs, and glossary (`docs/briefs/`, `GLOSSARY.md`):**
