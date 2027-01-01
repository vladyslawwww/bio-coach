# Spindle design guide

Spindle turns a day of training and health into one next step. The brand is five coloured threads, one for each pillar. The [brandbook](../briefs/spindle-brandbook.html) shows it. This page is the short version to work from.

**The first rule: the brand never costs usability or readability.** Words and values come first. If a brand element makes something slower to read, remove the element.

## Colour

The five dyes mean the five pillars, always in this order. They are never used for actions, status or decoration.

| Token | Dye | Light | Dark |
| --- | --- | --- | --- |
| `PillarPhysique` | Madder | `B93A23` | `EE6A4E` |
| `PillarLongevity` | Lichen | `276F48` | `63B988` |
| `PillarStrength` | Woad | `2A57BD` | `7DA6FF` |
| `PillarConsistency` | Weld | `855B00` | `F2B632` |
| `PillarReadiness` | Orchil | `7D3D9E` | `CC94E6` |

- Dyes pass 4.5:1 on canvas and cards, and 7:1 with Increase Contrast on.
- Buttons, selection, links and status use `ink`. Secondary text uses `inkMuted`.
- System red marks destructive actions. System green marks a switch that is on.
- Status always has a word or a shape as well as colour.
- Looks: Indigo (default, dark), Cloth (light) and Match iPhone.

## Symbol

- Use `SpindleMark.logo` for the logo. Do not redraw it. Run `./scripts/render-brand.sh` after changing the shape.
- Leave clear space of one thread's thickness. Smallest size is 20 pt.
- Never rotate, recolour, outline or reorder it, and never add a rod.
- When threads show progress, the name and value sit beside them in text.

## Type

- `SpindleType.display(_:)` for headlines and large numbers. One per screen area.
- System text styles for everything else, `.footnote` at the smallest. Never `.system(size:)`.

## Words

- Say what happened, then what to do: "Apple Health did not answer. What you logged is safe." with "Try again".
- Use everyday words. Write "2 in reserve", not RIR. Write "short session", not MVS.
- Sentence case. No praise, blame, streaks or countdowns of what was missed.
- Buttons name what they do: "Log one bottle", "Start training".
- Thread and spindle are for talking about the brand. They do not appear in labels.

## Structure

- One path: the day, then a pillar, then its detail. No tab bar.
- One filled button per screen, `SpindlePrimaryButtonStyle`. Others use `SpindleSecondaryButtonStyle` or plain text.
- Quick logs open as sheets and close on the changed value.
- Every screen is listed in "Everything" and can be found by search.
- Coach is one tap away from the day as "Ask or change anything".

## Outside the app

Widgets, notifications, Live Activities and controls each save a trip into the app.

- Name the step and what is left: "First up: Morning stack", "One bottle left". Never "Open Spindle".
- A circle finishes a step. An arrow opens the screen where a value is entered. Nothing else looks like either.
- A button does its job without opening the app, and every other place follows.
- A Live Activity runs only while something is happening, and can be ended from where it is shown.
- No health values on the Lock Screen: no weight, sleep or mood. Goal values use `privacySensitive()`, so iOS can hide them while the iPhone is locked.
- On the Watch: one fact and one action per page. What needs the iPhone is named, not offered as a button.
- Check light, dark, tinted and clear. Colour never carries the meaning alone.

## Where things live

| What | Where |
| --- | --- |
| Shapes, colours, font, icons | `Apps/SpindleBrand/` |
| Buttons, cards, banners, spacing | `Apps/SpindleIOS/Sources/DesignSystem/` |
| Widgets, Live Activities, controls | `Apps/SpindleIOS/Widgets/` |
| Watch app and watch face widgets | `Apps/SpindleWatch/` |
| Notifications, Watch messages and taps from outside | `Apps/SpindleIOS/Sources/Surfaces/` |
| Day, pillar, Everything | `Apps/SpindleIOS/Sources/Spindle/` |
| Psychology and Apple rules | [audhd-ux-and-apple-hig.md](audhd-ux-and-apple-hig.md) |
| Screen and flow recipes | `.agents/skills/spindle-design-patterns/` |
