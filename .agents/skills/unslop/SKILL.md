---
name: unslop
description: Cut AI writing tells from commits, PR descriptions, docs, walkthroughs, and comments. Apply before every commit, handoff, or PR.
---

# Unslop

Adapted from Lauren Tan's `pstack/unslop` skill and Matt Pocock's prose rules. Apply to commit messages, PR descriptions, GitHub Issue handoffs, walkthroughs, documentation, and Swift comments.

## Process

1. Scan your draft for the patterns below.
2. Rewrite in plain, direct, concrete prose. Preserve facts and numbers.
3. Run `./scripts/unslop-check.sh --repo` (and `--commit-msg` via `lefthook`).
4. Self-audit: "What still sounds obviously generated?" Cut remaining filler.

## Hard rules (mechanically enforced by `scripts/unslop-check.sh`)

- **Zero em-dashes or en-dashes.** Use periods or commas. Do not swap em-dashes for parentheses as a crutch.
- **Straight quotes only.** Never use curly quotes.
- **No decorative emojis** in headings, bullets, or commit subjects.
- **Sentence case headings.** Write `## Agent trust pyramid`, not `## Agent Trust Pyramid`.
- **Banned AI vocabulary.** Never write: `delve`, `pivotal`, `tapestry`, `vibrant`, `breathtaking`, `groundbreaking`, `nestled`, `indelible`, `testament to`, `evolving landscape`, `setting the stage for`, `deeply rooted`.
- **No copula avoidance.** Replace `serves as`, `stands as`, `boasts` with `is` or `has`.
- **No inflated verbs.** Replace `utilize` and `leverage` with `use`.
- **No filler or chatbot phrases.** Cut `in order to`, `due to the fact that`, `it is important to note`, `I hope this helps`, `Certainly!`, `Of course!`, `Great question!`, `Found the smoking gun!`.
- **No negative parallelisms.** Cut `It's not just X, it's Y.` State the point directly.

## Style for walkthroughs, commits, and comments

- **Say the concrete thing.** Name the mechanism, file path, command, or number. Replace "improves reliability significantly" with "kills 19 of 20 logic mutants".
- **Active voice.** "The compiler rejects internal imports" beats "Internal imports are rejected."
- **Default to no code comment.** Write a comment only for a constraint, external quirk, or invariant the code cannot express in 1 to 3 lines. Never write narration comments like `// Increment counter`.
- **Atomic commits.** One logical change per commit, verified green before committing, with a Conventional Commit subject of 72 characters or fewer.
