# Shared with the widget extension

- Live Activity content and the intents behind buttons. The app and the widget extension compile both.
- Every intent is a `LiveActivityIntent`, so it runs in the app's process, where `SurfaceHandler` does the work.
- Live Activities show exercise and step names. Never put sleep, weight, mood or other health values in them.
