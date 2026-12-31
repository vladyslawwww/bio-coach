# Getting started (humans and external agents)

This guide gets a new contributor or external coding agent running on Bio-Coach in under five minutes.

## 1. Prerequisites (macOS)

- macOS 15+ with Swift 6 (CommandLineTools or Xcode 16+)
- Homebrew (`brew`)
- GitHub CLI (`gh`) authenticated if claiming issues or opening PRs

## 2. One-command workspace bootstrap

```bash
git clone https://github.com/vladyslawwww/bio-coach.git
cd bio-coach
brew bundle --file=Brewfile
./scripts/bootstrap.sh
```

`./scripts/bootstrap.sh` installs `lefthook` git hooks, generates `BioCoach.xcodeproj` from `project.yml`, and runs the full deterministic verification suite (`./scripts/check.sh --all`).

To build `BioCoachIOS` for the simulator or an iPhone, install Xcode 27 or newer and select it. Coach's chat components need Swift 6.4 ([ADR-0015](decisions/ADR-0015-openui-components-in-coach-chat.md)). When Xcode asks, trust the OpenUI macros:

```bash
sudo xcode-select -s /Applications/Xcode.app
sudo xcodebuild -license accept
xcodebuild -runFirstLaunch
./scripts/verify-ios-app.sh --check-env
```

## Install an experimental build

Open an experimental tag under [GitHub Releases](https://github.com/vladyslawwww/bio-coach/releases). Download the archive and `SHA256SUMS` from the same release. Run `shasum -a 256 -c SHA256SUMS` after downloading both archives.

- **Simulator on Apple silicon:** Extract `BioCoachIOS-simulator-arm64.zip`. Boot an iPhone Simulator, then drag `BioCoachIOS.app` onto it and open BioCoach. To try the embedded Watch app, pair a Watch simulator with that iPhone.
- **Physical iPhone:** Check out the exact experimental tag and run `./scripts/gen-xcode.sh`. In Xcode, sign in with your Apple Developer account. Choose your development team and automatic signing for BioCoachIOS and its embedded Watch app and widget. Provision HealthKit, Background Delivery, and Clinical Health Records on the iPhone app ID and the `group.dev.biocoach.ios` App Group on the iPhone app and widget IDs. Connect and trust the iPhone, enable Developer Mode, select it in the BioCoachIOS scheme, and press Run. Use a paired Watch for companion testing. See [Apple's physical device signing instructions](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices).

To rebuild the archives, run `./scripts/build-experimental.sh` from the tagged source. It also builds and verifies the unsigned arm64 iPhone app. The iPhone installation step uses your team's provisioning profile.

### Apple Health and progress photos

Open **Health Settings** and choose **Connect / Sync Apple Health**. Bio-Coach refreshes when iOS delivers a HealthKit change and when the app returns to the foreground. iOS controls when background changes arrive.

Edit calories and macros in **Health → Settings → Nutrition Goals**. BioCoach Setup is available from Today and Health Settings. The Coach clipboard menu opens the survey and setup. Add your preferred name, age, work, diet, lifestyle, and any illnesses or conditions you want Coach to consider. You can clear saved answers individually.

Use **Log Alcohol or Medication** in Health Settings for a dated entry. Swipe a recent entry to delete it. Add a brand and ingredients per serving when configuring supplements. Coach can read the labels and intake records.

Run **Reassess Goals & Approach** after a change in work, health, schedule, or goals. The survey saves the updated workout target and measurement cadence and keeps a local history.

Enable **Routine & measurement reminders** in Today's schedule. You can start a morning or evening Live Activity from the routine card. Home Screen widgets support quick water, supplements, and routine actions.

Configure Exa or Gemini Google Search in Coach's AI Settings. Turn on **Allow public web research** there to let Coach search without asking each time. Coach shows each query it sent and which services received it. The app blocks queries that contain your full saved name, an email address, or a long number.

Choose **Write Bio-Coach logs to Apple Health** in Health Settings to sync supported workouts, body measurements, water, and caffeine after granting iOS access. Bio-Coach tracks its own exported records so corrections and deletions can sync too.

Health Settings also offers separate iOS access for detailed Apple Health data, clinical records, and medications. In **Coach → AI Settings**, enable the categories you want your configured provider to receive, including detailed Apple Health records and saved progress photos.

### Gym inventory

Open **Train → Gym Profiles** to set your current gym and list its equipment. Use **Add Machine** to enter a machine, its exercise, and your settings by hand. Tap a machine to edit it or swipe to remove it. To set one up from a picture, use **Add Machines with Coach**, take a photo, and send it with your request. In Train, press and hold an exercise to find **Swap Exercise** when the current gym has matching alternatives.

## 3. Setting up your own coding agent

All harnesses share one canonical rule file (`AGENTS.md`) and one canonical skills folder (`.agents/skills/`). No manual copying is required:

| Harness | What it reads automatically | Extra step required |
| --- | --- | --- |
| **OpenCode** | `opencode.json`, `AGENTS.md`, `.opencode/skills/` | None |
| **Codex** | `.codex/config.toml`, `AGENTS.md`, `.codex/skills/` | None |
| **Antigravity** | `.agent/rules/biocoach.md`, `AGENTS.md`, `.agent/skills/` | None |
| **Claude Code** | `CLAUDE.md` (`@AGENTS.md`), `.claude/settings.json`, `.claude/skills/` | Allow repo hooks when prompted |
| **T3 Code** | `AGENTS.md`, `.agents/skills/`, `device_*` and `pull_request_*` MCP tools | None |

## 4. Standard contributor and agent loop

1. **Find work:**
   ```bash
   gh issue list --label "status:ready" --label "agent:claimable" --state open
   ```
2. **Claim and branch from `develop`:**
   ```bash
   ISSUE=12
   SLUG="workout-log"
   git fetch origin develop
   git checkout -b "issue-${ISSUE}-${SLUG}" origin/develop
   ./scripts/issue-handoff.sh claim "$ISSUE"
   ```
3. **Research before coding:** Run `./scripts/symbol-check.sh --list` and read [architecture/generated-map.md](architecture/generated-map.md) so you reuse existing types and helpers instead of re-implementing them.
4. **Build vertically with TDD:** Implement one Acceptance Criterion (`AC-N`) at a time and commit each green change.
5. **Regenerate diagrams if architecture or symbols changed:**
   ```bash
   ./scripts/gen-docs.sh
   ```
6. **Verify and open a PR into `develop`:**
   ```bash
   ./scripts/check.sh --all
   ```
   Open a PR targeting `develop` with `Closes #<N>`, the Acceptance Criteria proof table, and the Hit every surface checklist.
7. **Pausing mid-issue:** Never leave silent WIP. Run `./scripts/issue-handoff.sh pause "$ISSUE" --summary "Completed domain model" --next "Add unit tests"` so another agent or human can pick up immediately.
