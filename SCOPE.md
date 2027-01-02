# Spindle scope

The name and its rules are in [ADR-0017](docs/decisions/ADR-0017-spindle-brand-and-one-path-navigation.md).

This file defines strict product boundaries. Agents and contributors must judge every GitHub Issue and PR against this scope before writing code.

## In Scope (v1.0 & Core Roadmap)

1. **Native Apple Ecosystem Clients (Faster-Than-a-Prompt UI Rule, ADR-0012)**
   - iPhone app (`Apps/SpindleIOS`): simple, FitNotes-speed training logger (date-navigable log, routines, fast set entry, auto rest timer, PR detection, per-exercise history and charts), calm health/hydration/supplement/biometric tracking with focused drill-down sheets, deep interactive 2D/3D historical data visualizations across all domains (exempt from the action-only Faster-Than-a-Prompt rule), and a full BYOK AI chat harness for actions slower than writing a prompt.
   - Apple Watch companion (`Apps/SpindleWatch`): next step, goals and water finished from the wrist, set logging with a rest timer, and watch face widgets.

2. **Unified Health & Training Data**
   - Strength training planning & tracking with **RIR**, **Mind-Muscle Connection (MMC)**, **mechanical tension**, and **Minimum Viable Sessions** (ADHD momentum).
   - NEAT & daily steps / active energy via Apple HealthKit.
   - Food logged in Spindle with calories, macros and micronutrients from barcodes ([Open Food Facts](https://openfoodfacts.org)), labels, cooked dishes or Clew, with past days imported from Fitatu. Food logged here is written to Apple Health. A day logged here counts only what was logged here.
   - Sleep (duration, bedtime hour, consistency), resting heart rate, HRV, and other Apple Health markers.
   - Daily subjective Mood / Energy / Stress check-ins.
   - **Gym Membership ROI** (monthly cost vs actual gym visits -> cost per visit & motivation nudges).

3. **Deterministic Scoring & Causality Engine**
   - Five pillars, each with its own goal that follows the result you want: **Food**, **Movement**, **Strength**, **Mind** and **Sleep**. Nothing counts in more than one pillar, parts of a pillar count the same, results such as weight are shown but never scored, and missing data is never guessed ([ADR-0018](docs/decisions/ADR-0018-five-pillars-you-can-act-on.md)).
   - On-device search for links between habits and the next day (e.g., sleep and energy). Each needs four weeks of days, a noticeable size, and a correction for how many pairs were tried. It is always told as a link, never a cause.

4. **Local-First Storage & BYOK-Only AI Harness (ADR-0012)**
   - Local-first persistence on device with full offline support: every training, routine, PR, chart, and health screen works **100% offline without an API key**.
   - **BYOK-Only AI Harness:** User-supplied API keys (OpenAI, Anthropic, Gemini) stored exclusively in Keychain. Chat runs on these providers; local models are allowed where they serve the user better.
   - **Voice input:** On-device dictation into Clew, and sets logged by saying them, with Apple Speech (default) or downloadable TinyASR language packs ([ADR-0016](docs/decisions/ADR-0016-on-device-voice-input.md)).
   - The AI chat harness remembers conversation history and user progress, reads all app data, and can modify everything in the app that the user can modify via structured tools with safe persistence and undo.
   - Apple HealthKit integration requests health, nutrition, workout, sleep, heart, and body-measurement types with user consent and deterministic write-back deduplication.

## Out of Scope (Do Not Build Unless the Owner Asks)

- **No proprietary cloud backend or user accounts server** (no Postgres/Supabase/Firebase auth server for v1).
- **No social feed, public leaderboards, or gamified shame streaks** (streaks that reset to 0 on one bad day actively harm ADHD adherence).
- **No scraping or reverse-engineering Fitatu private APIs** (violates ToS and breaks silently; import the Excel files Fitatu exports).
- **No medical diagnosis or prescription claims** (Spindle is a personal performance and habit coach, never a clinical diagnostic tool).
- **No Android or Web client in this repository** (Apple ecosystem native only).
- **No subscription paywall or SaaS billing server** (open-source personal + community project; BYOK).
