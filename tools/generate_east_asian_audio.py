"""Audition and generate Japanese and Mandarin Chirp 3 HD audio for WordMiner."""

import argparse
import hashlib
import json
import os
import shutil
import unicodedata
from contextlib import closing
from pathlib import Path

from generate_pronunciation import (
    DEFAULT_PROJECT, PRONUNCIATION_DIR, ROOT, billing_month, check_free_allowance,
    generate_curriculum, has_mp3, record_billing_check, show_usage, usage_database,
    write_atomic,
)

CANDIDATES = ("Aoede", "Kore", "Orus")
LOCALES = {"ja": "ja-JP", "zh": "cmn-CN"}
AUDITION = {
    "ja": (("word", 0), ("word", 6), ("word", 14), ("study", 2), ("study", 5)),
    "zh": (("word", 0), ("word", 1), ("word", 9), ("study", 2), ("study", 12)),
}


def load(course, directory=ROOT / "data"):
    source = (directory / f"{course}-curriculum.js").read_text(encoding="utf-8")
    return [row for unit in json.loads(source.split(" = ", 1)[1].strip().removesuffix(";"))
            for row in unit["entries"]]


def clip(entry, field):
    value = entry.get("speech", entry["word"]) if field == "word" else entry.get("exampleSpeech", entry["study"])
    text = unicodedata.normalize("NFC", value.strip())
    if not text or len(text.encode()) > 5000:
        raise ValueError(f"Invalid synthesis text for {entry['id']}/{field}")
    return hashlib.sha256(text.encode()).hexdigest(), text


def publish(destination, batches):
    result = {}
    for course, voice, folder, refs, _ in batches:
        if course in result:
            raise ValueError("Cannot publish more than one voice per course")
        result[course] = {
            "voice": voice,
            "wordFiles": {word: digest for word, digest in refs["word"].items() if has_mp3(folder / f"{digest}.mp3")},
            "examples": {word: digest for word, digest in refs["study"].items() if has_mp3(folder / f"{digest}.mp3")},
        }
    write_atomic(destination / "east-asian-manifest.js", (
        "window.wordMinerEastAsianPronunciation = " + json.dumps(result, indent=2) + ";\n"
    ).encode())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", default=os.getenv("GOOGLE_TTS_PROJECT_ID", DEFAULT_PROJECT))
    parser.add_argument("--audition", type=Path, help="Audition all candidate voices outside the packaged assets")
    parser.add_argument("--cache-from", "--audition-cache", dest="cache_from", type=Path,
                        help="Reuse matching clips from another synthesis output folder")
    parser.add_argument("--stage-data", type=Path, help="Optional draft curriculum directory for partial synthesis")
    parser.add_argument("--stage-output", type=Path, help="Write partial audio outside the packaged assets")
    parser.add_argument("--ja-voice", choices=CANDIDATES)
    parser.add_argument("--zh-voice", choices=CANDIDATES)
    parser.add_argument("--billing-used", type=int, help="Current-month billing-account usage, if rechecked")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    if args.billing_used is not None and args.billing_used < 0:
        parser.error("--billing-used must not be negative")
    if bool(args.stage_data) != bool(args.stage_output) or (args.audition and args.stage_data):
        parser.error("Supply --stage-data and --stage-output together for partial synthesis")
    if args.stage_output and args.stage_output.resolve().is_relative_to(PRONUNCIATION_DIR.resolve()):
        parser.error("Use separate storage for partial synthesis")
    if args.audition:
        if args.ja_voice or args.zh_voice or args.audition.resolve().is_relative_to(PRONUNCIATION_DIR.resolve()):
            parser.error("Auditions use all voices and must be outside the packaged assets")
    elif not (args.ja_voice and args.zh_voice):
        parser.error("Choose both production voices, or use --audition")
    if not os.getenv("GOOGLE_APPLICATION_CREDENTIALS") and os.getenv("GOOGLE_TTS_CREDENTIALS_PATH"):
        os.environ["GOOGLE_APPLICATION_CREDENTIALS"] = str(Path(os.environ["GOOGLE_TTS_CREDENTIALS_PATH"]).expanduser())
    args.vietnamese = args.examples = False
    args.require_audible = True
    root = args.audition or args.stage_output or PRONUNCIATION_DIR / "east-asian"
    batches = []
    for course, locale in LOCALES.items():
        if args.stage_data and not (args.stage_data / f"{course}-curriculum.js").is_file():
            continue
        entries = load(course, args.stage_data or ROOT / "data")
        if not args.audition and not args.stage_data and len(entries) not in (300, 1005):
            parser.error(f"{course} needs 300 or 1005 entries before production synthesis")
        selections = ([(field, entries[index]) for field, index in AUDITION[course]] if args.audition
                      else [(field, entry) for entry in entries for field in ("word", "study")])
        for name in CANDIDATES if args.audition else (getattr(args, f"{course}_voice"),):
            voice = f"{locale}-Chirp3-HD-{name}"
            folder = root / voice
            refs = {"word": {}, "study": {}}
            texts = {}
            for field, entry in selections:
                digest, text = clip(entry, field)
                refs[field][entry["id"]] = digest
                texts[digest] = text
            if args.cache_from and not args.audition and not args.dry_run:
                for digest in texts:
                    target = folder / f"{digest}.mp3"
                    cached = args.cache_from / voice / target.name
                    if not has_mp3(target) and has_mp3(cached):
                        folder.mkdir(parents=True, exist_ok=True)
                        shutil.copyfile(cached, target)
            batches.append((course, voice, folder, refs, texts))
    if not batches:
        parser.error("No curricula available for synthesis")

    month = billing_month()
    missing = [[(digest, text) for digest, text in texts.items() if not has_mp3(folder / f"{digest}.mp3")]
               for _, _, folder, _, texts in batches]
    pending = sum(len(text) for batch in missing for _, text in batch)
    with closing(usage_database(readonly=args.dry_run)) as db:
        if args.billing_used is None:
            check = db.execute("SELECT characters FROM billing_checks WHERE project=? AND month=?",
                               (args.project, month)).fetchone()
            if check:
                args.billing_used = check[0]
        elif not args.dry_run:
            record_billing_check(db, args.project, month, args.billing_used)
        tracked = show_usage(db, args.project, month, pending)
        for (_, voice, _, refs, texts), absent in zip(batches, missing):
            print(f"{voice}: {sum(map(len, refs.values()))} references, {len(texts) - len(absent)}/{len(texts)} clips ready",
                  flush=True)
        if args.dry_run:
            return
        if pending:
            check_free_allowance(args.billing_used, tracked, pending)
        for (_, voice, folder, _, texts), absent in zip(batches, missing):
            if not absent:
                continue
            folder.mkdir(parents=True, exist_ok=True)
            args.voice = voice
            done = len(texts) - len(absent)

            def saved(_):
                nonlocal done
                done += 1
                if done % 50 == 0 or done == len(texts):
                    print(f"{voice}: {done}/{len(texts)} clips ready", flush=True)

            generate_curriculum(args, folder, absent, db, month, saved)
        if not args.audition and not args.stage_output:
            publish(PRONUNCIATION_DIR, batches)
        show_usage(db, args.project, month)


if __name__ == "__main__":
    main()
