"""Check the daytime canopies in --report cedars and --report paths.

Pass the two output directories in that order. Read only original 4K PNGs.
This tests the rendered result, including depth and the Metal compiler.
"""
import argparse
import math
from pathlib import Path
import struct
import subprocess

IMAGE_WIDTH = 3840
IMAGE_HEIGHT = 2160
_IHDR_PREFIX = (
    b"\x89PNG\r\n\x1a\n"
    + struct.pack(">I4sII", 13, b"IHDR", IMAGE_WIDTH, IMAGE_HEIGHT)
)


def _is_int(value):
    return isinstance(value, int) and not isinstance(value, bool)


def _is_percentage(value):
    return (isinstance(value, (int, float))
            and not isinstance(value, bool)
            and 0 <= value <= 100
            and math.isfinite(value))


def _validate_box(path, box):
    try:
        x, y, right, bottom = box
    except (TypeError, ValueError) as exc:
        raise ValueError(f"{path}: invalid crop box {box!r}") from exc
    if (not all(_is_int(coord) for coord in (x, y, right, bottom))
            or x < 0 or y < 0
            or right <= x or bottom <= y
            or right > IMAGE_WIDTH or bottom > IMAGE_HEIGHT):
        raise ValueError(
            f"{path}: crop box {box!r} must be within "
            f"0..{IMAGE_WIDTH} x 0..{IMAGE_HEIGHT} with positive size"
        )
    return x, y, right - x, bottom - y


def check(folder, name, box, min_sky, min_green):
    path = folder / (name + ".png")
    if not _is_percentage(min_sky) or not _is_percentage(min_green):
        raise ValueError(
            f"{path}: thresholds min_sky={min_sky!r}, min_green={min_green!r} "
            f"must be finite percentages in 0..100"
        )
    x, y, width, height = _validate_box(path, box)
    with path.open("rb") as stream:
        header = stream.read(24)
    if header != _IHDR_PREFIX:
        raise ValueError(f"{path}: expected the original 3840 x 2160 PNG")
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
