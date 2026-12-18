"""Build the Watch app with its Debug fixtures and capture its screens in a watchOS Simulator.

Uses only the local fixture (`--watch-fixture`): no iPhone pairing, WatchConnectivity or Firebase.
The project is built from a temporary copy; nothing in the repository is modified.
"""

import argparse
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import time

SCREENS = ("home", "day", "exercise", "sets", "single", "timer", "queue", "crown")


def run(*command, **kwargs):
    return subprocess.run(command, check=True, **kwargs)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--simulator", required=True, help="watchOS Simulator UDID")
    parser.add_argument("--output", required=True, type=Path, help="Logs and screenshots directory")
    args = parser.parse_args()

    root = Path(__file__).resolve().parents[1]
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="sportili-watch-preview-") as directory:
        work = Path(directory) / "repo"
        shutil.copytree(root, work, ignore=shutil.ignore_patterns(".git", "xcuserdata", "DerivedData"))
        derived = Path(directory) / "DerivedData"
        command = [
            "xcodebuild", "-project", str(work / "SportiliApp.xcodeproj"), "-scheme", "SportiliWatch",
            "-configuration", "Debug", "-destination", f"platform=watchOS Simulator,id={args.simulator}",
            "-derivedDataPath", str(derived), "CODE_SIGNING_ALLOWED=NO", "WATCHOS_DEPLOYMENT_TARGET=10.0", "build",
        ]
        with (output / "watch-build.log").open("w") as log:
            run(*command, stdout=log, stderr=subprocess.STDOUT)

        products = derived / "Build/Products/Debug-watchsimulator"
        app = next(products.glob("*.app"))
        bundle_id = plistlib.loads((app / "Info.plist").read_bytes())["CFBundleIdentifier"]
        subprocess.run(["xcrun", "simctl", "boot", args.simulator], stderr=subprocess.DEVNULL)
        run("xcrun", "simctl", "bootstatus", args.simulator, "-b", timeout=900)
        run("xcrun", "simctl", "install", args.simulator, str(app))
        try:
            for screen in SCREENS:
                subprocess.run(["xcrun", "simctl", "terminate", args.simulator, bundle_id],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                extra = [] if screen == "home" else [f"--watch-screen={screen}"]
                run("xcrun", "simctl", "launch", args.simulator, bundle_id, "--watch-fixture", *extra)
                time.sleep(12)
                image = output / f"watch-{screen}.png"
                run("xcrun", "simctl", "io", args.simulator, "screenshot", str(image))
                print(f"REVIEW: {image}", flush=True)
        finally:
            subprocess.run(["xcrun", "simctl", "uninstall", args.simulator, bundle_id])


if __name__ == "__main__":
    main()
