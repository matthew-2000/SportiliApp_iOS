"""Build a Firebase-free exercise host and capture the IOS-03 visual states.

Requires an already booted iOS Simulator. The project is copied to a temporary
directory; the production entry point and project are never modified.
"""

import argparse
import json
from pathlib import Path
from companion_test_support import prepare_phone_fixture_project
import shutil
import subprocess
import tempfile
import time


def run(*command, **kwargs):
    return subprocess.run(command, check=True, **kwargs)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--simulator", required=True, help="Booted simulator UDID")
    parser.add_argument("--output", required=True, type=Path, help="Logs and screenshots directory")
    parser.add_argument("--packages", type=Path, help="Existing resolved SourcePackages directory")
    options = parser.add_mutually_exclusive_group()
    options.add_argument("--workout", action="store_true")
    parser.add_argument("--scenarios", help="Comma-separated subset of the --workout scenarios")
    options.add_argument("--only", choices=(
        "day", "exercise", "fullscreen", "empty", "history", "timer",
        "weight-keyboard", "saving", "font", "dark",
    ), help="Capture one scenario instead of the complete set")
    args = parser.parse_args()

    devices = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available" if args.workout else "booted", "--json"]))
    if not any(device["udid"] == args.simulator for group in devices["devices"].values() for device in group):
        parser.error("The requested simulator must already be booted")

    root = Path(__file__).resolve().parents[1]
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    bundle_id = "com.sportili.local-exercise-preview"

    with tempfile.TemporaryDirectory(prefix="sportili-exercise-preview-") as directory:
        work = Path(directory)
        shutil.copytree(root / "SportiliApp", work / "SportiliApp")
        shutil.copytree(
            root / "SportiliApp.xcodeproj",
            work / "SportiliApp.xcodeproj",
            ignore=shutil.ignore_patterns("xcuserdata"),
        )
        prepare_phone_fixture_project(root, work, standalone=args.workout)
        entry = work / "SportiliApp/SportiliAppApp.swift"
        original = entry.read_text()
        before, marker, remaining = original.partition("@main\nstruct SportiliAppApp: App {")
        _, modifier_marker, modifiers = remaining.partition("\nstruct MontserratFontModifier:")
        if not marker or not modifier_marker:
            raise SystemExit("App entry point changed; review this preview runner before using it.")
        host = (root / "Tests" / ("WorkoutPreviewHost.swift" if args.workout else "ExercisePreviewHost.swift")).read_text()
        if args.workout:
            # Seed @State before SwiftUI mounts the editor, only in the temporary copy.
            editor = work / "PhoneFeatures/Exercise/WeightSessionEditor.swift"
            source = editor.read_text()
            marker = "        _rows = State(initialValue: drafts)"
            assert source.count(marker) == 1
            editor.write_text(source.replace(marker, """
        var inputs = drafts
        if ProcessInfo.processInfo.arguments.contains(where: {
            ["--scenario=04-sets", "--scenario=05-pyramid"].contains($0)
        }) {
            _mode = State(initialValue: WeightMode.sets)
            let weights = ["40", "42,5", "45", "47,5"]
            for index in inputs.indices { inputs[index].weight = weights[index] }
        }
        _rows = State(initialValue: inputs)
"""))
        if args.workout:
            # Widget views compiled into the temporary phone app, for the widget gallery scenarios.
            widgets = (root / "SportiliWidgets/SportiliWidgets.swift").read_text()
            widgets = widgets[:widgets.index("@main\nstruct SportiliWidgets: WidgetBundle")]
            family = "@Environment(\\.widgetFamily) private var family"
            assert widgets.count(family) == 2, "Review the widget gallery copy"
            widgets = widgets.replace(family, "var family: WidgetFamily = .systemSmall")
            widgets += (root / "Tests/WidgetGalleryFactory.swift").read_text()
            (work / "PhoneFeatures/WidgetGalleryCopy.swift").write_text(widgets)
        entry.write_text(("import WidgetKit\n" if args.workout else "") + before + host + modifier_marker + modifiers)

        command = [
            "xcodebuild", "-project", str(work / "SportiliApp.xcodeproj"),
            "-scheme", "SportiliApp", "-configuration", "Debug",
            "-destination", f"platform=iOS Simulator,id={args.simulator}",
            "-derivedDataPath", str(work / "DerivedData"),
            "-disableAutomaticPackageResolution", "CODE_SIGNING_ALLOWED=NO",
            f"PRODUCT_BUNDLE_IDENTIFIER={bundle_id}", "build",
        ]
        if args.workout:
            command.insert(-1, "IPHONEOS_DEPLOYMENT_TARGET=26.0")
        if args.packages:
            command[1:1] = ["-clonedSourcePackagesDirPath", str(args.packages.resolve())]
        with (output / "build.log").open("w") as log:
            run(*command, stdout=log, stderr=subprocess.STDOUT)

        app = work / "DerivedData/Build/Products/Debug-iphonesimulator/SportiliApp.app"
        if args.workout:
            run("xcrun", "simctl", "bootstatus", args.simulator, "-b", timeout=900)
        run("xcrun", "simctl", "install", args.simulator, str(app))
        try:
            scenarios = args.only and (args.only,) or (
                "day", "exercise", "fullscreen", "empty", "history", "timer", "weight-keyboard",
                "saving", "font", "dark",
            )
            if args.workout:
                scenarios = ("04-sets", "05-pyramid", "06-activity-content", "01-day", "02-progress", "03-single",
                             "07-finished", "08-progress-dark", "09-other-day",
                             "10-progress", "11-progress-dark", "12-progress-empty", "13-progress-all",
                             "20-widgets", "21-widgets-dark", "22-widgets-lock")
            if args.workout and args.scenarios:
                scenarios = tuple(name for name in scenarios if name in args.scenarios.split(","))
            for scenario in scenarios:
                subprocess.run(
                    ["xcrun", "simctl", "terminate", args.simulator, bundle_id],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
                run(
                    "xcrun", "simctl", "launch", args.simulator, bundle_id,
                    "--local-preview", f"--scenario={scenario}",
                )
                time.sleep(30 if args.workout else 4)
                if args.workout:
                    running = subprocess.check_output(["xcrun", "simctl", "spawn", args.simulator, "launchctl", "list"], text=True)
                    if not any(bundle_id in line and line.split()[0].isdigit() for line in running.splitlines()):
                        raise RuntimeError(f"Preview app exited during {scenario}")
                image = output / f"{scenario}.png"
                run("xcrun", "simctl", "io", args.simulator, "screenshot", str(image))
                print(f"REVIEW: {image}", flush=True)
        finally:
            run("xcrun", "simctl", "uninstall", args.simulator, bundle_id)


if __name__ == "__main__":
    main()
