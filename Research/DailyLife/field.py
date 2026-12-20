"""Run the same offscreen survey against two local Satoyama source trees."""
import argparse
import pathlib
import re
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=pathlib.Path, help="Repository root for the version to measure")
    parser.add_argument("--five-years", action="store_true", help="Use 60 villages and skip the hourly columns")
    parser.add_argument("--group", nargs=2, type=int, metavar=("INDEX", "COUNT"), default=(0, 1))
    opts = parser.parse_args()
    index, count = opts.group
    if not 0 <= index < count <= (60 if opts.five_years else 20):
        parser.error("Group index must start at 0 and be less than the group count and village count.")
    source = opts.source.resolve(strict=True)
    manifest = (source / "test.sh").read_text(encoding="utf-8")
    files = re.search(r"Sources/\{([a-zA-Z0-9_,]+)\}\.swift Tests/\*\.swift", manifest)
    if not files:
        parser.error("The simulation source list in test.sh has changed.")
    swift = [source / "Sources" / f"{name}.swift" for name in files.group(1).split(",")]
    study = pathlib.Path(__file__).resolve().with_name("FieldStudy.swift")
    with tempfile.TemporaryDirectory(prefix="satoyama-field-") as folder:
        root = pathlib.Path(folder)
        (root / "Assets").symlink_to(source / "Assets", target_is_directory=True)
        program = root / "survey"
        subprocess.run(["xcrun", "swiftc", "-O", *swift, study, "-o", program], cwd=root, check=True)
        args = ["--five-years"] if opts.five_years else []
        subprocess.run([program, "--group", str(index), str(count), *args], cwd=root, check=True)


if __name__ == "__main__":
    main()
