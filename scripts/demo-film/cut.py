"""Cuts the raw takes to the beat. Usage: cut.py <folder with takes> (run in the film project)

A piece is (start, seconds) or (start, seconds, hold), where hold freezes the first frame. The times belong to
one set of takes. After a new one, read when the screen changes and put those moments on the film's beats.
"""
import subprocess
import sys

TAKES = sys.argv[1].rstrip("/")


def cut(take, pieces):
    chain = ""
    for index, (start, seconds, *hold) in enumerate(pieces):
        still = hold[0] if hold else 0
        chain += (
            f"[0:v]trim=0:{start + seconds + 0.2},fps=60,trim=start={start}:duration={seconds},"
            f"setpts=PTS-STARTPTS,tpad=start_duration={still}:start_mode=clone[p{index}];"
        )
    chain += "".join(f"[p{index}]" for index in range(len(pieces)))
    chain += f"concat=n={len(pieces)}:v=1,fps=30,format=yuv420p[v]"
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-i", f"{TAKES}/{take}.mp4", "-filter_complex", chain, "-map", "[v]",
         "-c:v", "libx264", "-crf", "14", "-g", "15", "-preset", "fast", "-an", f"assets/{take}.mp4"],
        check=True,
    )


cut("day", [
    (1.73, 3.0), (7.5, 0.75), (9.27, 2.38), (11.6, 0.04, 0.25),  # weigh in, type, save
    (20.63, 0.86, 1.52), (23.17, 0.92),  # two steps of weight
    (25.14, 0.93), (27.48, 0.92), (29.67, 1.23),  # three sets
    (34.2, 2.56),  # back on the day
])
cut("clew", [(0.0, 1.5, 2.5)])
cut("pillar", [(3.2, 1.0, 1.0)])
cut("milestones", [(0.5, 4.0)])
cut("recap", [(3.48, 2.5), (6.9, 1.6)])
