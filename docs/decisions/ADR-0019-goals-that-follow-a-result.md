# ADR-0019: Goals That Follow a Result

- **Status:** Accepted
- **Date:** 2027-01-01
- **Decided by:** Owner (#173), details in #188

## Context
A weekly workout target was saved in two places. A weight goal was any number from -2 to 2 kg a week, and no daily target followed from it. The owner asked for one goal per pillar, tied to a wanted result and only when that result is reasonable.

## Decision
1. **One result:** a target weight or waist with a pace. The direction follows from the current value.
2. **Fixed limits** (`GoalPlan`) decide what is reasonable. They need no AI and no connection, and Clew cannot go around them.
   - Loss: 1% of body weight a week ([Helms 2014](https://pubmed.ncbi.nlm.nih.gov/24864135/)). Gain: 0.5% ([Iraki 2019](https://pubmed.ncbi.nlm.nih.gov/31247944/)).
   - Target weight: a BMI of 18.5 or more, once height is known. At or under it, no loss is offered for weight or waist.
   - Food: 1,200 kcal a day or more, the lowest [NHLBI plan](https://www.nhlbi.nih.gov/health/educational/lose_wt/eat/calories) for women. The same page starts at 1,500 for men, and Spindle does not know which applies. The same floor holds for food goals set by hand or by a weekly plan.
3. **Food follows the result.** Calories start from what weight and food logs of the last 28 days show. Until there are enough, 30 kcal per kg is used and called a first guess. A new estimate is offered, never applied on its own. Once the target is reached, it is the amount that holds it.
4. **Each pillar goal is shown next to the last four weeks.** Mind is a weekly goal like Strength. Movement is met by steps or by 30 minutes of cardio, never the sum, because a run gives both. Time logged twice counts once, and mobility and rehab do not count.

A centimetre of waist counted as a kilogram, 1.6 to 1.8 g of protein per kg, five check-ins a week and dates from 10% sooner to 30% later than planned are our judgement.

## Alternatives rejected
- **Letting Clew judge a goal:** the answer would change between models and be missing without a key.
- **Changing calories on its own:** a number people eat by should not move without them.
