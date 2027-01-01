# Screen recipes

Each recipe is a reading order. Start with it, then remove what the screen's sentence does not need.

## The day (glance, then act)

1. Notice, only if something needs the user. One slot, with "Try again" when that can help.
2. Headline: the state of the day in words, then one line of detail.
3. The next action: one filled button.
4. Five rows, one per pillar: name, value in words, thread under them. A pillar without data says what starts it.
5. "Today's list", closed, with the number left.
6. "Ask or change anything", fixed at the bottom.

When everything is done, say so and offer the rest quietly: no replacement chores.

## A pillar (why)

One sentence, one chart, one action, then "How do you know?" with sources and gaps.

## Everything (find)

Every screen in four groups with a plain description of each, and search. A search with no match offers Coach.

## Log something (capture)

1. The last value, prefilled. Most logs are a repeat.
2. The control that changes it: stepper, wheel, slider or Digital Crown before a keyboard.
3. One confirm button that states the result ("Log 82.5 kg x 8").
4. Immediate feedback in place, then Undo for about five seconds.

Two taps for the common case. Optional fields sit behind one disclosure and remember their last state. During a workout, an active session or rest timer stays visible when the user leaves the screen.

## Metric tile (preview)

Label, value with unit, direction in words or a signed change, small sparkline. The sparkline has no axes because the tile opens the full chart. Four similar tiles in a grid is the limit. Beyond that use rows, which compare better and survive large text.

## Trend detail (inspect)

1. Takeaway sentence, computed, not generated: "Up 4 kg over 6 sessions".
2. Chart: one question, one main series. Range control above, 30 to 90 days first.
3. Selected point: exact value, date and source.
4. Context: usual range, goal line, comparison with the previous period.
5. "How this is calculated": weights, sample size, missing days, source.
6. "Ask Coach about this", prefilled.

Use bars for amounts per period, lines for a continuous measure, points for sparse readings. Use monotone curves so the line never invents a peak. Break the line at gaps. Start bars at zero. Keep one chart form per metric across the app. Follow the `swift-charts` skill for implementation.

Correlations say "tends to go with", show the number of days, and are withheld when data is thin.

## Coach (command)

- Anchor to the newest message. The user's text gets a bubble; Coach's answer is plain full-width text.
- Tool activity collapses into one quiet line ("Read 14 days of sleep") that opens the detail.
- An approval sits in the conversation, shows the exact change, offers Approve and Decline, and survives leaving the app.
- The send button names its real effect: Send, Queue or Stop.
- A proposal ends in one action. After it runs, show the changed record and Undo.
- Coach is visibly AI, and every feature that logs or shows data works without it.
- Empty state: three prompts drawn from the user's own data, not a greeting.

## Settings and long lists

Native `Form` and grouped `List`. Show the current value on the row. Sections follow the user's nouns, not the code's modules. Anything rarely changed belongs to Coach or an "Advanced" row.

## State table

| State | Show | Never |
| --- | --- | --- |
| First use | What appears here, one way to start | A tour |
| Not enough data | What exists, and how many more days are needed | A made-up score |
| Offline or stale | Last known value with its time | A spinner over usable data |
| Failed load | What failed, retry, cached value if any | "No data" |
| Permission denied | What still works, a link to Settings | A repeated prompt |
| Done | Quiet confirmation | New suggestions |
| Loading over a second | Placeholder in the final layout | Layout that jumps |

## Widgets and Live Activities

A widget shows what is next and finishes it in place. Small: one step. Medium: up to three steps. Large: steps, five goals by name, water. A circle finishes a step, an arrow opens the screen where a value is entered. A Live Activity exists only while something is running (rest timer, routine) and can be ended where it is shown. Rules are in `docs/design/spindle.md`, "Outside the app".

## Watch

Readable in about two seconds: one fact or one action per screen, crown for numbers, large targets, haptic confirmation. Follow `watchos-design-guidelines`. Anything needing comparison goes to the phone.
