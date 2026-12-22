# Changelog

Value-first, human-readable release notes following Semantic Versioning (starting at `0.1.0`).
Releases track moving tags: `experimental` (`develop`) and `stable` / `latest` (`main`).

## [Unreleased]

### Value for athletes and AuDHD brains
- **Native Apple foundation:** Local-first Swift 6 core across iPhone, Apple Watch, and macOS with zero cloud lock-in and offline-ready deterministic analytics.
- **Private daily coaching and Mac subscription bridge (#21, #40, #82):** Get a calm daily next action offline, connect an optional OpenAI, Anthropic, or Gemini BYOK key in Keychain, or pair the authenticated Mac bridge with PII redaction and iOS 26 FoundationModels availability gating.
- **Active workout rest timer and recovery targets (#13, #31, #40):** Run an in-workout rest timer with Live Activity updates, keep or override next-session progression recommendations, carry chosen targets forward, persist gym fees, and separate home sessions from gym sessions.
- **Apple Watch set capture (#18):** Log load, reps, RIR, MMC, and tension with edit/delete, durable pending sessions, and idempotent transfer to iPhone.
- **Apple Health sync and Fitatu CSV import with undo (#14, #27, #40):** Follow guided Apple Health and Fitatu setup, read strength workouts, overnight sleep, and daily metrics, import Fitatu nutrition CSVs with atomic day-level replacement and undo, and inspect local Health, Fitatu, and workout diagnostics with user-initiated JSON export.
- **Calendar planning with owned export and quick fallback (#15, #30, #40):** Compare plans against completed workouts, export Bio-Coach-owned events to a chosen calendar, convert to a 15-minute Minimum Viable Session, reschedule +30m, or undo linked plan edits and deletes without modifying unrelated events.
- **Home and Lock Screen Today widgets (#28, #40):** Jump to your next action (check-in or training) from Home Screen widgets or open Today from the Lock Screen widget without exposing personal health metrics.
- **Five motivating pillars and causality (#16, #37):** Chart daily Physique, Strength, Longevity, Consistency (forgiving ADHD momentum + Gym ROI), and Readiness scores with gap-safe trends and observed patterns across late bedtime (gym skips and next-day RIR), protein and strength, and mood or stress and training when enough data is available.
- **Mobile-friendly visual briefs:** Specs, trade-offs, and prototypes publish as single-file dark/light HTML pages on GitHub Pages instead of walls of Markdown.
- **Zero-human-code-review quality floor:** Tiered cross-lab model routing, signed commits/PRs, two-queue triage and implementation automation, local+CI security scanning, mutation testing, and formal verification.
