# Contributing to Bio-Coach (Humans & Coding Agents)

Bio-Coach uses an agent-first, deterministic engineering pipeline. Every contribution, whether authored by a human, a frontier model, or a small fast model, must pass the exact same mechanical gates.

## Workflow: Idea -> Shipped PR

1. **Check Scope & Vocabulary:** Read [SCOPE.md](SCOPE.md) and [GLOSSARY.md](GLOSSARY.md).
2. **Grill -> Spec -> Vertical Slices:** Turn feature ideas into a `type:spec` GitHub Issue, then slice it into independently testable `type:slice` issues labeled `status:ready` + `agent:claimable`.
3. **Claim an Issue:**
   ```bash
   ./scripts/issue-handoff.sh claim <issue-number>
   ```
   Always read the latest `<!-- AGENT-HANDOFF -->` comment on the issue before writing code.
4. **Research -> Plan -> Implement (RPI) with TDD:**
   - Research affected modules and their local `AGENTS.md` files.
   - Write a concise plan in `.agents/artifacts/issue-<N>/plan.md`.
   - Write failing Swift Testing specs first (`Packages/*/Tests/`), then the minimal implementation.
5. **Deterministic Gate:**
   ```bash
   ./scripts/check.sh --changed
   ```
   Git `pre-commit` and `pre-push` hooks (`lefthook.yml`) enforce formatting (`SwiftFormat`), strict linting (`SwiftLint`), architectural layer boundaries (`arch-check.sh`), agent config sync (`check-agent-config.sh`), and unit tests.
6. **Handoff or Open PR:**
   - If pausing mid-issue, run `./scripts/issue-handoff.sh pause <issue-number>` with exact branch, commit SHA, completed criteria, and next step.
   - When complete, open a PR using `.github/pull_request_template.md`, link `Closes #<issue-number>`, and complete the **Hit Every Surface** checklist.
