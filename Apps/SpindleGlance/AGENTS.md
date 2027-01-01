# SpindleGlance

The file that carries today and tomorrow from the app to its widgets and watch faces.

- On each device only the app writes it. The Watch app gets the content from the iPhone. Widgets read it and send taps back as a `SurfaceAction`.
- The content is `TodayGlance` in `SpindleDomain`. Build it with `TodayGlance.upcoming` in `SpindleAnalytics`.
- `Sources/` has the file and the shared words, free of WidgetKit so it can be tested. `Scenes/` joins the day with the sky and its scene. `Widgets/` has the timeline and gauges both widget extensions use.
- Test in `Tests/` with `swift test --filter SpindleGlance`.
