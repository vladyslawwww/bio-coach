#!/usr/bin/env bash
# Makes a looping WebP for the README. Usage: loops.sh src start seconds fps width out quality
t=$(mktemp -d); ffmpeg -v error -ss $2 -t $3 -i $1 -vf "fps=$4,scale=$5:-2:flags=lanczos" $t/%04d.png
n=$(ls $t | wc -l); d=$((1000/$4)); last=$(printf %04d $n)
a=(); for f in $t/*.png; do a+=("$f"); done; unset 'a[${#a[@]}-1]'
img2webp -loop 0 -mixed -min_size -lossy -q $7 -m 4 -d $d "${a[@]}" -d 1600 $t/$last.png -o $6 >/dev/null 2>&1; ls -la $6; rm -rf $t
