# Testing guide and verification philosophy

Spindle combines Matt Pocock's vertical-slice seam TDD, Lauren Tan's selective verification discipline, and Theo Browne's `t3code` test hygiene rules. Not every test is worth writing. Prefer no test over a bad test.

## Core rules

1. **Test behavior at public seams, never implementation details.**
   Tests read like specifications ("late bedtime after 23:00 raises next-day gym skip rate") and call public APIs only. Do not test private methods, do not assert internal call counts or call order, and do not use `@testable import` unless an explicit `// WHITEBOX: <reason>` comment justifies it.
2. **Never write tautological tests.**
   A tautological test recomputes the expected value using the same formula as the production code, so it passes even when the formula is wrong. Expected values must come from an independent worked example, a spec literal, or a mathematical property invariant. `./scripts/mutation-test.sh` catches tautological tests mechanically by verifying that mutating operators causes tests to fail.
3. **Skip tests that add no signal.**
   Do not write tests for things Swift 6 already guarantees (struct memberwise init assignments, enum raw values, one assertion per constant or `switch` case), static SwiftUI copy/padding, or mock-call mirrors.
4. **Test at one layer: the lowest layer that catches the bug.**
   Do not repeat the same domain invariant assertion in domain tests, analytics tests, and UI tests. Extend an existing suite or table before adding a new test file.
5. **Mock only at system boundaries.**
   Mock `HealthDataSourceProtocol`, `ClewProviderProtocol`, `SecretStoreProtocol`, or use `InMemoryHealthSnapshotRepository`. Never mock your own domain or analytics structs.
6. **Zero flaky waits or wall clocks.**
   `Task.sleep`, `Thread.sleep`, polling loops, and `Date()` inside `Tests/` are banned by `.swiftlint.yml`. Always inject fixed epoch dates like `Date(timeIntervalSince1970: 1_760_000_000)`. Any disabled test requires `// quarantine: #<issue> <reason>` on the line above `@Test`.

## The six test layers in Spindle

| Layer | Where it lives | When to write it |
| --- | --- | --- |
| **Unit tests** | `Packages/*/Tests/*Tests.swift` | Core domain validation, scoring math, deduplication, and redaction at public seams. |
| **Property tests (Hypothesis-style)** | `Packages/*/Tests/*PropertyTests.swift` using `SpindleTestSupport` | Universal invariants: bounds (`0...100`), monotonicity, idempotency (`merge(merge(x)) == merge(x)`), non-leakage. |
| **Integration tests** | `Packages/SpindleClew/Tests/SpindleClewTests/PipelineIntegrationTests.swift` | Multi-module vertical flows (`Sync -> Persistence -> Analytics -> Clew`) without mocking internal packages. |
| **Interface tests** | `Apps/SpindleIOS/Tests/Interface`, run with `./scripts/test-interface.sh` | Only what iOS itself starts, such as a tap on a real notification. CI runs them on a simulator. |
| **Regression tests** | Next to the affected module's test suite | Mandatory failing-first test for every logic, sync, or state bug before fixing production code. |
| **Mutation tests** | `./scripts/mutation-test.sh` | Runs automatically in `--all` / CI to verify tests kill real logic mutations (>= 80% kill score). |

## Spec-driven TDD and mandatory acceptance criteria

1. Every `type:slice` GitHub Issue defines numbered Acceptance Criteria (`AC-1`, `AC-2`, ...).
2. Work vertically, one slice at a time: pick one AC, write one failing test naming the AC (Red), write the smallest Swift 6 code to pass it (Green), verify `./scripts/test.sh`, then move to the next AC. Never write all tests upfront horizontally.
3. Refactor only after tests are green, then run `./scripts/check.sh --changed`.
4. Before shipping a PR, every AC checkbox in the linked issue must have passing executable proof or an explicit visual/script verification note when unit tests do not apply (such as pure SwiftUI visual spacing fixes).
