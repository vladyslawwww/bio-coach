## Linked issue

Closes #

## Agent signature (mandatory)

Agent-Model:
Agent-Harness:

## Repo friction (mandatory)

<!-- Did a rule, hook, gate, CI check or convention push you to a worse or less complete option? Never take it: fix
the repo. Write `none`, or what pushed you and the commit, PR or issue that fixes it. -->

Repo-Friction:

## Summary

<!-- Short, concrete, unslopped explanation of what changed in place of what. -->

## Mandatory acceptance criteria proof

| AC | Behavioral proof (test name, property, or capture) | Result |
| --- | --- | --- |
| AC-1 | | pass |

## Proof it works (verification pyramid)

- [ ] `./scripts/check.sh --changed` passed locally (same checks as CI, including security scan)
- [ ] `./scripts/mutation-test.sh --changed-since origin/develop` passed (>= 80% kill score) for domain/analytics/sync/clew changes
- [ ] Every commit is atomic, unslopped, points to an issue (`Refs #N`), and signed with `Agent-Model` + `Agent-Harness`
- [ ] Reviewer is a different model than `Agent-Model` above, or a declared fresh-context fallback (ADR-0006)
- [ ] No `.xcodeproj` files committed

## Hit every surface checklist

Mark every surface as handled or explicitly `N/A (reason)`:

- [ ] **Domain and analytics (`SpindleDomain` / `SpindleAnalytics`):**
- [ ] **iOS (`Apps/SpindleIOS`, Apple HIG components, Dynamic Type, Dark Mode, AuDHD <=2-tap):**
- [ ] **Apple Watch (`Apps/SpindleWatch`):**
- [ ] **Sync and deduplication (`SpindleSync`, HealthKit / Fitatu):**
- [ ] **BYOK and privacy (`SpindleClew`, offline fallback + PII redaction):**
- [ ] **Reverse states (edit / undo / delete):**
- [ ] **Docs, briefs, and glossary (`docs/briefs/`, `GLOSSARY.md`):**
