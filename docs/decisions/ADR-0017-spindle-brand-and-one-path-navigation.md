# ADR-0017: Spindle Brand and One-Path Navigation

- **Status:** Accepted (supersedes [ADR-0010](ADR-0010-calm-kinetic-editorial-design-system.md))
- **Date:** 2026-12-31
- **Decided by:** Owner

## Context
The app had a tab bar, cards for everything and no identity of its own. The owner chose a new name, Spindle, picked the Dyehouse palette from two rounds of options, and picked the Threads symbol after rejecting a drawn spindle that looked like a chicken leg. They added one rule: the brand must never cost usability or readability.

## Decision
1. **Name:** everything is called Spindle, including the repository, modules and app targets (owner decision, 2027-01-01, #160). That includes bundle IDs (`io.github.vladyslawwww.spindle`), links, the app group and storage. iOS treats it as a new app and data from the old one is not carried over, because the owner confirmed there is none to keep.
2. **Symbol:** five slanted threads, one per pillar, in a fixed order. It is a logo and a small accent. A value always has its name and number in words next to it.
3. **Colour:** five plant dyes mean the five pillars and nothing else. Actions, selection, status and errors use ink. Destructive buttons and switches keep the system red and green.
4. **Type:** Familjen Grotesk Bold (SIL OFL) for headlines and large numbers, the system font for the rest. Cyrillic headlines fall back to the system font.
5. **Navigation:** no tab bar. The day is the root: a headline, one next step, five labelled threads, today's list, and the "Ask or change anything" line. "Everything" is a searchable list of every screen. Quick logs are sheets.
6. **One source:** shapes, tokens and font live in `Apps/SpindleBrand` and compile into the iPhone, widget and Watch targets. `scripts/render-brand.sh` draws the icons and logo files from the same code.

The full rules are in the [design guide](../design/spindle.md) and the [brandbook](../briefs/spindle-brandbook.html).

## Alternatives rejected
- **Other palettes and marks:** the owner saw them and chose these.
- **A large symbol that fills up as the day view:** it looked distinctive but hid the values.
- **Keeping the tab bar:** four equal doors asked for a choice before showing what is next.
- **Keeping old bundle IDs and storage keys, or migrating data:** permanent legacy code for data nobody has.

## Consequences
- SwiftLint still bans raw colours, fixed font sizes and hand-made cards outside `DesignSystem/`.
- A screen missing from "Everything" cannot be found, so new screens are added there.
- No trademark search has been done. Do one before an App Store release.
