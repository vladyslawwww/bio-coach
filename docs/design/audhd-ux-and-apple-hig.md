# AuDHD / ADHD psychology and Apple HIG design guide

Bio-Coach is built specifically for someone with **ADHD and AuDHD**: a mind that struggles with starting, finishing, and falling back to unhealthy high-dopamine stimulation, yet also has the hyperfocus drive to engineer an entire system for their own health.

This page holds the principles. The `bio-design-patterns` skill in `.agents/skills/` turns them into screen recipes, flows, the visual signature and a sourced evidence table. `design-review` checks the result.

## 1. AuDHD / ADHD psychology principles (mandatory for every UI flow)

1. **Zero-shame re-entry (beat abandonment):**
   - Never reset a streak to 0 with red failure badges after missed days. One broken streak triggers all-or-nothing abandonment.
   - After missed days, greet calmly ("Welcome back. Pick one 2-minute win or a 15-minute Minimum Viable Session").
2. **Replace unhealthy dopamine with calm, immediate reward:**
   - Every logged set, check-in, or walk triggers subtle Apple `sensoryFeedback` haptics, smooth SwiftUI Gauge/Ring motion, and an immediate concrete metric update (such as Gym ROI cost-per-visit dropping in real time).
   - Never use manipulative slot-machine popups, loud confetti, or guilt notifications.
3. **Eliminate decision fatigue and sensory overload (<= 2 taps default):**
   - Every screen presents **one clear primary action** and calm visual hierarchy.
   - Default view stays predictable and quiet (respecting autistic preference for consistency and low visual noise).
4. **Dual-mode depth for hyperfocus builders:**
   - Default layer: 2-tap capture and single-action coaching brief.
   - Progressive disclosure ("Inspect data" / "Why this score?"): reveals exact scoring weights, correlation sample sizes, HealthKit/Fitatu sync provenance, and raw daily tables for hyperfocus deep dives.
5. **Time blindness and gym-floor friction:**
   - Use Live Activities on the Lock Screen / Dynamic Island for rest timers and quick RIR logging so the phone stays out of social apps between gym sets.
   - On Apple Watch, use Digital Crown for load/RIR and large tap targets for MMC and tension so sets log in under 3 seconds.

## 2. Apple Human Interface Guidelines (native components first)

Always use standard Apple SwiftUI and platform components rather than custom web-style chrome:

- **Navigation:** `NavigationStack`, iOS 18 adaptive `TabView`, `.searchable`, standard `.sheet` / `.inspector` / `.confirmationDialog` presentations.
- **Lists & Forms:** Inset grouped `List` and `Form` with standard `Section` headers/footers and swipe actions (for Undo / Delete reverse states).
- **Data visualization:** Native **Swift Charts** (`Chart`, `BarMark`, `LineMark`, `RuleMark`) and SwiftUI `Gauge` / `ProgressView`.
- **Typography & Iconography:** Dynamic Type text styles (`.largeTitle`, `.title3`, `.headline`, `.body`, `.callout`, `.caption`), `@ScaledMetric` for custom spacing, and **SF Symbols** with semantic rendering.
- **Color & Accessibility:** Semantic system colors (`.primary`, `.secondary`, `.tint`, `.background`, `Color(.systemGroupedBackground)`), automatic Light/Dark Mode, High Contrast, Reduce Motion (`@Environment(\.accessibilityReduceMotion)`), and VoiceOver labels plus `.accessibilityIdentifier` on every interactive element.
- **System surfaces:** `ActivityKit` (Live Activities), `WidgetKit` (Home/Lock Screen widgets), and `AppIntents` (Siri/Shortcuts 1-tap logging).
- **Mechanical guard:** `.swiftlint.yml` bans raw hardcoded `Color(red: ...)` in `Apps/` so semantic Apple system colors remain the default.

## 3. Rules agents get wrong most often

- **Every history chart states its takeaway in words**, above the chart, computed by a tested function.
- **Nothing important is below 11 pt.** Layouts reflow at the largest accessibility sizes instead of shrinking or truncating.
- **Liquid Glass is for navigation and floating controls.** Data sits on opaque surfaces.
- **Haptics confirm a change or a selection**, not every tap.
- **A failed load never looks like "no data"**, and missing data never looks like zero.
- **Watch screens read in about two seconds.**
