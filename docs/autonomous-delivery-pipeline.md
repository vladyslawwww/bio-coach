# Autonomous delivery pipeline (zero human code review)

Bio-Coach is engineered so humans act purely as Product Owners while coding agents handle specification, slicing, implementation, adversarial code review, integration, and real-app UAT ([ADR-0006](decisions/ADR-0006-zero-human-code-review-autonomous-pipeline.md)).

## Four-stage delivery flow

```mermaid
flowchart TD
    PO["Stage 1: Product Owner Interview (grill-me to to-spec) - outcomes only"]
    Slice["Stage 2: Feature Branch and Slicing (feat/issue-N-slug + AC-1..N)"]
    Impl["Stage 3A: Slice Implementer (RPI + vertical TDD on slice branch)"]
    Rev["Stage 3B: Zero-Trust Cross-Model Reviewer (code, tests, checks only)"]
    MergeSlice["Merge approved slice into feat/issue-N-slug"]
    UAT["Stage 4: Independent Multi-Level UAT Reviewer (Feature Map + Simulator)"]
    Dev["Merge Feature PR into develop (experimental)"]
    Main["Release PR develop -> main (stable) + SemVer tag"]

    PO --> Slice
    Slice --> Impl
    Impl --> Rev
    Rev -->|changes requested| Impl
    Rev -->|approved + CI green| MergeSlice
    MergeSlice -->|more slices| Impl
    MergeSlice -->|all slices merged| UAT
    UAT -->|defects found| Impl
    UAT -->|all FAC + states verified| Dev
    Dev --> Main
```

## Non-negotiable separation of duties

1. **Product Owner boundary:** Only ask the human about user outcomes, observable behavior, ADHD friction, or outcome trade-offs. Never ask about Swift frameworks, module layout, database schemas, or internal algorithms.
2. **Adversarial zero-trust rule:** Reviewer agents (`review-slice` and `uat-feature`) MUST NEVER treat an implementer's PR summary, checkboxes, handoff comments, or prose docs as evidence. Evidence is strictly:
   - The raw `git diff` and real source files
   - Real behavioral, property, integration, regression, formal, and mutation test runs executed by the reviewer
   - Live iOS Simulator interaction traces and screenshots against `specs/feature-map.json`
3. **Cross-model diversity:** The implementer, slice reviewer, and feature UAT reviewer should run on different model families (for example, Gemini <-> Claude <-> Codex/GPT via T3 Code `delegate_task` or separate harness invocations) so blind spots do not repeat. ADR-0006 defines the same-provider fallback for when no other provider has capacity.
4. **Exhaustive state, flow, and action-sequence UAT:** Every screen declares its states (`empty`, `populated`, `offline`, `error`, plus domain-specific states like `adhdLowEnergy` and `lateBedtimeAlert`), interactive `AccessibilityID`s, and transitions (including reverse-state `undo`/`delete`) in `specs/feature-map.json`. `./scripts/verify-feature-map.sh` verifies zero drift against Swift UI code and outputs the exact minimal action sequences covering 100% of reachable states and transition edges (`.build/reports/feature-map-checklist.md`).
