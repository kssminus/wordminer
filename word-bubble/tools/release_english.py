"""Sign the prepared English ONE store APK on macOS with the pinned release certificate."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
from zipfile import ZipFile


OUT = Path(__file__).resolve().parents[1] / "build/english"
PROJECT = OUT / "project"
PACKAGE = "com.wordbubble.en"
ALIAS = "wordbubble-en"
KEYS = Path.home() / "Library/Application Support/WordBubble/signing" / PACKAGE
GODOT = os.environ.get("GODOT", "godot")


def fingerprint(value):
    value = value.replace(":", "").lower()
    if not re.fullmatch("[0-9a-f]{64}", value):
        raise argparse.ArgumentTypeError("Expected a SHA-256 certificate fingerprint.")
    return value


def export_unsigned(work, public_key):
    # Copy only English runtime sources into a fresh Godot/Gradle project.
    stage = work / "project"
    (stage / "tools").mkdir(parents=True)
    for name in ("project.godot", "icon.svg", "icon.svg.import", "tools/prepare_android.py"):
        shutil.copy2(PROJECT / name, stage / name)
    for name in ("game", "assets", "content", "store"):
        shutil.copytree(PROJECT / name, stage / name)
    android = (PROJECT / "export_presets.cfg").read_text().split("[preset.1]", 1)[0]
    if not all(line in android.splitlines() for line in (
            'name="Android"', f'package/unique_name="{PACKAGE}"', 'package/name="워드버블-영어"',
            'package/signed=true')):
        raise SystemExit("Check the English edition Android preset.")
    (stage / "export_presets.cfg").write_text(android.replace("package/signed=true", "package/signed=false"))
    env = os.environ.copy()
    env.pop("WORDBUBBLE_ONESTORE_PUBLIC_KEY", None)
    env.pop("WORDBUBBLE_EN_ONESTORE_PUBLIC_KEY", None)
    subprocess.run([sys.executable, "tools/prepare_android.py"], cwd=stage, env=env, check=True)
    subprocess.run([GODOT, "--headless", "--import"], cwd=stage, env=env, check=True)
    unsigned = work / "unsigned.apk"
    env["WORDBUBBLE_EN_ONESTORE_PUBLIC_KEY"] = public_key
    subprocess.run([GODOT, "--headless", "--export-release", "Android", str(unsigned)],
                   cwd=stage, env=env, check=True)
    return unsigned


def verify_edition(apk, tools, public_key):
    aapt = tools / "aapt"
    badging = subprocess.check_output([aapt, "dump", "badging", apk], text=True)
    manifest = subprocess.check_output([aapt, "dump", "xmltree", apk, "AndroidManifest.xml"], text=True)
    if (f'package="{PACKAGE}"' not in manifest or "application-label:'워드버블-영어'" not in badging
            or "android:debuggable" in manifest or "application-debuggable" in badging
            or f'{PACKAGE}.WordBubbleStore' not in manifest or "wordbubble.onestore.license" not in manifest
            or f'"{public_key}"' not in manifest):
        raise SystemExit("Unexpected package, app name, debug flag or ONE store configuration.")
    with ZipFile(apk) as archive:
        payload = archive.read("assets/content/course.json")
        course = json.loads(payload)
        if (payload != (PROJECT / "content/course.json").read_bytes() or course["language"] != "en"
                or len(course["entries"]) != 150 or not all(e["id"].startswith("en-") for e in course["entries"])):
            raise SystemExit("Unexpected English course contents.")
        if not any(b"wordbubble_en_full" in archive.read(name)
                   for name in archive.namelist() if name.endswith(".dex")):
            raise SystemExit("Missing English full-version product ID.")


def main():
    parser = argparse.ArgumentParser(description="Run node tools/english.cjs first, then sign the English APK.")
    parser.add_argument("--cert-sha256", required=True, type=fingerprint, help="Trusted English signer SHA-256")
    expected = parser.parse_args().cert_sha256
    os.umask(0o077)
    if not (PROJECT / ".generated-en").is_file():
        raise SystemExit("Run node tools/english.cjs before this script.")
    tools = Path(os.environ["ANDROID_HOME"]) / "build-tools" / "36.1.0"
    if hashlib.sha256((KEYS / "release.der").read_bytes()).hexdigest() != expected:
        raise SystemExit("Unexpected English certificate. Check the original backup.")
    public_key = (KEYS / "onestore-public-key.txt").read_text().strip()
    keystore = KEYS / (ALIAS + ".p12")
    if not public_key or not keystore.is_file():
        raise SystemExit("Missing English ONE store license or signing key.")
    output = OUT / "word-bubble-en-release.apk"
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        work = Path(tmp)
        unsigned = export_unsigned(work, public_key)
        verify_edition(unsigned, tools, public_key)
        aligned = work / "aligned.apk"
        signed = work / "release.apk"
        subprocess.run([tools / "zipalign", "-P", "16", "4", unsigned, aligned], check=True)
        # Keep the signing password out of Gradle, environment variables, shell arguments and logs.
        password = subprocess.check_output(["/usr/bin/security", "find-generic-password",
                                            "-s", "WordBubble Android Release", "-a", PACKAGE, "-w"])
        signer = tools / "apksigner"
        subprocess.run([signer, "sign", "--ks", keystore, "--ks-type", "PKCS12",
                        "--ks-key-alias", ALIAS, "--ks-pass", "stdin", "--key-pass", "stdin",
                        "--v4-signing-enabled", "false", "--out", signed, aligned],
                       input=(password.strip() + b"\n") * 2, check=True)
        result = subprocess.check_output([signer, "verify", "--verbose", "--print-certs", signed],
                                         text=True)
        if f"Signer #1 certificate SHA-256 digest: {expected}" not in result.splitlines():
            raise SystemExit("Incorrect release signer.")
        subprocess.run([tools / "zipalign", "-c", "-P", "16", "4", signed], check=True)
        verify_edition(signed, tools, public_key)
        signed.replace(output)
        print(output, "SHA-256", hashlib.sha256(output.read_bytes()).hexdigest())


if __name__ == "__main__":
    main()
