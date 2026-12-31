---
name: writing-for-agents
description: How to write documents agents follow reliably. Use when creating or editing a skill, AGENTS.md, CLAUDE.md or a prompt, including Coach's system prompt.
---

# Writing for agents

Adapted from [mattpocock/skills](https://github.com/mattpocock/skills) ([MIT](../../licenses/mattpocock-skills.txt)). The goal is the same process every run, in the fewest always-loaded words.

## Where text lives

| Place | Cost | Put here |
| --- | --- | --- |
| Root `AGENTS.md` (6,000-byte cap) | Every turn, every agent | Hard bans and pointers |
| Module `AGENTS.md` (1,200-byte cap) | Every edit in the module | Rules true only there |
| Skill `description` | Every turn | What it is and when to open it |
| `SKILL.md` body | When opened | Steps and rules every run needs |
| `references/*.md` | When pointed to | Detail only some runs need |
| Script or lint rule | None | Anything a machine can check |

Prefer the lowest row that works. A rule that keeps being broken moves to a check through `course-correct`, not into bolder text.

## Pointers

A pointer's wording decides whether the material is read. Put the key term first, name each distinct trigger once, and drop synonyms. If a must-read file is being skipped, sharpen its pointer before copying its content inline.

## Steps

End every step with a condition the agent can check: "every changed screen captured in dark mode", not "review the screens". Vague endings cause early stopping. If later steps tempt the agent to rush, split the document at a real handoff.

## Wording

- State the target behaviour. Reserve prohibitions for hard limits, and pair each with what to do instead.
- Use one established term per idea and repeat it exactly (`GLOSSARY.md`).
- Keep a rule, its reason and its exception together.
- Give the reason when a rule looks arbitrary, so it is applied sensibly at the edges.

## Pruning

- One home per meaning. Link to it from elsewhere.
- Do not restate what a command or config already shows. Record what cannot be looked up: the unwritten convention, the reason, the trap.
- Delete any sentence that would not change the agent's behaviour.

## Repo mechanics

- `name:` equals the folder name and `description:` is not empty (`./scripts/check-agent-config.sh`).
- `disable-model-invocation: true` for skills only a person should start. Their descriptions then cost nothing.
- One copy in `.agents/skills`; every harness reads it through a symlink.
- Never edit a vendored skill (`.agents/vendored-skills.json`). Put project rules in our own skill and point to it.

Done when `./scripts/check-agent-config.sh`, `./scripts/context-budget.sh` and `./scripts/unslop-check.sh --repo` pass, and a fresh agent given only the document takes the intended first step.
