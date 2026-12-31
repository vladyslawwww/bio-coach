#!/usr/bin/env bash
# Records one take of Spindle in a booted iPhone Simulator with demo data.
# Usage: AGENT_DEVICE=agent-device scripts/demo-film/take.sh a|coach|every|pillar [indigo|cloth]
AD=${AGENT_DEVICE:-agent-device}
cd "$(git rev-parse --show-toplevel)" || exit 1
look=${2:-indigo}
mkdir -p .build/film/raw
case $1 in a) s=todayEmpty;; coach) s=coachPopulated;; *) s=todayPopulated;; esac
$AD open io.github.vladyslawwww.spindle --relaunch --no-snapshot --launch-args "--spindle-scenario" --launch-args $s \
    --launch-args -spindle.design.appearance --launch-args "$look" --launch-args -AppleLocale --launch-args en_US \
    --launch-args -AppleLanguages --launch-args "(en)" >/dev/null; sleep 2
cd .build/film/raw; rm -f $1-$look.mp4
$AD record start $1-$look.mp4 --scope device --hide-touches >/dev/null 2>&1
T0=$(python3 -c 'import time;print(time.time())')
t(){ python3 -c "import time,sys;print(round(time.time()-$T0,2),*sys.argv[1:])" "$@"; }
p(){ t "$@"; $AD press "$@" 2>&1 | grep -iE "error" ; sleep ${Z:-1.3}; }
sleep 1.2
case $1 in
a) p 'label="Weigh in"'; t fill; $AD fill 360 198 82.4 | grep -i error; sleep .5
   Z=2.6 p 'label="Save"'; p 'label="Start training instead"'; p 'label="Pick an exercise"'
   t fill; $AD fill 201 822 "Incline Dumbbell" 2>&1 | grep -i error; sleep .8; $AD screenshot pick.png --pixel-density 1 >/dev/null
   p 200 446; p 'label="Weight up"'; p 'label="Weight up"'; Z=1.6 p 'label="Log set 1"'; Z=1.6 p 'label="Log set 2"'; Z=2 p 'label="Log set 3"'
   $AD screenshot log.png --pixel-density 1 >/dev/null; Z=1.6 p 'label="Done"'; Z=3 p 38 84; $AD screenshot end.png --pixel-density 1 >/dev/null;;
coach) for i in 1 2 3; do t scroll; $AD scroll down 0.4 2>&1 | grep -i error; sleep 1; done;;
every) p 'label="Everything"'; t fill; $AD fill 'label="Search"' "sleep" 2>&1 | grep -i error; sleep 1.5;;
pillar) p 'label="Longevity, 9,420 steps, 7.6 h sleep"'; p 200 420; p 'label="How do you know?"'; sleep 1;;
esac
$AD record stop --hide-touches 2>&1 | grep -i error; ls -la $1-$look.mp4 2>/dev/null || ls -t | head -3
