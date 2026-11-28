---
name: update-deps
description: Safely update Homebrew dev tools (Brewfile), mise config, and SwiftPM dependencies with full verification and automatic rollback on failure.
---

# Update dependencies and dev tools

Use this skill whenever a tool, linter, XcodeGen version, or SwiftPM package needs an update.

## Procedure

1. **Inspect current state without mutating:**
   ```bash
   ./scripts/update-tools.sh --check
   ```
2. **Declare tool changes first:** Update `Brewfile` or `mise.toml` (for dev tools) or `Package.swift` (for SwiftPM libraries, respecting `monorepo.json` boundaries).
3. **Run the safe updater:**
   ```bash
   ./scripts/update-tools.sh --all
   ```
   The script updates Homebrew tools via `Brewfile`, refreshes `lefthook`, updates SwiftPM resolution, and runs `./scripts/check.sh --all`. If any gate fails, it automatically rolls back `Package.resolved`.
4. **Never silence new warnings or lint errors from a tool upgrade.** Fix the code cleanly, verify `./scripts/check.sh --all`, and commit the tool/dependency update as its own atomic commit (`build(deps): ...`).
