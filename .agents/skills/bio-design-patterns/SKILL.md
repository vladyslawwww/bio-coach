---
name: bio-design-patterns
description: Spindle (Bio-Coach) screen recipes, user flows, calls to action and visual signature for iOS and Watch. Use before designing, building or restructuring any screen, card, sheet, chart, empty state, notification or Coach reply in Apps/.
---

# Spindle design patterns

The promise: open the app, know what matters in five seconds, do it in two taps, and find everything else one tap deeper. "Contains everything" means everything is reachable, never everything visible.

Read [the AuDHD and Apple HIG guide](../../../docs/design/audhd-ux-and-apple-hig.md) for the psychology and [the Spindle design guide](../../../docs/design/spindle.md) for colour, symbol, type and words. This skill says how to compose them.

## The four layers

Put each fact on exactly one layer.

| Layer | Question it answers | Holds | Limit |
| --- | --- | --- | --- |
| 1. Glance | How am I, and what now? | One hero, one primary action | One of each per screen |
| 2. Scan | What supports that? | Two to four secondary facts, exceptions | One screen of scrolling |
| 3. Inspect | Why, and since when? | Interactive chart, weights, sample size, source | One tap from layer 2 |
| 4. Command | Change something complex | Coach chat with full app control | "Ask or change anything" on the day |

When a new fact arrives, find its layer first. If layer 2 is full, demote the weakest item. Do not add a row.

## Build sequence

1. **Write the sentence.** "When I open this at `<moment>`, I learn `<one fact>` and do `<one action>`." If it needs "and" twice, it is two screens. Done when every element on the screen serves the sentence or has moved down a layer.
2. **Apply the prompt test** ([ADR-0012](../../../docs/decisions/ADR-0012-faster-than-a-prompt-ui-and-byok-harness.md)). Action UI must beat typing a prompt. Otherwise route to Coach with a prefilled draft. Data visualization is exempt.
3. **Try to remove the need.** A better default, automatic detection or an Undo beats a setting, a question or a confirmation.
4. **Pick a recipe** from [screens.md](references/screens.md) and a flow from [flows.md](references/flows.md).
5. **Compose from `Apps/BioCoachIOS/Sources/DesignSystem/` and `Apps/SpindleBrand/`.** A missing primitive is added there once, not styled in place.
6. **Design every state:** first use, no data yet, partial data, stale or offline, failed load, permission denied, done for today, back after a gap. A failed load must never look like "no data".
7. **List it in Everything** (`SpindleEverythingView`) so it can be found, and check [signature.md](references/signature.md).
8. **Prove it** with `design-review` and `verify-app`: light, dark, largest accessibility text, VoiceOver order, Reduce Motion.

## Rules that decide most arguments

- **One filled button per screen.** Its label is verb plus object ("Log set 3", "Start 15-minute session") and names what actually happens next. Everything else is bordered, plain or in a menu.
- **State the meaning, then the number.** "Sleep is 40 min under your usual" leads; `6 h 32 min` supports. Every chart carries its takeaway as a visible sentence.
- **Exceptions earn space, normal collapses.** "5 of 5 in your usual range" is one row. Expand only what is out of range.
- **Readability beats brand.** Every value has its name and number in words. The symbol is a logo or a small accent, never the only carrier.
- **Colour means one thing.** Dyes identify pillars. Ink marks what can be tapped or is selected. Status always has a word or shape.
- **Three text roles per card:** value, label, caption. A caption adds provenance ("Apple Health, 07:10") or is deleted. The smallest text style is `.footnote`.
- **Space groups before boxes do.** Never put a card inside a card. Liquid Glass belongs to navigation and floating controls, never data.
- **Every tile opens an honest detail view, or does not look tappable.**
- **Missing is `No data`, never zero.** Say how to get it when there is a way.
- **Undo beats "Are you sure?"** Confirm only what cannot be undone.
- **Motion and haptics report a change the user caused.** Respect Reduce Motion and `bioSensorySafe`.

## Using the copied skills

`swiftui-pro`, `swift-charts`, `ios-accessibility`, `writing-for-interfaces` and `watchos-design-guidelines` are unedited copies. Where they disagree with the root `AGENTS.md`, `AGENTS.md` wins: their samples contain `fatalError()`, `try?` and `!`, which are banned here. The images that `swift-charts` mentions under `assets/` were left out, so go by its written descriptions.

## References

- [screens.md](references/screens.md): recipes for Today, logging, trends, detail, Coach, settings, empty states, widgets and Watch.
- [flows.md](references/flows.md): daily loop, first run, return after a gap, permissions, calls to action.
- [signature.md](references/signature.md): what makes a screen recognizably Spindle, and the generic tells to remove.
- [evidence.md](references/evidence.md): where each rule comes from and how strong the evidence is. Read it before changing a rule or making a claim about users.
