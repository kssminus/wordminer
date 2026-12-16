"""Attach ONE store sources to the local, untracked Godot Android template."""
from pathlib import Path
import os
import sys
from zipfile import ZipFile

root = Path(__file__).resolve().parents[1]
build = root / "android" / "build"
version = "4.7.2.stable"
marker = build.parent / ".build_version"
if not (build / "build.gradle").exists():
    data = Path.home() / "Library/Application Support" if sys.platform == "darwin" else Path(os.getenv("XDG_DATA_HOME", Path.home() / ".local/share"))
    template = Path(sys.argv[1]) if len(sys.argv) > 1 else data / "Godot" / "export_templates" / version / "android_source.zip"
    with ZipFile(template) as archive:
        archive.extractall(build)
    (build / ".gdignore").touch()
    marker.write_text(version + "\n")
if marker.read_text().strip() != version:
    raise SystemExit("Install the Godot 4.7.2 Android build template first.")
(build / "gradlew").chmod(0o755)
script = build / "build.gradle"
hook = "apply from: '../../store/wordbubble.gradle'"
if hook not in script.read_text():
    with script.open("a") as out:
        out.write("\n" + hook + "\n")
