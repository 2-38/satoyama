#!/usr/bin/env python3
"""Compare camera paths from the same recorded meetings, without an LLM.

In a copy of a report directory containing an isolated encounter.plist, run
  "$app" --report turns --lens-only --flat-focus > previous.log
  "$app" --report turns --lens-only > current.log
Add --portrait-shot or --quiet-orbit to both invocations for another view.
Run this script with pairs of log paths. It checks equal replay times, not
pixel-level occlusion. No user data is read outside the files passed in.
"""

import argparse
from math import isfinite
from pathlib import Path


def read(path):
    sequence = []
    replay = None
    for line in path.read_text().splitlines():
        fields = line.split()
        if fields[:1] == ["replay"]:
            replay = tuple(fields[1:])
        if fields[:1] != ["lens"]:
            continue
        frame, tick, phase, front, car = map(int, fields[1:6])
        back, yaw, pitch, radius, edge, gap = map(float, fields[6:])
        if not all(map(isfinite, (back, yaw, pitch, radius, edge, gap))) or radius <= 0:
            raise ValueError(f"{path}: invalid camera at frame {frame}")
        sequence.append(((frame, tick, phase), front, car, back, edge))
    if not sequence or not replay or replay[-1] != "true":
        raise ValueError(f"{path}: missing or incomplete replay")
    return replay, sequence


def totals(shots):
    for phase, title in [(0, "request"), (10, "invite"), (12, "approach"), (13, "walk")]:
        takes = [[row for row in shot if row[0][2] == phase] for shot in shots]
        frames = [frame for take in takes for frame in take]
        if not frames:
            continue
        steady = [frame for take in takes for frame in take[40:]]
        print(title, len(frames), sum(edge > 0.87 for *_, edge in frames),
              sum(edge >= 1 for *_, edge in frames),
              sum(bool(front & 9) for _, front, *_ in frames),
              sum(bool(row[2]) for row in frames),
              sum(row[3] > 0.43 for row in steady), len(steady))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("paths", nargs="+", type=Path, metavar="LOG")
    paths = parser.parse_args().paths
    if len(paths) % 2:
        parser.error("pass one or more pairs of before/after logs")
    before, after = [], []
    for old, new in zip(paths[::2], paths[1::2]):
        (time1, a), (time2, b) = read(old), read(new)
        if time1 != time2 or [row[0] for row in a] != [row[0] for row in b]:
            parser.error(f"timeline mismatch: {old} and {new}")
        before.append(a)
        after.append(b)
    for title, shots in [("before", before), ("after", after)]:
        print(title, "frames edge outside person car background steady")
        totals(shots)


if __name__ == "__main__":
    main()
