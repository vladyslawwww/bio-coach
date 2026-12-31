# Cross-harness compatibility guide

Bio-Coach uses a single canonical instruction and skill architecture so agents behave identically across **OpenCode**, **Codex**, **Antigravity**, **Claude Code**, and **T3 Code**.

## Canonical sources and symlinks

| Harness | Instruction file read | Skills path | Guardrail hooks / permissions |
| --- | --- | --- | --- |
| **Canonical** | `AGENTS.md` + `Packages/*/AGENTS.md` | `.agents/skills/` | `lefthook.yml`, `scripts/check.sh` |
| **OpenCode** | `opencode.json` (`instructions: ["AGENTS.md", ...]`) | `.opencode/skills` -> `../.agents/skills` | `opencode.json` bash/edit deny rules |
| **Codex** | `AGENTS.md` + `.codex/config.toml` | `.codex/skills` -> `../.agents/skills` | `lefthook.yml` + `scripts/check.sh` |
| **Antigravity** | `AGENTS.md` + `.agent/rules/biocoach.md` | `.agent/skills` -> `../.agents/skills` | `lefthook.yml` + `scripts/check.sh` |
| **Claude Code** | `CLAUDE.md` (`@AGENTS.md`) | `.claude/skills` -> `../.agents/skills` | `.claude/settings.json` (`PreToolUse`, `PostToolUse`, `Stop`) |
| **T3 Code** | `AGENTS.md` | `.agents/skills/` | `lefthook.yml` + `device_open` / `agent-device` + `pull_request_*` |

## Drift prevention

`./scripts/check-agent-config.sh` runs on every commit and CI job to verify:
- `CLAUDE.md` equals `@AGENTS.md`.
- `.claude/skills`, `.opencode/skills`, `.codex/skills`, and `.agent/skills` all symlink to `../.agents/skills`.
- Third-party skills are pinned in `.agents/vendored-skills.json` and hash-checked by `./scripts/vendored-skills.sh`. Change the commit, run `--update <name>`, then read the diff.
- Apple's Xcode skills have no redistribution licence, so `./scripts/vendored-skills.sh --install-apple` copies them to your user folders instead of the repo.
- `./scripts/ui-slop-scan.sh` runs a pinned UI detector on demand for the `design-review` skill.
- `opencode.json`, `.claude/settings.json`, `monorepo.json`, `.agents/context-budget.json`, and `.github/labels.json` are valid JSON.
- Every skill folder has valid YAML frontmatter matching its directory name.
- Every package and app in `monorepo.json` has a local `AGENTS.md` within `.agents/context-budget.json`.
