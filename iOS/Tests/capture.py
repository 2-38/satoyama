"""Collect real display frames from an isolated simulator running the study build."""
import argparse
import os
from pathlib import Path
import plistlib
import re
import shutil
import signal
import subprocess
import time
import uuid

BUNDLE = "run.kan.satoyama.ios-study"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--devices", type=Path, required=True, help="private simctl --set directory")
    parser.add_argument("--udid", required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--app", type=Path, required=True)
    parser.add_argument("--video", action="store_true")
    parser.add_argument("--north", action="store_true")
    parser.add_argument("--year", action="store_true")
    parser.add_argument("--landscape", action="store_true")
    parser.add_argument("--transfer", action="store_true")
    parser.add_argument("--desktop", type=Path, help="synthetic desktop .plist to verify after play")
    parser.add_argument("--audio", action="store_true")
    parser.add_argument("--sync-fixture", type=Path, help="synthetic Mac shared directory for the in-app sync test")
    parser.add_argument("--sights", action="store_true")
    parser.add_argument("--disasters", action="store_true", help="capture the disaster touch walkthrough")
    args = parser.parse_args()
    binary = os.environ.get("SIMCTL") or subprocess.check_output(["xcrun", "--find", "simctl"], text=True).strip()
    base = [binary, "--set", str(args.devices.resolve())]
    device = args.udid
    root = args.devices.resolve()
    if root == (Path.home() / "Library/Developer/CoreSimulator/Devices").resolve():
        parser.error("Use a private simulator device set.")
    if not re.fullmatch("[A-F0-9-]{36}", device) or not (root / device / "device.plist").is_file():
        parser.error("Unknown private simulator")
    with (args.app / "Info.plist").open("rb") as stream:
        if plistlib.load(stream).get("CFBundleIdentifier") != BUNDLE:
            parser.error("Expected a dedicated MOBILE_STUDY build")
    args.out.mkdir(parents=True, exist_ok=False)

    def run(*cmd):
        return subprocess.check_output([*base, *cmd], text=True, timeout=35).strip()

    run("install", device, str(args.app))
    data = Path(run("get_app_container", device, BUNDLE, "data")).resolve()
    if root / device not in data.parents:
        raise RuntimeError("unexpected container")
    folder = data / "tmp/study"
    shot = folder / "shot"
    shot.unlink(missing_ok=True)
    fixture = folder / "village.plist"
    fixture.unlink(missing_ok=True)
    recorder = None

    def session(name, *flags):
        token = "satoyama-" + uuid.uuid4().hex
        log_name = token + ".log"
        logs = root / device / "data/tmp"
        output = run("launch", "--terminate-running-process", f"--stdout=/tmp/{log_name}",
                     f"--stderr=/tmp/{token}.err", device, BUNDLE, "-AppleLanguages", "(ja)",
                     "-AppleLocale", "ja_JP", "--walkthrough", "--screens", *flags)
        print(output, flush=True)
        pid = int(output.rsplit(":", 1)[-1].strip())
        start = time.monotonic()
        poll = start + 2
        try:
            while time.monotonic() - start < 700:
                if time.monotonic() >= poll and not shot.is_file():
                    try:
                        os.kill(pid, 0)
                    except ProcessLookupError:
                        raise RuntimeError("Study process stopped before completion") from None
                    poll = time.monotonic() + 2
                if not shot.is_file():
                    time.sleep(0.075)
                    continue
                key = shot.read_text()
                if key == "FAILURE":
                    raise RuntimeError((logs / log_name).read_text()[-700:])
                if key == "SUCCESS":
                    shot.unlink()
                    return
                if not re.fullmatch("[0-9]{2}-[a-z]+", key):
                    raise RuntimeError("unexpected checkpoint")
                print(f"{time.monotonic()-start:.1f}s  {key}", flush=True)
                run("io", device, "screenshot", str(args.out / f"{key}.png"))
                shot.unlink()
            raise TimeoutError("No completion marker")
        finally:
            for suffix in (".log", ".err"):
                log = logs / (token + suffix)
                if log.is_file():
                    shutil.copyfile(log, args.out / (name + suffix))
                    log.unlink()

    try:
        flags = ["--landscape"] if args.landscape else []
        if args.transfer:
            flags.append("--transfer")
        if args.audio:
            flags.append("--audio")
        if args.sights:
            flags.append("--sights")
        if args.year:
            flags.append("--year")
        if args.north:
            flags.append("--north")
        if args.video:
            recorder = subprocess.Popen([*base, "io", device, "recordVideo", "--codec=h264",
                                         str(args.out / "walkthrough.mov")])
        if args.disasters:
            session("disasters", *flags, "--disasters")
            print("CAPTURE_OK", flush=True)
            return
        if args.desktop:
            folder.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(args.desktop, folder / "desktop.plist")
            flags.append("--desktop")
        shared = None
        if args.sync_fixture:
            folder.mkdir(parents=True, exist_ok=True)
            shared = folder / ("shared-" + uuid.uuid4().hex)
            shutil.copytree(args.sync_fixture, shared)
            flags.extend(("--shared", shared.name))
        session("village", *flags)
        if shared is not None:
            shutil.copytree(shared, args.out / "shared")
        shutil.copyfile(fixture, args.out / "village.plist")
        if args.transfer:
            shutil.copyfile(folder / "export.plist", args.out / "export.plist")
        run("terminate", device, BUNDLE)
        session("reopen", "--reopen", *flags)
        print("CAPTURE_OK", flush=True)
    finally:
        if recorder is not None and recorder.poll() is None:
            recorder.send_signal(signal.SIGINT)
            recorder.wait(timeout=30)
        subprocess.run([*base, "terminate", device, BUNDLE], check=False, timeout=25)


if __name__ == "__main__":
    main()
