---
name: design-review
description: Review or simplify an existing Spindle screen for native quality, clarity, calm and accessibility. Use when a screen feels cluttered, loud, generic, confusing or web-like, or before shipping a UI change.
---

# Design review

Adapted from the native audit, distill, quieter and clarify guides in [impeccable](https://github.com/pbakaus/impeccable) ([Apache-2.0](../../licenses/impeccable.txt)), rewritten for SwiftUI and this repo.

Judge the running app, not only the code. Use `spindle-design-patterns` as the standard.

## 1. Look before you scan

Run the screen with a launch scenario (`verify-app`) and capture light, dark and the largest accessibility text size. Walk its main task as three people: someone new, someone mid-workout with one thumb, and someone using VoiceOver. Write down what slowed each one before running any tool, so the checklist does not become the review.

## 2. Score the screen

Score each 0 to 4 with one piece of evidence (screenshot or `file:line`). A dimension you could not check is "not checked", never a guess.

| Dimension | Look for |
| --- | --- |
| Clarity | The screen's one sentence, one primary action, honest states |
| Accessibility | Labels, reading order, 44 pt targets, Dynamic Type without clipping, contrast in both appearances, Reduce Motion |
| Native feel | System navigation and gestures, sheets used for tasks, SF Symbols, platform controls |
| Calm | Few competing weights, colours and motions; no nested cards |
| Identity | Passes the swap test in the signature guide |
| Performance | Work in `body`, unbounded lists, layout that jumps. Measure before claiming |

`./scripts/ui-slop-scan.sh` gives extra leads. Each hit is a question to check in context, not a finding: a sparkle is fine as Coach's icon and a finding when it decorates anything else, and a status dot is fine when a word or shape goes with it.

## 3. Report

List findings by severity: P0 blocks the task, P1 is hard to use or breaks a platform rule, P2 is an annoyance, P3 is polish. For each: location, effect on the user, fix. Keep P3 short. Name what works, so it survives the fix.

## 4. Fix, using the lens that matches

**Distill (too much).** Find the 20% that does the job. Remove repeated information, then combine, then move down a layer. Delete cards that only group what spacing can group. Never remove information needed for a decision: relocate it and list where it went.

**Quieten (too loud).** Keep one bold element and lower the rest. Prefer weight and space to colour. Drop decorative gradients, shadows and motion. Quiet is not grey on grey: the point of view must survive.

**Clarify (confusing words).** For each state decide the one fact needed now, the next action, and the tone. Use the same noun everywhere (`GLOSSARY.md`). Errors say what failed, why if known, and how to recover. Use `writing-for-interfaces` for longer copy work.

Fix tokens and shared components first, then the screen. Keep accessibility identifiers and frequently used controls where they are.

## 5. Verify

Repeat the same captures and the same three walks. Done when every P0 and P1 is fixed or has an issue, no control was lost, and the report says what was not checked.
