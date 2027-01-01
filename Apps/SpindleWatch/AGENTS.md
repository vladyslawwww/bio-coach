# Apps/SpindleWatch surface rules

- Readable in two seconds: one fact and one action per page, Digital Crown for numbers, a haptic for every saved tap.
- Depend ONLY on `SpindleDomain` and `SpindleSync`, plus the shared sources in `SpindleGlance` and `SpindleBrand`. Never pull in `SpindleCoach` or analytics: the iPhone does the math and sends a `WatchHandoff`.
- Everything works without the iPhone. `WatchDay` shows a tap at once, and `WatchInbox` on the iPhone counts it once however often it is sent.
- `Widgets/` holds the watch face widgets. They only read `TodayGlanceFile` and open the matching page.
