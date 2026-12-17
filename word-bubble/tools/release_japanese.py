"""Build the prepared Japanese ONE store APK on macOS with a pinned release certificate."""
import argparse
import base64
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


OUT = Path(__file__).resolve().parents[1] / "build/japanese"
PROJECT = OUT / "project"
PACKAGE = "com.wordbubble.ja"
PRODUCT = "wordbubble_ja_full"
ALIAS = "wordbubble-ja"
KEYS = Path.home() / "Library/Application Support/WordBubble/signing" / PACKAGE
LICENSE_ENV = "WORDBUBBLE_JA_ONESTORE_PUBLIC_KEY"
GODOT = os.environ.get("GODOT", "godot")


def fingerprint(value):
    value = value.replace(":", "").lower()
    if not re.fullmatch("[0-9a-f]{64}", value):
        raise argparse.ArgumentTypeError("Expected a SHA-256 certificate fingerprint.")
    return value


def check_project():
    if not (PROJECT / ".generated-ja").is_file():
        raise SystemExit("Run node tools/japanese.cjs first.")
    preset = (PROJECT / "export_presets.cfg").read_text().split("[preset.1]", 1)[0]
    if not all(line in preset.splitlines() for line in (
            'name="Android"', f'package/unique_name="{PACKAGE}"', 'package/name="워드버블-일본어"',
            'package/signed=true')):
        raise SystemExit("Check the Japanese edition Android preset.")
    store = PROJECT / "store"
    java = (store / "src/main/java/com/wordbubble/ja/WordBubbleStore.java").read_text()
    if (f'PRODUCT = "{PRODUCT}"' not in java
            or LICENSE_ENV not in (store / "wordbubble.gradle").read_text()
            or 'language="ja"' not in (PROJECT / "project.godot").read_text().splitlines()):
        raise SystemExit("Unexpected Japanese billing or language configuration.")
    course = json.loads((PROJECT / "content/course.json").read_bytes())
    kana = json.loads((PROJECT / "content/kana.json").read_bytes())
    if (course["language"] != "ja" or len(course["stages"]) != 30 or len(course["entries"]) != 150
            or not all(e["id"].startswith("ja-") for e in course["entries"]) or len(kana) != 104):
        raise SystemExit("Unexpected Japanese course or kana table.")
    return preset.replace("package/signed=true", "package/signed=false")


def export_unsigned(work, preset, public_key):
    # Copy only runtime inputs. Never reuse a development Gradle or signing configuration.
    stage = work / "project"
    (stage / "tools").mkdir(parents=True)
    for name in ("project.godot", "icon.svg", "icon.svg.import", "tools/prepare_android.py"):
        shutil.copy2(PROJECT / name, stage / name)
    for name in ("game", "assets", "content", "store"):
        shutil.copytree(PROJECT / name, stage / name)
    (stage / "export_presets.cfg").write_text(preset)
    env = {key: value for key, value in os.environ.items()
           if not (key.startswith("WORDBUBBLE_") and key.endswith("ONESTORE_PUBLIC_KEY"))}
    subprocess.run([sys.executable, "tools/prepare_android.py"], cwd=stage, env=env, check=True)
    unsigned = work / "unsigned.apk"
    for args in (["--import"], ["--export-release", "Android", str(unsigned)]):
        if args[0] == "--export-release":
            env[LICENSE_ENV] = public_key
        run = subprocess.run([GODOT, "--headless", *args], cwd=stage, env=env,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        # Godot may return zero after a script compilation error.
        if run.returncode or "ERROR:" in run.stdout:
            print(run.stdout.replace(public_key, "[license omitted]"), file=sys.stderr)
            raise SystemExit("Japanese Godot export failed.")
    return unsigned


def verify_contents(apk):
    with ZipFile(apk) as archive:
        for name in ("content/course.json", "content/kana.json",
                     "content/fonts/ja-OFL.txt", "content/fonts/ko-OFL.txt"):
            if archive.read("assets/" + name) != (PROJECT / name).read_bytes():
                raise SystemExit("Japanese APK data mismatch: " + name)
        course = json.loads(archive.read("assets/content/course.json"))
        kana = json.loads(archive.read("assets/content/kana.json"))
        resources = {word[field] for word in course["entries"] for field in ("image", "audio", "slow")}
        resources.update(f"res://content/kana/{row[2]}.mp3" for row in kana)
        # Check that every Godot import resolves to actual data in the APK.
        for resource in sorted(resources):
            remap = archive.read(resource.replace("res://", "assets/", 1) + ".import")
            target = re.search(rb'^path="res://([^"]+)"', remap, re.MULTILINE)
            if not target or not archive.getinfo("assets/" + target[1].decode()).file_size:
                raise SystemExit("Missing Japanese APK resource: " + resource)
        if sum(name.endswith(".mp3str") for name in archive.namelist()) != 401:
            raise SystemExit("Expected 150 normal, 150 slow and 101 kana recordings.")
        if not any(PRODUCT.encode() in archive.read(name)
                   for name in archive.namelist() if name.endswith(".dex")):
            raise SystemExit("Missing Japanese full-version product ID.")


def verify_edition(apk, tools, public_key):
    aapt = tools / "aapt"
    badging = subprocess.check_output([aapt, "dump", "badging", apk], text=True)
    manifest = subprocess.check_output([aapt, "dump", "xmltree", apk, "AndroidManifest.xml"], text=True)
    if (f'package="{PACKAGE}"' not in manifest or "application-label:'워드버블-일본어'" not in badging
            or "android:debuggable" in manifest or "application-debuggable" in badging
            or f'{PACKAGE}.WordBubbleStore' not in manifest or "wordbubble.onestore.license" not in manifest
            or f'"{public_key}"' not in manifest):
        raise SystemExit("Unexpected package, app name, debug flag or ONE store configuration.")
    verify_contents(apk)


def main():
    parser = argparse.ArgumentParser(description="Run node tools/japanese.cjs first, then sign the Japanese APK.")
    parser.add_argument("--cert-sha256", required=True, type=fingerprint, help="Trusted Japanese signer SHA-256")
    expected = parser.parse_args().cert_sha256
    os.umask(0o077)
    preset = check_project()
    tools = Path(os.environ["ANDROID_HOME"]) / "build-tools" / "36.1.0"
    if hashlib.sha256((KEYS / "release.der").read_bytes()).hexdigest() != expected:
        raise SystemExit("Unexpected Japanese certificate. Check the original backup.")
    public_key = (KEYS / "onestore-public-key.txt").read_text().strip()
    keystore = KEYS / (ALIAS + ".p12")
    if not public_key or not keystore.is_file():
        raise SystemExit("Missing Japanese ONE store license or signing key.")
    subprocess.run(["/usr/bin/openssl", "rsa", "-pubin", "-inform", "DER", "-noout"],
                   input=base64.b64decode(public_key, validate=True), check=True)
    output = OUT / "word-bubble-ja-release.apk"
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        work = Path(tmp)
        unsigned = export_unsigned(work, preset, public_key)
        verify_edition(unsigned, tools, public_key)
        aligned = work / "aligned.apk"
        signed = work / "release.apk"
        subprocess.run([tools / "zipalign", "-P", "16", "4", unsigned, aligned], check=True)
        # Keep the signing password out of Gradle, environment variables, argv and logs.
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
