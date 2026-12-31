# Demo media

Every app screen here is a recording of Spindle in the iPhone Simulator, or a still from the Apple Watch Simulator, with demo data. Tap dots were added at the points that were tapped, and waiting time was cut.

The film's "Today is covered" scene is redrawn at full width, with the app's own labels and colours, so the text is readable on a phone.

| File | Used for |
| --- | --- |
| `spindle-demo.mp4` | The 35-second film with sound, on the [project site](https://vladyslawwww.github.io/bio-coach/) |
| `spindle-demo.webp` | The same film, silent and looping, in the README |
| `weigh-in.webp`, `log-a-set.webp` | Short loops of one action |
| `social-preview.png` | The card shown when someone shares the repository |

## Change the film

The film is a web page that [HyperFrames](https://github.com/heygen-com/hyperframes) 0.10.85 turns into video. Its source is in [scripts/demo-film](../../scripts/demo-film/index.html).

1. Build the app and boot an iPhone 17 Pro simulator. Record the takes with `scripts/demo-film/take.sh a`, `coach`, `every cloth` and `pillar`.
2. Start a project with `npx hyperframes@0.10.85 init film`, and copy in `index.html` and `cut.py`.
3. Run `python3 cut.py <folder with takes>/`. Add `assets/fonts/FamiljenGrotesk-Bold.ttf`, `assets/watch.png`, `assets/music.mp3` and `assets/sfx/click-soft.mp3`.
4. Run `npx hyperframes@0.10.85 check`, then `render --quality delivery -o out.mp4`.
5. Make the README loops with `loops.sh`.

HyperFrames sends usage data unless you set `DO_NOT_TRACK=1`.

## Credits

- **Music:** [Lofi music 001](https://commons.wikimedia.org/wiki/File:Lofi_music_001.wav) by Luisalvaz, CC0
- **Click sound:** from the HyperFrames library, [Pixabay Content License](https://pixabay.com/service/license-summary/)
- **Headline font:** Familjen Grotesk, SIL Open Font License
