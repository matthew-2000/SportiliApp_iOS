"""Keep existing iPhone-only fixture runners independent of the embedded Watch and Widget targets."""
import re
import shutil
import subprocess


def prepare_phone_fixture_project(root, work, *, standalone=False):
    for name in ('CompanionShared', 'PhoneCompanion', 'PhoneFeatures', 'SurfaceShared', 'SportiliWatch', 'SportiliWidgets'):
        if not (work / name).exists():
            shutil.copytree(root / name, work / name)
    if standalone:
        # Only unlink embedded products in the disposable phone target.
        project = work / "SportiliApp.xcodeproj/project.pbxproj"
        text = project.read_text()
        start = text.index('/* Build configuration list for PBXNativeTarget "SportiliApp" */')
        end = text.index("name = SportiliApp;", start)
        target, count = re.subn(
            r"(?m)^[ \t]*[A-F0-9]+ /\* (?:Embed Watch Content|Embed SportiliWidgets|PBXTargetDependency) \*/,\n",
            "", text[start:end])
        if count != 4:
            raise RuntimeError("Review embedded products before running the standalone preview")
        project.write_text(text[:start] + target + text[end:])
        return
    subprocess.run([
        'swift', 'run', '--package-path', str(root / 'Tools/WatchProjectSetup'),
        'xcode_spm_setup', str(work / 'SportiliApp.xcodeproj'), '--phone-only-test'
    ], check=True, stdout=subprocess.DEVNULL)
