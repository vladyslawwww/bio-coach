---
name: diagnosing-bugs
description: Diagnosis loop for bugs, flaky tests and performance regressions. Use when something is broken, crashing, wrong or slow and the cause is not already proven.
---

# Diagnosing bugs

Adapted from [mattpocock/skills](https://github.com/mattpocock/skills) ([MIT](../../licenses/mattpocock-skills.txt)) for this repo. Never put health data, keys or prompts from a real device into output or fixtures.

## 1. Build a red loop

Get one command that fails because of **this** bug. Use the first that fits:

1. A Swift Testing case at the public seam: `./scripts/test.sh <Filter>`.
2. A captured provider or HealthKit payload, scrubbed, replayed through the decoder or sync code.
3. A property test with many seeds (`BioCoachTestSupport`) for "sometimes wrong".
4. A launch scenario plus `agent-device` steps for a UI bug (`verify-app`).
5. `git bisect run` when it worked before.

Tighten it: seconds, not minutes; fixed clock, calendar, time zone and seed; assert the reported symptom, not "did not crash". For a flaky bug, raise the failure rate until it is reliable.

Done when you have run the command and seen the reported symptom. If you cannot get there, stop, list what you tried and ask for the missing evidence. Do not start on theories.

## 2. Minimise

Remove inputs, data and steps one at a time while it stays red. Done when removing anything else makes it pass.

## 3. Hypothesise

Write three to five ranked causes, each with a prediction: "if X, then changing Y makes it pass". Drop any without a prediction.

## 4. Probe

Change one thing per run. Prefer a breakpoint over logging. Tag temporary logs with one unique prefix so they can be removed with a single search. For slowness, measure first (`xctrace`, `./scripts/perf-gate.sh`), then change.

Usual suspects here: day boundaries and time zones, duplicate records from two sources, missing data treated as zero, stale `@State` after a store update, main-actor hops, undo that skips persistence.

## 5. Fix

Turn the minimal case into a failing test first (`tdd`), then fix, then rerun the original loop. If no seam can hold the test, that is a finding: report it.

## 6. Finish

Remove tagged logs and harnesses. State the proven cause in the commit. If a check could have caught it, run `course-correct`.
