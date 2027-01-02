#!/usr/bin/env bash
# Cuts the film's 41.5 seconds out of "Lofi music 001", on the beat. Usage: music.sh <wav> <out.mp3>
ffmpeg -v error -y -ss 3.693 -t 41.46 -i "$1" \
    -af "volume='if(lt(t,2.95),7,0.8)':eval=frame,alimiter=limit=0.9,loudnorm=I=-17:TP=-1.5,afade=t=out:st=39.6:d=1.86" \
    -ar 44100 -b:a 160k "$2"
