---
name: grill-me
description: Relentlessly interview the user about a feature idea to resolve every product, ADHD UX, data-sync, and architectural decision before writing a spec or code.
disable-model-invocation: true
---

# Grill Me (Pre-Spec Design Interview)

Adapted from Matt Pocock's `/grill-me` workflow for Bio-Coach.

## Procedure
1. Read `SCOPE.md`, `GLOSSARY.md`, and `docs/architecture/00-overview.md` first so you never ask questions the codebase already answers.
2. Walk systematically through every unresolved branch of the idea:
   - **ADHD UX:** How many taps? What happens on low-energy days (Minimum Viable Session)? Is there any shame-inducing copy?
   - **Data Sources & Deduplication:** Apple HealthKit, Watch, Fitatu, or manual input? How are conflicts merged?
   - **Offline & Reverse States:** Does it work 100% offline? How does the user edit, undo, or delete?
   - **Privacy & BYO-Sub:** Does any data leave the device? Must it pass through `PrivacyRedactor`?
   - **Surfaces:** iPhone, Apple Watch, MacBridge, Widgets, Live Activities?
3. Ask focused, concrete questions (1 to 3 at a time) with a recommended option for each.
4. Do NOT write code during this skill. Stop once every branch is resolved and recommend running `to-spec`.
