# Evidence

Reviewed December 2026. Labels: **Guideline** (Apple), **Study** (published research), **Observed** (read in a shipping or open-source app's code or screens), **Judgement** (our inference). We found no direct trial showing which interface keeps adults with ADHD using a health app, so do not claim one.

| Rule | Basis | Source |
| --- | --- | --- |
| Charts carry a text summary, start simple and reveal detail on demand; small charts preview larger ones | Guideline | [HIG: Charting data](https://developer.apple.com/design/human-interface-guidelines/charting-data) |
| Keep people in control of AI, say where it is used, offer a non-AI path | Guideline | [HIG: Generative AI](https://developer.apple.com/design/human-interface-guidelines/generative-ai) |
| Rest counts, numbers need interpretation, guide without pushing | Observed | [Apple on Gentler Streak](https://developer.apple.com/news/?id=3m0ht22s), 2024 Apple Design Award winner |
| Streaks, breaks and returns are all normal phases of tracking | Study | [Multiple-lives re-engagement](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC9685791/) |
| Adults with ADHD, parents and clinicians often asked for organization aids such as reminders. Young people did not | Study (11 UK focus groups, 59 people, about monitoring treatment) | [JMIR mHealth 2016](https://mhealth.jmir.org/2016/1/e31) |
| Hero, two secondary facts, one insight, then in-range items as one summary | Observed | [Pulsr](https://github.com/0xCodez/pulsr) |
| Few text roles, one radius scale, a cap on notices. Its At a Glance list of tinted cards also shows how equal weight hides what matters | Observed | [Atria](https://github.com/adidshaft/atria) |
| "Needs you, In progress, Recent"; tool activity as one line; status as colour plus shape | Observed | [Lody](https://github.com/LodyAI/lody-ios) |
| Fix the cause before adding UI; Undo over confirmation; buttons named for their real effect | Observed | [T3 Code](https://github.com/pingdotgg/t3code) |
| Standard navigation bars, animations that play once, no nested cards | Observed | [Happy](https://github.com/slopus/happy) |
| Approvals must survive backgrounding | Observed | [Hermes Conduit](https://github.com/kaishi00/hermes-conduit) |
| An active workout stays visible across the app | Observed | [Iron](https://github.com/karimknaebel/Iron) |
| Four layers, five-second and two-tap limits, one filled button, one signature per screen | Judgement | Owner goals plus ADR-0012 and ADR-0017 |
| Labelled threads instead of one large symbol; readability beats brand | Owner decision after seeing both | ADR-0017 |

Iron is GPL and IceCubesApp is AGPL. Learn from their behaviour; never copy their code.

Replace a Judgement row when real usage says otherwise, and record owner corrections with `course-correct`.
