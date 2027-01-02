# Spindle behavior-level feature map (regression sweep order)

Adapted from Lauren Tan's `poteto/verification-skill-example`. Keep each feature file behavior-level, scoped, and short enough for a UAT reviewer agent to execute without reading source code.

## Sweep order (top to bottom)

1. [day.md](day.md): Next step, five labelled pillars, today's list with undo, and Everything.
2. [training.md](training.md): Starting from a routine or an exercise, logging, editing and undoing sets, rest timer, short sessions and other days.
3. [clew.md](clew.md): Chat, replies with charts, pause and resume, drafts and settings.
4. [food.md](food.md): Scanning, search, typing, cooking, correcting, nutrients and Fitatu import.
5. [health.md](health.md): Readings, quick logs and Apple Health.

## Conventions

- Every UI feature PR must update both `specs/feature-map.json` and the matching file in this folder in the same PR.
- Every file says how to reach the feature, how to drive it and what usually lies.
- Run `./scripts/verify-feature-map.sh` to validate zero drift and generate `.build/reports/feature-map-checklist.md`.
