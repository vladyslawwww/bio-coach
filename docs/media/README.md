# Demo media

Every app screen here comes from Spindle in the iPhone or Apple Watch Simulator with demo data. In the film and the loops, tap dots were added where the screen was tapped, and waiting time was cut.

The film's "Today is covered" scene is redrawn at full width, with the app's own labels and colours, so the text is readable on a phone.

| File | Used for |
| --- | --- |
| `spindle-demo.mp4` | The 41-second film with sound, on the [project site](https://vladyslawwww.github.io/spindle/) |
| `spindle-demo.webp` | The same film, silent and looping, in the README |
| `spindle-demo-poster.jpg` | The film as a still, for people who ask for less motion |
| `weigh-in.webp`, `log-a-set.webp` | Short loops of one action, each with a still |
| `social-preview.png` | The card shown when someone shares the project site or the repository |
| The other `.jpg` files | One screen each |

## Make them again

The scripts are in [scripts/demo-film](../../scripts/demo-film). Build the app, and boot an iPhone 17 Pro and an Apple Watch Series 11 (46 mm) with it installed. `AGENT_DEVICE` is the path of [agent-device](https://www.npmjs.com/package/agent-device), which taps the screen.

1. **Stills:** `AGENT_DEVICE=... UDID=... WATCH_UDID=... scripts/demo-film/stills.sh`.
2. **Takes:** run `AGENT_DEVICE=... UDID=... scripts/demo-film/take.sh` with `day`, `clew`, `pillar`, `milestones` and `recap`. They land in `.build/film/raw`.
3. **Project:** start one with `npx hyperframes@0.10.85 init film`. Copy in `index.html`, `cut.py` and `music.sh`. Add `assets/fonts/FamiljenGrotesk-Bold.ttf`, `assets/watch.png` and `assets/sfx/click-soft.mp3`.
4. **Cut:** run `python3 cut.py <folder with takes>` and `music.sh <wav> assets/music.mp3` in the project. A new take needs new times in `cut.py`.
5. **Film:** run `npx hyperframes@0.10.85 check`, then `render --quality delivery -o film.mp4`.
6. **Loops, poster and web film:** `scripts/demo-film/loops.sh <project> <film.mp4>`.
7. **Social card:** `scripts/demo-film/social.sh`. GitHub shows its own card until someone uploads this one in the repository settings.

[HyperFrames](https://github.com/heygen-com/hyperframes) turns the web page into video. It sends usage data unless you set `DO_NOT_TRACK=1`.

## Credits

- **Music:** [Lofi music 001](https://commons.wikimedia.org/wiki/File:Lofi_music_001.wav) by Luisalvaz, CC0
- **Click sound:** from the HyperFrames library, [Pixabay Content License](https://pixabay.com/service/license-summary/)
- **Headline font:** Familjen Grotesk, SIL Open Font License
