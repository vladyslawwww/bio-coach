# Apps/BioCoachWatch surface rules

- Optimize for 1-second glanceable wrist interactions during gym rest periods (Digital Crown for RIR/load, large tap targets for MMC & tension).
- Depend ONLY on `BioCoachDomain` and `BioCoachSync`. Never pull in `BioCoachCoach` or heavy analytics directly onto Watch.
- Ensure standalone offline workout capture syncs cleanly back to iPhone without duplicating HealthKit workouts.
