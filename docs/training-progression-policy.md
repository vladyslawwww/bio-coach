# Training coverage and progression policy

Bio-Coach offers a repeatable full-body template and adjusts exercise targets from local workout logs and the user's recovery check. The planner's five movement groups are legs, hip hinge, push, pull, and trunk. The selected equipment maps each group to one exercise; changing equipment changes the exercise name, so a new variation starts in calibration until it has its own history.

## Evidence and limits

The 2026 ACSM position stand synthesizes 137 systematic reviews and reports that resistance training improves strength and muscle size. Its review-level findings associate strength gains with heavier loads, two to three sets, and at least two weekly sessions, and greater hypertrophy with higher weekly volume (10 or more sets). It also reports that equipment type and several other programming variables do not consistently change outcomes. This evidence supports progressive resistance training and makes coverage across available equipment reasonable; it does not prove that this five-movement template or any one session length is optimal ([Currier et al., 2026](https://pubmed.ncbi.nlm.nih.gov/41843416/)).

In a randomized trial of trained adults, increasing load and increasing repetitions both improved lower-body outcomes over eight weeks; the study does not establish a single best progression algorithm for every exercise or training history ([Plotkin et al., 2022](https://pubmed.ncbi.nlm.nih.gov/36199287/)). In an eight-week trial, training at one to two reps in reserve produced similar quadriceps hypertrophy to momentary failure, with less acute neuromuscular fatigue; that is evidence for leaving repetitions in reserve as a viable approach, not validation of Bio-Coach's exact RIR branches ([Refalo et al., 2024](https://pubmed.ncbi.nlm.nih.gov/38393985/)).

## Product thresholds (implementation choices)

These deterministic thresholds make suggestions predictable and editable. They are product rules informed by the broader findings above, not clinical cutoffs established by those studies.

- Every template includes all five movement groups. A choice from 15 through 29 minutes prescribes one set per movement; 30 through 44 minutes prescribes two; 45 minutes or more prescribes three. This is a simple time-fit rule, not a claim that these set counts produce an optimal weekly hypertrophy dose. Users can select a shorter plan and retain coverage with less per-session volume.
- The existing progression engine calibrates a new exercise at 10 reps without inventing a load. For logged weighted exercises, it adds reps toward 12 at 0 through 2 RIR, then adds 2.5 kg when that jump is no more than 10% of the current load. It holds at failure, at 3 or 4 RIR, or when reps are below the range; 5 or more RIR also holds while prompting a closer effort. Bodyweight progression adds two reps to a 50-rep cap.
- Recovery feedback at soreness 4/5 or energy 2/5 reduces volume while holding load. Soreness 5/5 or energy 1/5 triggers a 10% load reduction and less volume. These subjective cutoffs are conservative app policy, not validated readiness biomarkers.
- The user can select any displayed exercise prescription and can override its load, reps, and sets. The rationale remains attached to an override so the deterministic source is still visible.

Incomplete history is handled per exercise: the planner calibrates exercises without a matching name and progresses only those with matching logged sets. It does not rewrite or reinterpret historical records.
