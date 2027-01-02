#!/usr/bin/env bash
# Makes the looping WebPs and the web version of the film. Usage: loops.sh <film project> <film.mp4>
cd "$(git rev-parse --show-toplevel)" || exit 1
day=$1/assets/day.mp4 film=$2 media=docs/media
work=$(mktemp -d)
ffmpeg -v error -f lavfi -i "color=white:s=48x48,format=rgba,geq=r='if(gt(hypot(X-24,Y-24),21),255,140)':g='if(gt(hypot(X-24,Y-24),21),255,150)':b='if(gt(hypot(X-24,Y-24),21),255,190)':a='if(gt(hypot(X-24,Y-24),23.5),0,if(gt(hypot(X-24,Y-24),21),255,165))'" \
    -frames:v 1 "$work/dot.png"

loop() { # out, source, start, seconds, frames a second, width, quality, taps as "time x y"
    local out=$1 source=$2 start=$3 seconds=$4 fps=$5 width=$6 quality=$7
    shift 7
    local chain="[0:v]scale=$width:-2:flags=lanczos[v0]" n=0 at x y
    for tap in "$@"; do
        read -r at x y <<<"$tap"
        chain+=";[v$n][1:v]overlay=$((x - 24)):$((y - 24)):enable='between(t,$at-0.25,$at+0.1)'[v$((n + 1))]"
        n=$((n + 1))
    done
    rm -rf "$work/frames"
    mkdir "$work/frames"
    ffmpeg -v error -ss "$start" -t "$seconds" -i "$source" -i "$work/dot.png" \
        -filter_complex "$chain;[v$n]fps=$fps[out]" -map "[out]" "$work/frames/%04d.png"
    local frames=("$work"/frames/*.png) last
    last=$((${#frames[@]} - 1))
    img2webp -loop 0 -mixed -min_size -lossy -q "$quality" -m 4 -d $((1000 / fps)) "${frames[@]:0:$last}" \
        -d 1600 "${frames[$last]}" -o "$media/$out.webp" >/dev/null 2>&1
    # What people see who asked for less motion.
    ffmpeg -v error -y -i "${frames[$last]}" -q:v 3 "$work/last.jpg"
    [ "$out" = spindle-demo ] || cp "$work/last.jpg" "$media/$out.jpg"
}
loop weigh-in "$day" 1.3 5.1 12 420 82 "1.0 210 452" "2.7 367 104"
loop log-a-set "$day" 7.6 5.9 12 420 82 \
    "0.74 364 329" "1.2 364 329" "2.12 210 568" "3.05 210 651" "3.97 210 651"
loop spindle-demo "$film" 0 41.4 12 880 46
ffmpeg -v error -y -ss 35.9 -i "$film" -frames:v 1 -q:v 3 "$media/spindle-demo-poster.jpg"
ffmpeg -v error -y -i "$film" -c:v libx264 -preset veryslow -crf 25 -pix_fmt yuv420p -movflags +faststart \
    -c:a aac -b:a 128k "$media/spindle-demo.mp4"
rm -rf "$work"
ls -l "$media"
