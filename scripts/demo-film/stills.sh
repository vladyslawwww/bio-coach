#!/usr/bin/env bash
# Photographs Spindle's screens with demo data, for the README, the site and the brandbook.
# Usage: AGENT_DEVICE=agent-device UDID=<iPhone> WATCH_UDID=<Apple Watch> scripts/demo-film/stills.sh
: "${UDID:?the iPhone simulator, from xcrun simctl list}"
: "${WATCH_UDID:?the Apple Watch simulator}"
ad() { "${AGENT_DEVICE:-agent-device}" "$@" --platform ios --udid "$UDID"; }
cd "$(git rev-parse --show-toplevel)" || exit 1
raw=$PWD/.build/film/stills
mkdir -p "$raw"
open() { # scenario, minutes after midnight for the sky, clock
    xcrun simctl status_bar "$UDID" override --time "$3" --batteryState charged --batteryLevel 100 \
        --cellularBars 4 --wifiBars 3
    ad open io.github.vladyslawwww.spindle --relaunch --no-snapshot --launch-args --spindle-scenario \
        --launch-args "$1" --launch-args --spindle-minute --launch-args "$2" \
        --launch-args -spindle.design.appearance --launch-args day --launch-args -AppleLocale --launch-args en_US \
        --launch-args -AppleLanguages --launch-args "(en)" >/dev/null
    sleep 3
}
press() { ad press "$1" --settle 2>&1 | grep -iE error; sleep 1.3; }
photo() {
    ad screenshot "$raw/$1.png" --pixel-density 3 >/dev/null
    ffmpeg -v error -y -i "$raw/$1.png" -vf scale=600:-2:flags=lanczos -q:v 3 "docs/media/$1.jpg"
}
open todayEmpty 450 7:30; photo new-day
open todayPopulated 1150 19:10; photo today
open todayPopulated 560 9:20; press 'label="Everything"'; photo everything
open todayPopulated 1030 17:10; press 'label="Movement, 9,420 steps"'; photo movement
open todaySuggestions 785 13:05; ad scroll down >/dev/null; sleep 1.5; photo suggestion
open todayMilestones 1085 18:05; photo milestones
open clewPopulated 750 12:30; photo clew
open todayRecaps 1210 20:10; press 'label="Year"'; press 'label="Next"'; sleep 1.5; photo recap
xcrun simctl launch --terminate-running-process "$WATCH_UDID" io.github.vladyslawwww.spindle.watchkitapp \
    --spindle-scenario watchDrink >/dev/null
sleep 5
xcrun simctl io "$WATCH_UDID" screenshot "$raw/watch.png" 2>/dev/null
ffmpeg -v error -y -i "$raw/watch.png" -q:v 3 docs/media/watch.jpg
ls -l docs/media/*.jpg
