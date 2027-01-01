---
name: tdd
description: Strict vertical-slice Red-Green TDD and Spec-Driven Development workflow using Swift Testing (`import Testing`), property tests, and mutation checks.
---

# Spec-driven vertical-slice TDD

Combines Matt Pocock's seam-based vertical TDD, Lauren Tan's selective verification, and Theo Browne's test hygiene rules. Read `docs/testing-guide.md` and `GLOSSARY.md` before writing tests.

## Rules of the loop

1. **Agree on public seams first.** Test through public interfaces only. Never test private helpers or mock internal modules. Mock only at system boundaries (`HealthDataSourceProtocol`, `ClewProviderProtocol`, `SecretStoreProtocol`, `InMemoryHealthSnapshotRepository`).
2. **Work one vertical slice (one AC) at a time.** Pick one Acceptance Criterion (`AC-N`) from the GitHub Issue. Do not write all tests upfront horizontally.
3. **Red first.** Write the smallest focused behavioral test (unit, integration, regression, or property test via `SpindleTestSupport`) referencing `AC-N`. Run `./scripts/test.sh <Filter>` and verify it fails for the right reason.
4. **Green with minimal code.** Write only the Swift 6 code required to pass the failing test. Do not add speculative helpers.
5. **Avoid tautological and low-value tests.**
   - Expected values must come from independent worked examples, spec literals, or mathematical invariants, never by re-running the production formula.
   - Skip tests for things Swift 6 types already guarantee (memberwise init storage, raw enum strings, static copy).
   - Test at the lowest layer that catches the bug. Extend existing suites before creating new files.
   - Never use `Task.sleep`, polling loops, or wall-clock `Date()` in tests.
6. **Commit each green verifiable unit.** Once an AC passes `./scripts/check.sh --changed`, make one atomic, unslopped commit before starting the next slice.
7. **Prove strength with mutation testing.** Run `./scripts/mutation-test.sh --changed-since origin/develop` before shipping core domain, analytics, sync, or privacy changes. Fix any surviving mutant caused by weak assertions.
