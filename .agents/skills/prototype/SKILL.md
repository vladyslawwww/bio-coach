---
name: prototype
description: Build a throwaway prototype that answers one design question. Use to compare different layouts for a screen, or to feel out a state model or scoring rule before building it.
---

# Prototype

Adapted from [mattpocock/skills](https://github.com/mattpocock/skills) ([MIT](../../licenses/mattpocock-skills.txt)) for SwiftUI. A prototype is throwaway code that answers a question. Write the question first; it decides the shape.

## What should it look like?

1. Work on a throwaway branch, inside the real screen, with the real navigation and a launch scenario's data. An isolated mockup hides density problems.
2. Read `spindle-design-patterns`, then draft **three** variants that disagree about structure: a different hero, reading order or primary action. If two look alike, redo one with a constraint such as "no cards".
3. Put them behind one switch, in a file named `<Screen>Prototype.swift` inside `#if DEBUG`:

   ```swift
   #Preview("Today A: sentence first") { TodayPrototypeA(data: .populated) }
   #Preview("Today B: next action first") { TodayPrototypeB(data: .populated) }
   #Preview("Today C: week first") { TodayPrototypeC(data: .populated) }
   ```

   To compare on a simulator, select the variant with a DEBUG launch argument next to `--spindle-scenario`.
4. Capture each in light, dark and the largest accessibility text size, with empty and populated data. Show them side by side.
5. Ask which one, and which parts of the others to keep.

## Does this logic feel right?

1. Write the rule as a pure function or reducer, `(state, action) -> state`, with Foundation only. This part may survive.
2. Drive it with real sequences, including the awkward ones: a missed week, two sources for one workout, a time zone change, no data. Print the full state after each step.
3. For the owner, wrap it in one self-contained HTML file with a button per action and a few guided scenarios, in plain product words.

## Rules for both

- In-memory data only. No HealthKit, network, Keychain or persistence.
- No tests, no polish, no abstractions. Read-only unless the question is about writing.
- Never merge it. Rebuild the winner properly with `tdd`, then link the branch and record the answer in the issue.

Done when the question has a written answer and `develop` contains no prototype code.
