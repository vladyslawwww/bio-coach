# Bio-Coach documentation

Every document in this repository is checked by `./scripts/unslop-check.sh --repo`. The technical architecture and symbol diagrams in `docs/architecture/generated-map.md` are generated deterministically from source code by `./scripts/gen-docs.sh` and checked for drift in pre-commit and CI.

## Reading order

### For human contributors and reviewers
1. [../README.md](../README.md): Project overview, five motivating pillars, and quickstart.
2. [getting-started.md](getting-started.md): Local macOS setup, Xcode Simulator setup, and how to configure your own AI agent.
3. [architecture/generated-map.md](architecture/generated-map.md): Always-up-to-date Mermaid diagrams of the monorepo DAG, data flow, formal state machine, and live public symbol table.
4. [../SCOPE.md](../SCOPE.md) and [../GLOSSARY.md](../GLOSSARY.md): Product boundaries and exact domain terms.
5. [gitops-workflow.md](gitops-workflow.md): Two-branch GitOps (`develop` experimental -> `main` stable), PR rulesets, and SemVer releases.
6. [decisions/README.md](decisions/README.md): Index of Architecture Decision Records (ADRs).

### For agent engineering and quality gates
1. [../AGENTS.md](../AGENTS.md): Canonical concise root instruction file (and package-local `AGENTS.md` files).
2. [trust-pyramid.md](trust-pyramid.md): Lauren Tan's inverse trust pyramid mapped to Bio-Coach's deterministic checks.
3. [testing-guide.md](testing-guide.md): Behavior-over-implementation TDD, property tests, mutation testing, and anti-tautology rules.
4. [agent-principles.md](agent-principles.md): Maintainability and anti-shortcut engineering principles.
5. [harness-compatibility.md](harness-compatibility.md): OpenCode, Codex, Antigravity, Claude Code, and T3 Code setup matrix.
6. [app-verification.md](app-verification.md): Booting and clicking through `BioCoachIOS` on the iOS Simulator.
7. [pipeline-synthesis.md](pipeline-synthesis.md): How Dex Horthy, Lauren Tan, Matt Pocock, and Theo Browne workflows combine here.
