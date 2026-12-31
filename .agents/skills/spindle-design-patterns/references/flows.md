# Flows and calls to action

## Anatomy of a good flow

Trigger, one decision, visible result, natural end. Write the flow as numbered taps before drawing it. For each step ask whether a default, a sensor or an earlier answer can do it. Done when no step can be removed without losing the outcome.

- There is no tab bar. The day is home, and Back always leads to it.
- The user always knows where they are (title), what happens next (button label) and how to leave (system back, swipe down).
- Push for hierarchy, sheet for a self-contained task, full-screen cover only for an active workout.
- Keep system navigation bars and gestures. Never sheet over sheet.
- Interrupted flows resume where they stopped. Drafts survive leaving the app.
- End on the changed thing, with Undo. No success screen for routine work.

## Calls to action

| Rank | Style | Per screen | Example |
| --- | --- | --- | --- |
| Primary | `SpindlePrimaryButtonStyle` | One | "Start 15-minute session" |
| Secondary | `SpindleSecondaryButtonStyle` | Up to two | "Pick another workout" |
| Quiet | Plain text or row | As needed | "Skip today" |
| Destructive | Destructive role, in a menu or swipe | Rare | "Delete set" |

Labels promise the outcome: "Log 500 ml", not "Submit". Skip and "not today" are always present and never phrased as failure. A disabled button says what is missing next to it. Put the primary action where a thumb reaches, and keep it in the same place across states.

## The daily loop

1. **Cue:** a widget, a scheduled reminder the user chose, or habit. One reminder per routine, easy to pause.
2. **Orient:** the day answers "how am I, what now" without scrolling.
3. **Act:** two taps, or start a session.
4. **Reward:** the affected thread and number move in place, with one haptic. The reward is information about the user, not points.
5. **Close:** "Today is covered." An app that lets people leave is one they reopen.

Variety comes from the user's data: a new personal best, a finished week, a pattern Coach noticed. It never comes from random rewards or fear of losing a streak.

## First run

1. One screen of value and one question: what do you want help with first.
2. Ask for Apple Health when the first health feature needs it, after saying what it unlocks.
3. Land on the day with "Start with one thing." and one button. A Coach key is optional and offered later.

Useful within a minute with no permissions granted.

## Coming back after a gap

1. Greet in one calm line. Do not count missed days or show a broken streak.
2. Offer one small action and one "just looking" path.
3. Import whatever HealthKit already recorded, so the gap fills itself.
4. Let the user mark illness, travel or rest for past days. Those days are protected.

Stopping and restarting is a normal state with its own design, not an error.

## Approvals and mistakes

- Reversible: do it, show it, offer Undo.
- Costly or shared outside the app: show the exact change, then ask once.
- Irreversible: name the object and the consequence on the button ("Delete 214 workouts").
- Pending decisions wait in place and are listed on the relevant screen until answered.
