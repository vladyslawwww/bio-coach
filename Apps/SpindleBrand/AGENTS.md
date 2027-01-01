# SpindleBrand

The Spindle symbol, colours and headline font. The iPhone app, widgets and Watch app compile these files directly.

- Import SwiftUI only. No app types, stores or packages.
- The five dyes mean the five pillars, in a fixed order. Actions, selection and status use ink.
- Colours live in `Resources/SpindleTokens.xcassets`, each with light, dark and high-contrast values.
- `SpindleSky` and `SpindleScene` hold the colours of the day and the scene of each next action. `Tests/` checks the contrast of every minute, so run it after changing either.
- After changing a shape or colour, run `./scripts/render-brand.sh` to redraw the app icons and logo files.
- Test geometry in `Tests/` with `swift test --filter SpindleBrand`.
