## Linked issue

Closes #

## Summary

<!-- Concrete, unslopped summary of what changed and why. -->

## Mandatory acceptance criteria proof

| AC | Behavioral proof (test name, property, or capture) | Result |
| --- | --- | --- |
| AC-1 | | pass |

## Proof it works (verification pyramid)

- [ ] `./scripts/check.sh --changed` passed locally (config, arch, unslop, format, lint, typecheck, tests)
- [ ] `./scripts/mutation-test.sh` passed (>= 80% kill score) for domain/analytics/sync/coach changes
- [ ] Tests verify behavior at public seams with zero tautological assertions
- [ ] Commits are atomic (one logical change each) and unslopped
- [ ] No `.xcodeproj` files committed (`project.yml` updated if needed)

## Hit every surface checklist

Mark every surface as handled or explicitly `N/A (reason)`:

- [ ] **Domain and analytics (`BioCoachDomain` / `BioCoachAnalytics`):**
- [ ] **iOS (`Apps/BioCoachIOS`, Dynamic Type, Dark Mode, <=2-tap ADHD capture):**
- [ ] **Apple Watch (`Apps/BioCoachWatch`):**
- [ ] **Sync and deduplication (`BioCoachSync`, HealthKit / Fitatu):**
- [ ] **BYO-Sub and privacy (`BioCoachCoach`, offline fallback + PII redaction):**
- [ ] **Reverse states (edit / undo / delete):**
- [ ] **Docs and glossary (`GLOSSARY.md`, `docs/`):**
