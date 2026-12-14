"""Check the daytime canopies in --report cedars and --report paths.

Pass the two output directories in that order. Read only original 4K PNGs.
This tests the rendered result, including depth and the Metal compiler.
"""
import argparse
from pathlib import Path
import struct
import subprocess


def check(folder, name, box, min_sky, min_green):
    path = folder / (name + ".png")
    with path.open("rb") as stream:
        header = stream.read(24)
    if (header[:8] != b"\x89PNG\r\n\x1a\n"
            or header[12:16] != b"IHDR"
            or header[16:24] != struct.pack(">II", 3840, 2160)):
        raise ValueError(f"{path}: expected the original 3840 x 2160 PNG")
    x, y, right, bottom = box
    width, height = right - x, bottom - y
    raw = subprocess.check_output([
        "ffmpeg", "-nostdin", "-v", "error", "-i", str(path),
        "-vf", f"crop={width}:{height}:{x}:{y},format=rgb24",
        "-frames:v", "1", "-f", "rawvideo", "-",
    ])
    if len(raw) != width * height * 3:
        raise ValueError(f"{path}: incomplete crop")
    dark = sky = green = 0
    for r, g, b in struct.iter_unpack("BBB", raw):
        dark += max(r, g, b) < 22
        sky += min(r, g, b) > 145
        green += g > r + 7 and g > b + 2
    black, bright, leaves = [100 * n / (width * height) for n in (dark, sky, green)]
    ok = black < 5 and bright >= min_sky and leaves >= min_green
    print(f"{name:<8} dark {black:5.2f}%  bright {bright:5.2f}%  "
          f"green {leaves:5.2f}%  {'OK' if ok else 'CHECK'}")
    return ok


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cedars", type=Path)
    parser.add_argument("paths", type=Path)
    args = parser.parse_args()
    # Keep both bright gaps and real foliage. A blank sky must fail too.
    results = [
        check(args.cedars, "shoot", (1536, 0, 2995, 950), 60, 8),
        check(args.cedars, "trees", (614, 0, 3302, 713), 74, 4),
        check(args.paths, "bridge", (2688, 0, 3802, 562), 6, 43),
        check(args.paths, "rain", (2304, 0, 3648, 529), 29, 16),
    ]
    raise SystemExit(0 if all(results) else 1)
