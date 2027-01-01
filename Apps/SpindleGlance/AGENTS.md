# SpindleGlance

The file that carries today and tomorrow from the app to its widgets and watch faces.

- The app is the only writer on iPhone. Widgets read it and send taps back as a `SurfaceAction`.
- The content is `TodayGlance` in `SpindleDomain`. Build it with `TodayGlance.upcoming` in `SpindleAnalytics`.
- Test in `Tests/` with `swift test --filter SpindleGlance`.
