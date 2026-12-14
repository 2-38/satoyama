"""A failed test must return an error, not a signal or a macOS crash report."""
import json
from pathlib import Path
import subprocess
import tempfile


def main():
    executable = Path(__file__).resolve().parents[1] / ".build" / "test"
    with tempfile.TemporaryDirectory(prefix="satoyama-study-") as folder:
        sample = Path(folder) / "wrong.json"
        sample.write_text(json.dumps([dict(task="walk", role="ask", text="",
                                           expected="deliberately wrong")]))
        cases = [
            ("--promenade",),                        # missing arguments
            ("--promenade", "0", "1"),              # invalid seed
            ("--promenade", str(2**63 - 1), "1"),   # range overflow
            ("--speech", "missing.json"),            # thrown file error
            ("--probe-launch", "--report"),
            ("--probe-launch", "--report", "--smoke"),
            ("--probe-launch", "--saver-fixture", "invalid", "write"),
            ("--probe-launch", "--saver-fixture", "00000000-0000-0000-0000-000000000000"),
            ("--probe-launch", "--movie-frames", "--smoke"),
            ("--probe-launch", "--benchmark", "--days", "invalid"),
            ("--probe-frames", "-1"),
            ("--probe-frames", "0"),
            ("--probe-frames", str(2**63 - 1)),
            ("--speech", sample.name),               # a completed but failed check
        ]
        for args in cases:
            run = subprocess.run([executable, *args], cwd=folder, capture_output=True,
                                 text=True, timeout=15)
            if (run.returncode != 1 or ".swift:" not in run.stderr
                    or "study failed:" not in run.stderr):
                raise SystemExit(f"{args}: expected exit 1, got {run.returncode}, {run.stderr}")
            print(*args, "exit", run.returncode, run.stderr.split(": study failed:")[0])
        if "speech 0 / 1" not in run.stdout:
            raise SystemExit("The negative speech case did not reach its check")


if __name__ == "__main__":
    main()
