# Changelog

Value-first, human-readable release notes following Semantic Versioning (starting at `0.1.0`).
Releases track moving tags: `experimental` (`develop`) and `stable` / `latest` (`main`).

## [Unreleased]

### Value for athletes and AuDHD brains
- **Native Apple foundation (#40):** Local-first Swift 6 core across iPhone and iPad (portrait and landscape orientations), Apple Watch, and macOS with zero cloud lock-in and offline-ready deterministic analytics.
- **Private daily coaching and Mac subscription bridge (#21, #40, #82):** Get a calm daily next action offline with optional on-device Apple Intelligence explanations (iOS 26 FoundationModels availability gating), connect an optional OpenAI, Anthropic, or Gemini BYOK key in Keychain, or pair the authenticated Mac bridge with PII redaction.
- **iPhone strength training, rest timer, and Gym ROI (#13, #31, #40):** Log full or 15-minute Minimum Viable strength sessions and sets on iPhone (load, reps, RIR, MMC, tension, with edit/delete), run an in-workout rest timer with Live Activity updates, keep or override next-session progression recommendations, carry chosen targets forward, track monthly gym fees and Gym ROI cost per visit, and separate home sessions from gym sessions.
- **Apple Watch set capture (#18):** Log load, reps, RIR, MMC, and tension with edit/delete, durable pending sessions, and idempotent transfer to iPhone.
- **Apple Health sync, manual check-ins, and Fitatu CSV import (#14, #27, #40):** Follow guided Apple Health and Fitatu setup, read strength workouts, overnight sleep, and daily metrics, log manual daily check-ins (mood, energy, stress, and optional macros with edit/delete/undo), import Fitatu nutrition CSVs with atomic day-level replacement and undo, and inspect local Health, Fitatu, and workout diagnostics with user-initiated JSON export.
- **Calendar planning with owned export and quick fallback (#15, #30, #40):** Compare plans against completed workouts, export Bio-Coach-owned events to a chosen calendar, convert to a 15-minute Minimum Viable Session, reschedule +30m, or undo linked plan edits and deletes without modifying unrelated events.
- **Home and Lock Screen Today widgets (#28, #40):** Jump to your next action (check-in or training) from Home Screen widgets or open Today from the Lock Screen widget without exposing personal health metrics.
- **Five motivating pillars and observed patterns (#16, #37):** View your overall score alongside Physique, Longevity, Strength, Consistency (workouts and step activity), and Readiness & Mind gauges for your available history, chart the daily overall score trend when multiple days are present, and review consecutive-day observed patterns for late bedtime (gym skips and next-day RIR), protein and strength, and mood or stress and training when enough data is available.
- **Mobile-friendly visual briefs:** Specs, trade-offs, and prototypes publish as single-file dark/light HTML pages on GitHub Pages instead of walls of Markdown.
- **Zero-human-code-review quality floor:** Tiered cross-lab model routing, signed commits/PRs, two-queue triage and implementation automation, local+CI security scanning, mutation testing, and formal verification.
