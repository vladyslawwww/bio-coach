# ADR-0020: The Day in the Colours of the Sky

- **Status:** Accepted
- **Date:** 2027-01-01
- **Decided by:** Owner (#173), details in #200

## Context
The owner wants a calm app that people like to open, in colours that match the light outside, with a scene for the next action. iPhone, widgets and Watch must feel like one thing. Readability comes first.

## Decision
1. **One next step.** `NextStep` picks the action and its words in `SpindleDomain`. The iPhone, widgets and Watch all show it, so they cannot disagree.
2. **One engine.** `SpindleSky` and `SpindleScene` in `SpindleBrand` draw everything from numbers: five threads and one light. There are no image or video files, so scenes can turn into each other and work at any size.
3. **The sun comes from the time zone.** `Daylight` uses the main city of the zone. It can be off by more than half an hour in a wide zone, which is fine for colour and not worth asking for a location.
4. **Light and dark never blend.** The look switches at sunrise and at sunset, because text would be unreadable halfway. Tests check every pillar colour at 4.5:1 or more for every five minutes of the day.
5. **People can opt out.** The look can stay dark, stay light or match the iPhone. Increase Contrast turns the sky off. Scenes stand still with Reduce Motion, the calm setting and Low Power Mode.

## Alternatives rejected
- **Location or weather:** a permission and a network request, for a small gain.
- **Video or Lottie files:** they cannot follow the sky or change into each other, and they make the app larger.
- **A moving widget:** iOS does not run animations there. Widgets get a still scene and are redrawn when the light changes.
