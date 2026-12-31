# ADR-0015: Native components in Coach replies through OpenUI

- Status: Accepted
- Date: 2026-12-31
- Decided by: Project owner
- Issue: #145

## Context

Coach could only answer in text. Trends, comparisons and plans are quicker to grasp when seen, and ADR-0012 already makes data visualization first-class native UI. A model needs a format that can describe UI without being able to run code.

## Decision

1. **OpenUI renders the blocks.** Coach writes prose plus a fenced `openui` block. The iOS app draws the block with SwiftUI through [OpenUI](https://github.com/thesysdev/openui) (MIT). Rendering is local and adds no network request.
2. **A small fixed library.** `CoachComponents` holds stats, a trend chart, a bar chart, steps and suggested replies, all built from the design system. New components need the same review as any other screen.
3. **Components cannot change data.** No tool provider or action handler is attached. A suggested reply sends only its visible text as the user's message, without photos waiting in the composer, so changes still go through Coach's tools, action log and undo.
4. **Words come first.** Coach states the main point in prose. Sentences inside a broken block are shown as prose. A block that was cut off is never drawn, because half a list shows wrong numbers. Dates and values that do not line up draw no chart. Each case shows one short notice.
5. **Pinned dependency.** `project.yml` pins OpenUI and its build-time dependency swift-syntax to full commits. `license-dep-audit.sh` rejects unpinned or unregistered packages there. Only the iOS app imports OpenUI.

## Alternatives rejected

- **HTML in a web view:** Can run scripts, ignores our design system, and is harder to make accessible.
- **Our own JSON format:** Avoids the dependency but leaves us to write and maintain the parser, validation and error reporting.
- **OpenUI's ready-made component library:** Looks generic and includes parts that can trigger actions.

## Consequences

- Building the app needs Xcode 27 (Swift 6.4). App builds in CI run on the `xcode-27` runner. The packages still build with the older toolchain.
- Command-line builds pass `-skipMacroValidation`. Xcode asks once to trust the OpenUI macros. The commit pin is what limits that trust.
- Each request carries about 25 more prompt lines. `CoachComponentPromptTests` fails when the prompt and the app's components differ.
