#!/usr/bin/env bash
# Records one take of Spindle in a booted iPhone Simulator with demo data.
# Usage: AGENT_DEVICE=agent-device UDID=<simulator> scripts/demo-film/take.sh day|clew|pillar|milestones|recap
# Prints the seconds of every tap, which cut.py needs.
: "${UDID:?the iPhone simulator, from xcrun simctl list}"
ad() { "${AGENT_DEVICE:-agent-device}" "$@" --platform ios --udid "$UDID"; }
cd "$(git rev-parse --show-toplevel)" || exit 1
mkdir -p .build/film/raw
case $1 in
day) scenario=todayEmpty minute=450 ;;
clew) scenario=clewPopulated minute=750 ;;
pillar) scenario=todayPopulated minute=1030 ;;
milestones) scenario=todayMilestones minute=1085 ;;
recap) scenario=todayRecaps minute=1210 ;;
*) sed -n '2,4p' "$0"; exit 2 ;;
esac
# The clock on the screen says the same as the sky.
xcrun simctl status_bar "$UDID" override --time "$(printf '%d:%02d' $((minute / 60)) $((minute % 60)))" \
    --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
ad open io.github.vladyslawwww.spindle --relaunch --no-snapshot --launch-args --spindle-scenario \
    --launch-args "$scenario" --launch-args --spindle-minute --launch-args "$minute" \
    --launch-args -spindle.design.appearance --launch-args day --launch-args -AppleLocale --launch-args en_US \
    --launch-args -AppleLanguages --launch-args "(en)" >/dev/null
sleep 3
cd .build/film/raw || exit 1
rm -f "$1.mp4"
ad record start "$1.mp4" --scope device --hide-touches >/dev/null 2>&1
start=$(python3 -c 'import time; print(time.time())')
note() { python3 -c "import time, sys; print(round(time.time() - $start, 2), *sys.argv[1:])" "$@"; }
press() {
    note "$@"
    ad press "$@" 2>&1 | grep -iE "error"
    sleep "${pause:-1.3}"
}
sleep 1.5
case $1 in
day)
    press 'label="Weigh in"'
    note fill
    ad fill 360 198 82.4 | grep -i error
    sleep .5
    pause=3.5 press 'label="Save"'
    press 'label="Start training instead"'
    press 'label="Pick an exercise"'
    note fill
    ad fill 201 822 "Incline Dumbbell" 2>&1 | grep -i error
    sleep .8
    press 200 446
    press 'label="Weight up"'
    press 'label="Weight up"'
    for set in 1 2 3; do pause=1.8 press "label=\"Log set $set\""; done
    pause=1.6 press 'label="Done"'
    pause=3 press 38 84
    ;;
clew | milestones) sleep 3 ;;
pillar)
    press 'label="Movement, 9,420 steps"'
    press 'label="How do you know?"'
    sleep 1
    ;;
recap)
    pause=1.8 press 'label="Year"'
    for _ in 1 2 3 4; do pause=2 press 'label="Next"'; done
    ;;
esac
ad record stop --hide-touches 2>&1 | grep -i error
ls -l "$1.mp4"
