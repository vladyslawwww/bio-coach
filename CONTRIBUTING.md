# Contributing to Spindle

People and coding agents are both welcome, and both pass the same checks. New here? Watch the [demo](https://vladyslawwww.github.io/bio-coach/), then follow [getting started](docs/getting-started.md).

Changing a screen or any words people read? Start with the [design guide](docs/design/spindle.md). Readability comes before branding.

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
