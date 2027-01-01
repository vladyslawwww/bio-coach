# ADR-0021: Suggestions from Goals and Habits

- **Status:** Accepted
- **Date:** 2027-01-01
- **Decided by:** Owner (#173), details in #206

## Context
Every step was on everyone's list from the first day, used or not. The owner asked for an app that starts simple, suggests what the goals need first, then learns from real use, and lets people take any of it back.

## Decision
1. **The day starts short.** Coffee and body measurements are off the list. A stack is a step only once it holds supplements.
2. **`SuggestionEngine` compares settings with goals and the last four weeks.** Fixed rules, no AI, no connection:
   - A goal comes first: the step it is measured by, and a food target that no longer fits the logs.
   - A step done on a fifth of the days or fewer can leave the list. With a weight goal the weigh-in only gets rarer.
   - A step done in another part of the day three times out of four can move there.
   - Something logged on 60% of the days can join the list.
   - Weekly goals move to the best or the least of four weeks, and steps to a little above the average.
3. **It needs 14 days of use, and 8 times for a habit.** Today and paused days do not count. These numbers and the shares above are our judgement.
4. **Nothing changes without a yes.** Each offer shows its numbers. Everything in use can be undone, alone or together.
5. **It does not nag.** The day shows one offer and none after an answer. A no or an undo lasts 90 days. What someone changes by hand is theirs: it is left alone for 28 days, and undo does not touch it.

Goals go down as well as up, because a goal nobody reaches stops guiding. Training never goes below two days a week, the [WHO minimum](https://www.who.int/news-room/fact-sheets/detail/physical-activity) for strength, and steps are not raised past 10,000.

## Alternatives rejected
- **Adapting on its own:** a list that changes by itself cannot be trusted or learned.
- **Letting Clew decide:** the offers would be missing without a key. Clew reads and answers the same ones instead.
- **Offering to remove a stack:** nothing records since when it exists, so a new one would look unused.
