"""Build the Korean ONE store APK on macOS. Never create a replacement key."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = "com.wordbubble.ch"
KEYS = Path.home() / "Library/Application Support/WordBubble/signing" / PACKAGE
CERT_SHA256 = "e917662cb2990fac7315a959f2fffa67add1609a07d85f9a7d84465397fedee6"
GODOT = os.environ.get("GODOT", "godot")


def export_unsigned(stage, public_key):
    # Work from a clean copy. No local credentials, previous exports or test data.
    for name in ("project.godot", "icon.svg", "icon.svg.import"):
        shutil.copy2(ROOT / name, stage / name)
    for name in ("game", "assets", "content", "store"):
        shutil.copytree(ROOT / name, stage / name)
    (stage / "tools").mkdir()
    shutil.copy2(ROOT / "tools/prepare_android.py", stage / "tools")
    presets = (ROOT / "export_presets.cfg").read_text()
    android, rest = presets.split("[preset.1]", 1)
    if f'package/unique_name="{PACKAGE}"' not in android or 'name="Android"' not in android:
        raise SystemExit("Check the Chinese edition Android preset.")
    android = android.replace("package/signed=true", "package/signed=false")
    (stage / "export_presets.cfg").write_text(android + "[preset.1]" + rest)
    subprocess.run([sys.executable, "tools/prepare_android.py"], cwd=stage, check=True)
    subprocess.run([GODOT, "--headless", "--import"], cwd=stage, check=True)
    unsigned = stage.parent / "unsigned.apk"
    subprocess.run([GODOT, "--headless", "--export-release", "Android", str(unsigned)],
                   cwd=stage, check=True, env=dict(os.environ, WORDBUBBLE_ONESTORE_PUBLIC_KEY=public_key))
    return unsigned


def main():
    os.umask(0o077)
    tools = Path(os.environ["ANDROID_HOME"]) / "build-tools" / "36.1.0"
    if hashlib.sha256((KEYS / "release.der").read_bytes()).hexdigest() != CERT_SHA256:
        raise SystemExit("Unexpected release certificate. Check the original backup.")
    license_key = (KEYS / "onestore-public-key.txt").read_text().strip()
    if not license_key or not (KEYS / "wordbubble-ch.p12").is_file():
        raise SystemExit("Missing ONE store license or signing key.")
    output = ROOT / "build/word-bubble-release.apk"
    output.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        work = Path(tmp)
        stage = work / "project"
        stage.mkdir()
        unsigned = export_unsigned(stage, license_key)
        manifest = subprocess.check_output([tools / "aapt", "dump", "xmltree", unsigned,
                                            "AndroidManifest.xml"], text=True)
        if (f'package="{PACKAGE}"' not in manifest or license_key not in manifest
                or "com.wordbubble.ch.WordBubbleStore" not in manifest
                or "android:debuggable" in manifest):
            raise SystemExit("Unexpected package, debug flag or billing configuration.")
        aligned = work / "aligned.apk"
        signed = work / "release.apk"
        subprocess.run([tools / "zipalign", "-P", "16", "4", unsigned, aligned], check=True)
        # Fetch only after export. Never put the password in Gradle, argv or logs.
        password = subprocess.check_output(["/usr/bin/security", "find-generic-password",
                                            "-s", "WordBubble Android Release", "-a", PACKAGE, "-w"])
        signer = tools / "apksigner"
        subprocess.run([signer, "sign", "--ks", KEYS / "wordbubble-ch.p12",
                        "--ks-type", "PKCS12", "--ks-key-alias", "wordbubble-ch",
                        "--ks-pass", "stdin", "--key-pass", "stdin", "--v4-signing-enabled",
                        "false", "--out", signed, aligned], input=(password.strip() + b"\n") * 2,
                       check=True)
        result = subprocess.check_output([signer, "verify", "--verbose", "--print-certs", signed],
                                         text=True)
        if f"Signer #1 certificate SHA-256 digest: {CERT_SHA256}" not in result:
            raise SystemExit("Incorrect release signer.")
        subprocess.run([tools / "zipalign", "-c", "-P", "16", "4", signed], check=True)
        signed.replace(output)
        print(output, "SHA-256", hashlib.sha256(output.read_bytes()).hexdigest())


if __name__ == "__main__":
    main()
