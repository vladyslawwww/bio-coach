# Bio-Coach Scope

This file defines strict product boundaries. Agents and contributors must judge every GitHub Issue and PR against this scope before writing code.

## In Scope (v1.0 & Core Roadmap)

1. **Native Apple Ecosystem Clients**
   - iPhone app (`Apps/BioCoachIOS`): primary dashboard, ADHD-friendly 2-tap workout & mood capture, Live Activities rest timer, Home/Lock Screen widgets.
   - Apple Watch companion (`Apps/BioCoachWatch`): wrist set logging (load, reps, RIR, MMC, tension) and live workout session sync.
   - Optional macOS Menu Bar Companion (`Apps/BioCoachMacBridge`): local bridge over LAN/Tailscale to run user-owned CLI agent subscriptions (`claude`, `codex`, etc.) on Mac without cloud hosting.

2. **Unified Health & Training Data**
   - Strength training planning & tracking with **RIR**, **Mind-Muscle Connection (MMC)**, **mechanical tension**, and **Minimum Viable Sessions** (ADHD momentum).
   - NEAT & daily steps / active energy via Apple HealthKit.
   - Calories & macros via **Fitatu -> Apple HealthKit** two-way sync, plus CSV/manual fallback with deterministic deduplication.
   - Sleep (duration, bedtime hour, consistency), resting heart rate, HRV, and other Apple Health markers.
   - Daily subjective Mood / Energy / Stress check-ins.
   - **Gym Membership ROI** (monthly cost vs actual gym visits -> cost per visit & motivation nudges).

3. **Deterministic Scoring & Causality Engine**
   - Five motivating pillar scores (0 to 100): **Physique**, **Longevity**, **Strength**, **Consistency (ADHD Momentum)**, and **Readiness & Mind**.
   - Transparent, deterministic lagged correlation and causal-hypothesis detection (e.g., bedtime after 23:00 -> next-day gym skip rate & RIR degradation).

4. **Local-First Privacy & BYO-Subscription AI Coaching**
   - Local-first persistence with on-device `SwiftData` and direct Watch-to-iPhone workout transfer.
   - Bring Your Own Subscription / Key: on-device Apple Foundation Models, BYOK API keys (Anthropic, OpenAI, Gemini) in Keychain, or `BioCoachMacBridge`.
   - Every core screen, score, and chart works **100% offline without an AI key**.
   - Apple HealthKit integration must request every health, nutrition, workout, sleep, heart, body-measurement, mobility, reproductive-health, and mindfulness type that may improve Bio-Coach outcomes, subject to Apple review rules and user consent.
   - Bio-Coach-produced records that correspond to HealthKit-supported types must be written back to Apple Health, including completed workouts and user-loggable body metrics; source provenance and deduplication must remain deterministic.

## Out of Scope (Do Not Build Without an Approved ADR)

- **No proprietary cloud backend or user accounts server** (no Postgres/Supabase/Firebase auth server for v1).
- **No social feed, public leaderboards, or gamified shame streaks** (streaks that reset to 0 on one bad day actively harm ADHD adherence).
- **No scraping or reverse-engineering Fitatu private APIs** (violates ToS and breaks silently; use HealthKit two-way sync + manual/CSV import).
- **No medical diagnosis or prescription claims** (Bio-Coach is a personal performance and habit coach, never a clinical diagnostic tool).
- **No Android or Web client in this repository** (Apple ecosystem native only).
- **No subscription paywall or SaaS billing server** (open-source personal + community project; BYO-Sub).
