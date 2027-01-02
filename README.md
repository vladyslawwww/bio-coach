<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/hero-light.svg">
  <img alt="Spindle. One turn at a time." src="docs/assets/hero-dark.svg" width="100%">
</picture>

<br />

Spindle is an iPhone and Apple Watch app for training, food, sleep and recovery.<br />
It opens on **one next step**, not a dashboard. Built for busy, ADHD and AuDHD brains.

<br />

<a href="https://vladyslawwww.github.io/spindle/">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/media/spindle-demo-poster.jpg">
    <img alt="Demo: five things to track become five rows in Spindle. Someone weighs in, logs three sets, asks Clew a question, looks at a milestone and a yearly recap, and sees the day covered." src="docs/media/spindle-demo.webp" width="100%">
  </picture>
</a>

**[Watch with sound](https://vladyslawwww.github.io/spindle/)** &middot; **[Try it](#try-it)** &middot; **[How it works](#how-it-works)** &middot; **[Contribute](#contribute)**

<br />

[![Release](https://img.shields.io/github/v/release/vladyslawwww/spindle?include_prereleases&style=flat-square&color=2A57BD&label=latest%20build)](https://github.com/vladyslawwww/spindle/releases)
[![CI](https://img.shields.io/github/actions/workflow/status/vladyslawwww/spindle/ci.yml?branch=develop&style=flat-square&label=checks)](https://github.com/vladyslawwww/spindle/actions/workflows/ci.yml)
[![Platforms](https://img.shields.io/badge/iOS%2018%20%7C%20watchOS%2011-141B3C?style=flat-square)](project.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-7D3D9E?style=flat-square)](LICENSE)

</div>

## What it is like

<table>
  <tr>
    <td width="33%" valign="top">
      <picture>
        <source media="(prefers-reduced-motion: reduce)" srcset="docs/media/weigh-in.jpg">
        <img alt="Tapping Weigh in, entering 82.4 kg, and seeing the next step appear" src="docs/media/weigh-in.webp" width="100%">
      </picture>
      <h3>Do one thing</h3>
      The day says what to do next. Do it, and the next step appears.
    </td>
    <td width="33%" valign="top">
      <picture>
        <source media="(prefers-reduced-motion: reduce)" srcset="docs/media/log-a-set.jpg">
        <img alt="Raising the weight to 24 kg and logging three sets of incline dumbbell press" src="docs/media/log-a-set.webp" width="100%">
      </picture>
      <h3>Log a set</h3>
      Weight and reps are already filled in. One tap logs the set and starts your rest.
    </td>
    <td width="33%" valign="top">
      <img alt="Clew answering how a cut is going, with two numbers, a weight chart and a button to plan next week" src="docs/media/clew.jpg" width="100%">
      <h3>Ask Clew</h3>
      Get a chart and a next step. Clew can also log and change things for you.
    </td>
  </tr>
  <tr>
    <td width="33%" valign="top">
      <img alt="Movement page: a sentence about steps, a bar chart and How do you know" src="docs/media/movement.jpg" width="100%">
      <h3>See how it knows</h3>
      Every page starts with a sentence. The numbers behind it are one tap away.
    </td>
    <td width="33%" valign="top">
      <img alt="A card offering to take the weigh-in off the list, with Try it and Not for me" src="docs/media/suggestion.jpg" width="100%">
      <h3>Let it fit you</h3>
      Skip something often and Spindle offers a change, with the reason. You decide.
    </td>
    <td width="33%" valign="top">
      <img alt="A finished evening reading Today is covered, with five filled rows" src="docs/media/today.jpg" width="100%">
      <h3>Stop when it is enough</h3>
      When the day is covered, Spindle says so. The sky in the app follows the one outside.
    </td>
  </tr>
  <tr>
    <td width="33%" valign="top">
      <img alt="Milestones: 250,000 steps next, with a range of dates and the distance left" src="docs/media/milestones.jpg" width="100%">
      <h3>Watch a milestone come closer</h3>
      No streaks to lose. The dates move with your pace.
    </td>
    <td width="33%" valign="top">
      <img alt="A yearly recap page reading Mind led at 100%, with a bar for each pillar" src="docs/media/recap.jpg" width="100%">
      <h3>Look back</h3>
      Recaps of your week, month, quarter or year, one finding at a time.
    </td>
    <td width="33%" valign="top">
      <img alt="The Everything list with search, starting with Training, Food and Water" src="docs/media/everything.jpg" width="100%">
      <h3>Find everything</h3>
      One searchable list holds every screen, in plain words.
    </td>
  </tr>
</table>

<img alt="Apple Watch reading Time for a drink, 750 mL to go today, with a Log one bottle button" src="docs/media/watch.jpg" width="200" align="right">

**On your wrist too.** The Watch, the widgets and the Lock Screen show the same next step, and most steps can be finished right there.

These are recordings of the real app in the iPhone and Apple Watch simulators with demo data. In the film, the closing "Today is covered" scene is redrawn larger so you can read it.

<br clear="right">

## The five rows

| Row | Fills with |
| --- | --- |
| **Food** | Protein, calories and water, if you track them |
| **Movement** | Steps, or cardio instead |
| **Strength** | A session, or a rest day once your week is on track |
| **Mind** | One check-in. A bad day counts as much as a good one |
| **Sleep** | Hours, and how close bedtime is to your usual |

Nothing counts twice, and nothing missing is guessed.

## What it does

- **Training:** routines, exercise history, rest timer, plate maths, multi-week plans, and short sessions for days with little time
- **Suggestions:** changes that fit your goals and habits, with their numbers, and a way back
- **Health:** Apple Health sync, food by barcode, label, search or recipe with micronutrients, Fitatu import, water, caffeine, supplements and body measurements
- **Looking back:** milestones, recaps and charts for everything you track, in 2D and 3D, with patterns such as sleep and next-day energy, found on the phone
- **Around the app:** widgets, Live Activities, reminders you choose, and your day and training on Apple Watch
- **Clew:** optional chat with your own OpenAI, Anthropic or Gemini key, typed or spoken

## Private by design

- Your records stay on your iPhone. There is no Spindle account or server.
- Logging, charts and plans work offline and without an AI key.
- Your key stays in the Keychain. When you use Clew, it sends your messages and the training, food and health data it needs to the AI provider you chose. Calendar titles, detailed Apple Health records and photos have their own switches.
- Scanning a new barcode sends only its digits to [Open Food Facts](https://openfoodfacts.org). Labels are read and foods searched on your iPhone.
- Web research is off until you turn it on. It sends search words to Wikipedia, Europe PMC, Exa and Google.

Spindle is a personal training and habit app. It does not diagnose or treat anything.

## Try it

Spindle is not on the App Store yet. You need a Mac with Apple silicon and Xcode 27.

**In the Simulator, without building**

1. Download `SpindleIOS-simulator-arm64.zip` from the newest [release](https://github.com/vladyslawwww/spindle/releases).
2. Unzip it and drag `SpindleIOS.app` onto a running iPhone Simulator.
3. Open Spindle.

**From source**

```bash
git clone https://github.com/vladyslawwww/spindle.git
cd spindle
brew bundle --file=Brewfile
./scripts/bootstrap.sh
./scripts/verify-ios-app.sh
```

**On your own iPhone or Watch**, follow the [signing steps](docs/getting-started.md#install-an-experimental-build).

> [!NOTE]
> This is an early version. The new design is tested in the iPhone and Apple Watch simulators, and testing on real devices is still to come. [Tell us what breaks](https://github.com/vladyslawwww/spindle/issues/new/choose).

| Build | Best for |
| --- | --- |
| [Experimental](https://github.com/vladyslawwww/spindle/releases?q=exp&expanded=true) | Trying the newest work. Built most nights |
| [Stable](https://github.com/vladyslawwww/spindle/releases/latest) | An older, longer-tested version from before the new design |

## How it works

Spindle is written in Swift 6 and SwiftUI. Scores and patterns come from plain, tested rules, not from an AI model.

```mermaid
flowchart LR
    Sources["Apple Health, Fitatu, Watch, Calendar, you"] --> Sync["Sync: remove duplicates"]
    Sync --> Store["Storage on your device"]
    Store --> Rules["Rules: rows, plans, patterns"]
    Rules --> Apps["iPhone, Watch, widgets"]
    Rules --> Clew["Clew, with your key"]
    Clew --> Apps
```

See the [architecture map](docs/architecture/generated-map.md) and the [decisions](docs/decisions/README.md) behind it.

## Contribute

People and coding agents follow the same path: pick an [open task](https://github.com/vladyslawwww/spindle/issues), branch from `develop`, and run the checks.

```bash
./scripts/check.sh --changed   # while you work
./scripts/check.sh --all       # before a pull request
```

| Start with | To learn |
| --- | --- |
| [Getting started](docs/getting-started.md) | Setup for people and for Claude Code, Codex, OpenCode, Antigravity and T3 Code |
| [Contributing](CONTRIBUTING.md) | How an idea becomes a merged change |
| [Design guide](docs/design/spindle.md) and [brandbook](https://vladyslawwww.github.io/spindle/briefs/spindle-brandbook.html) | Colours, words and screen patterns |
| [Scope](SCOPE.md) | What Spindle will and will not do |
| [Testing](docs/testing-guide.md) | What we test, and why |
| [Security](SECURITY.md) | How to report a problem in private |

## Credits

Demo film made with [HyperFrames](https://github.com/heygen-com/hyperframes). Its music, sounds and rebuild steps are listed in [docs/media](docs/media/README.md). Headlines use [Familjen Grotesk](Apps/SpindleBrand/Resources/FamiljenGrotesk-OFL.txt).

Released under the [MIT License](LICENSE).
