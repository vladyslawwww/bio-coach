# Bio-Coach behavior-level feature map (regression sweep order)

Adapted from Lauren Tan's `poteto/verification-skill-example`. Keep each feature file behavior-level, scoped, and short enough for a UAT reviewer agent to execute without reading source code.

## Sweep order (top to bottom)

1. [dashboard.md](dashboard.md): Root scores, ADHD Quick Check-In, Undo reverse state, late-bedtime correlation alert, low-energy MVS prompt, offline mode, and sync error recovery.
2. [training.md](training.md): Full and MVS workout starts, set capture with RIR/MMC/tension, edit and undo, recovery feedback, persisted history, gym cost per visit, and keep-or-override next-session target.

## Conventions

- Every UI feature PR must update both `specs/feature-map.json` and the matching file in this folder in the same PR.
- Every file answers the same four questions: **What exists**, **How a user reaches it**, **How to drive it**, and **What usually lies**.
- Run `./scripts/verify-feature-map.sh` to validate zero drift and generate `.build/reports/feature-map-checklist.md`.
