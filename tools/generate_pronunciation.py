"""Generate WordMiner pronunciation MP3s with Google Cloud Chirp 3: HD."""

import argparse
import base64
import json
import re
import shutil
import sqlite3
import subprocess
import tempfile
import time
from collections import deque
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
from datetime import datetime
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen
from zoneinfo import ZoneInfo


ROOT = Path(__file__).resolve().parents[1]
PRONUNCIATION_DIR = ROOT / "assets" / "audio" / "pronunciation"
SYNTHESIS_URL = "https://texttospeech.googleapis.com/v1/text:synthesize"
SAMPLE_WORDS = ("bowl", "recipe", "acquisition")
DEFAULT_PROJECT = "wordminner"
FREE_CHARACTERS = 1_000_000
USAGE_PATH = Path.home() / ".local" / "state" / "wordminer" / "chirp-usage.sqlite3"
BILLING_TIME_ZONE = ZoneInfo("America/Los_Angeles")
BULK_REQUESTS_PER_MINUTE = 185
BULK_WORKERS = 8
WORD_PATTERN = re.compile(r"I|[a-z]+(?:[-' ][a-z]+)*")


def project_words():
    html = (ROOT / "WordMiner-Prototype.html").read_text(encoding="utf-8")
    rows = html.split("/* WORD_ROWS_START */", 1)[1].split("/* WORD_ROWS_END */", 1)[0]
    words = [json.loads(line.rstrip(","))[0] for row in rows.splitlines() if (line := row.strip())]
    if not words or any(not re.fullmatch(r"[a-z]+(?:[-' ][a-z]+)*", word) for word in words):
        raise SystemExit("Use English vocabulary words as pronunciation file names.")
    return list(dict.fromkeys(words))


def curriculum_entries():
    path = ROOT / "data" / "english-curriculum.js"
    try:
        source = path.read_text(encoding="utf-8")
        match = re.fullmatch(r"\s*window\.wordMinerCurriculum\s*=\s*(.*?);\s*", source, re.DOTALL)
        if not match:
            raise ValueError("expected a wordMinerCurriculum assignment")
        entries = [(entry["level"], entry["headword"]) for entry in json.loads(match[1])["entries"]]
    except (OSError, KeyError, TypeError, ValueError) as error:
        raise SystemExit(f"Could not read curriculum {path}: {error}") from None
    if not entries or len(entries) % 3 or any(
        type(level) is not int or level != index // 3 + 1
        or not isinstance(word, str) or not WORD_PATTERN.fullmatch(word)
        for index, (level, word) in enumerate(entries)
    ):
        raise SystemExit("Expected three English headwords per level starting at level 1.")
    if len({word.lower() for _, word in entries}) != len(entries):
        raise SystemExit("Curriculum headwords must be unique.")
    return entries


def request_audio(word, voice, project, token):
    payload = {
        "input": {"text": word},
        "voice": {"languageCode": "en-US", "name": voice},
        "audioConfig": {"audioEncoding": "MP3"},
    }
    request = Request(SYNTHESIS_URL, data=json.dumps(payload).encode("utf-8"), headers={
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json",
        "x-goog-user-project": project,
    })
    try:
        with urlopen(request, timeout=30) as response:
            return base64.b64decode(json.load(response)["audioContent"], validate=True)
    except HTTPError as error:
        try:
            detail = json.load(error)["error"]["message"]
        except (KeyError, ValueError):
            detail = error.reason
        raise SystemExit(f"Could not synthesize {word!r} (HTTP {error.code}): {detail}") from None


def is_mp3(data):
    return len(data) > 3 and (data.startswith(b"ID3") or (data[0] == 0xFF and data[1] & 0xE0 == 0xE0))


def has_mp3(path):
    try:
        with path.open("rb") as audio:
            return is_mp3(audio.read(4))
    except (FileNotFoundError, IsADirectoryError):
        return False


def trim_leading_silence(audio):
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        return audio
    result = subprocess.run([
        ffmpeg, "-nostdin", "-hide_banner", "-loglevel", "error", "-i", "pipe:0",
        "-af", "silenceremove=start_periods=1:start_duration=0.02:start_threshold=-55dB:start_silence=0.08:detection=rms:window=0.015",
        "-c:a", "libmp3lame", "-q:a", "2", "-f", "mp3", "pipe:1",
    ], input=audio, capture_output=True, check=False)
    if result.returncode == 0 and is_mp3(result.stdout):
        return result.stdout
    return audio


def write_atomic(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as output:
        staged = Path(output.name)
    try:
        staged.write_bytes(data)
        staged.chmod(0o644)
        staged.replace(path)
    finally:
        staged.unlink(missing_ok=True)


def billing_month():
    return datetime.now(BILLING_TIME_ZONE).strftime("%Y-%m")


def usage_database(readonly=False):
    if readonly and USAGE_PATH.is_file():
        return sqlite3.connect(f"{USAGE_PATH.as_uri()}?mode=ro", uri=True)
    if not readonly:
        USAGE_PATH.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    database = sqlite3.connect(":memory:" if readonly else USAGE_PATH)
    database.executescript("""
        CREATE TABLE IF NOT EXISTS chirp_requests (
            id INTEGER PRIMARY KEY,
            project TEXT NOT NULL,
            month TEXT NOT NULL,
            characters INTEGER NOT NULL,
            confirmed INTEGER NOT NULL DEFAULT 0
        );
        CREATE TABLE IF NOT EXISTS billing_checks (
            project TEXT NOT NULL,
            month TEXT NOT NULL,
            characters INTEGER NOT NULL,
            checked_at TEXT NOT NULL,
            PRIMARY KEY (project, month)
        );
    """)
    return database


def local_usage(database, project, month):
    return database.execute("""
        SELECT COALESCE(SUM(characters * confirmed), 0), COALESCE(SUM(characters), 0)
        FROM chirp_requests WHERE project = ? AND month = ?
    """, (project, month)).fetchone()


def record_billing_check(database, project, month, characters):
    checked_at = datetime.now(BILLING_TIME_ZONE).isoformat(timespec="seconds")
    with database:
        database.execute("""
            INSERT OR REPLACE INTO billing_checks (project, month, characters, checked_at)
            VALUES (?, ?, ?, ?)
        """, (project, month, characters, checked_at))


def show_usage(database, project, month, planned=0, billing_used=None):
    confirmed, tracked = local_usage(database, project, month)
    billing_check = database.execute("""
        SELECT characters, checked_at FROM billing_checks WHERE project = ? AND month = ?
    """, (project, month)).fetchone()
    if billing_used is not None:
        billing_check = (billing_used, "supplied for this plan")
    print(f"{project} / {month} (Pacific Time)")
    print(f"WordMiner: {confirmed:,} confirmed characters, {tracked - confirmed:,} unconfirmed")
    print(f"Chirp 3: HD monthly free allowance: {FREE_CHARACTERS:,} characters")
    if planned:
        print(f"Planned synthesis: {planned:,} characters")
    if billing_check is None:
        print("Billing-account-wide usage: not checked")
    else:
        billing_used, checked_at = billing_check
        print(f"Last Cloud Billing check: {billing_used:,} characters ({checked_at})")
        remaining = FREE_CHARACTERS - billing_used - tracked
        if billing_used > FREE_CHARACTERS:
            print("Reported usage exceeds the free allowance.")
        print(f"Conservative free characters remaining: {max(0, remaining):,}")
    return tracked


def check_free_allowance(billing_used, tracked, pending):
    if billing_used is None:
        raise SystemExit("Check this month's Chirp 3: HD usage for the billing account in Cloud Billing, "
                         "then pass the total in characters with --billing-used.")
    # Billing data may lag. Count every locally submitted request in addition to the report.
    if billing_used + tracked + pending > FREE_CHARACTERS:
        raise SystemExit("This batch may exceed the free allowance. No more audio requests were sent.")


def access_token():
    gcloud = shutil.which("gcloud")
    if not gcloud:
        raise SystemExit("Install the Google Cloud CLI and run gcloud auth application-default login.")
    login = subprocess.run([gcloud, "auth", "application-default", "print-access-token"],
                           stdout=subprocess.PIPE, text=True, check=False)
    token = login.stdout.strip()
    if login.returncode != 0 or not token:
        raise SystemExit("Connect Application Default Credentials before generating audio.")
    return token


def reserve_request(database, args, month, word):
    if month != billing_month():
        raise SystemExit("A new billing month started. Check its usage before continuing.")
    with database:
        database.execute("BEGIN IMMEDIATE")
        _, tracked = local_usage(database, args.project, month)
        check_free_allowance(args.billing_used, tracked, len(word))
        return database.execute("""
            INSERT INTO chirp_requests (project, month, characters) VALUES (?, ?, ?)
        """, (args.project, month, len(word))).lastrowid


def save_audio(database, output, word, request_id, audio):
    with database:
        database.execute("UPDATE chirp_requests SET confirmed = 1 WHERE id = ?", (request_id,))
    if not is_mp3(audio):
        raise SystemExit(f"Invalid MP3 returned for {word!r}.")
    write_atomic(output / f"{word}.mp3", trim_leading_silence(audio))


def generate_audio(args, output, missing):
    month = billing_month()
    planned = sum(map(len, missing))
    with closing(usage_database()) as database:
        if args.billing_used is not None:
            record_billing_check(database, args.project, month, args.billing_used)
        tracked = show_usage(database, args.project, month, planned)
        check_free_allowance(args.billing_used, tracked, planned)
        token = access_token()
        output.mkdir(parents=True, exist_ok=True)
        for word in missing:
            request_id = reserve_request(database, args, month, word)
            audio = request_audio(word, args.voice, args.project, token)
            save_audio(database, output, word, request_id, audio)
        show_usage(database, args.project, month)


def plan_curriculum(missing, available):
    planned = []
    for level, word in missing:
        if available is not None:
            if len(word) > available:
                break
            available -= len(word)
        planned.append((level, word))
    return planned


def ready_words(output):
    return {path.stem for path in output.glob("*.mp3") if WORD_PATTERN.fullmatch(path.stem) and has_mp3(path)}


def write_manifest(voice, words):
    manifest = json.dumps({"voice": voice, "words": words}, ensure_ascii=False)
    write_atomic(PRONUNCIATION_DIR / "manifest.js", f"window.wordMinerPronunciation = {manifest};\n".encode("utf-8"))


def complete_levels(entries, available):
    for level, word in entries:
        if word not in available:
            return level - 1
    return entries[-1][0]


def generate_curriculum(args, output, plan, database, month, on_saved):
    pending = deque()
    token = None
    refresh_at = 0
    next_request_at = 0
    failure = None

    def save_next():
        word, request_id, future = pending.popleft()
        save_audio(database, output, word, request_id, future.result())
        on_saved(word)

    with ThreadPoolExecutor(max_workers=BULK_WORKERS) as workers:
        try:
            for _, word in plan:
                while pending and (pending[0][2].done() or len(pending) == BULK_WORKERS):
                    save_next()
                if time.monotonic() >= refresh_at:
                    token = access_token()
                    refresh_at = time.monotonic() + 55 * 60
                time.sleep(max(0, next_request_at - time.monotonic()))
                request_id = reserve_request(database, args, month, word)
                future = workers.submit(request_audio, word, args.voice, args.project, token)
                pending.append((word, request_id, future))
                next_request_at = time.monotonic() + 60 / BULK_REQUESTS_PER_MINUTE
        except (Exception, SystemExit, KeyboardInterrupt) as error:
            failure = error

        # Publish audio returned by requests already in flight, in submission order.
        while pending:
            try:
                save_next()
            except (Exception, SystemExit) as error:
                if failure is None:
                    failure = error
    if failure is not None:
        raise failure


def run_curriculum(args, output):
    entries = curriculum_entries()
    target = [(level, word) for level, word in entries if level <= args.through_level]
    ready = ready_words(output)
    missing = [(level, word) for level, word in target if word not in ready]
    generated_count = 0
    generated_characters = 0

    def publish():
        course_words = [word for _, word in entries if word in ready]
        write_manifest(args.voice, course_words + sorted(ready.difference(course_words)))

    def on_saved(word):
        nonlocal generated_count, generated_characters
        ready.add(word)
        generated_count += 1
        generated_characters += len(word)
        if generated_count % 100 == 0:
            publish()
            level = complete_levels(target, ready)
            print(f"{generated_count:,} MP3s generated ({generated_characters:,} characters); "
                  f"complete through level {level:,}.", flush=True)

    month = billing_month()
    with closing(usage_database(readonly=args.dry_run)) as database:
        _, tracked = local_usage(database, args.project, month)
        if args.billing_used is not None and not args.dry_run:
            record_billing_check(database, args.project, month, args.billing_used)
        available = None if args.billing_used is None else max(0, FREE_CHARACTERS - args.billing_used - tracked)
        plan = plan_curriculum(missing, available)
        planned_characters = sum(len(word) for _, word in plan)
        show_usage(database, args.project, month, planned_characters,
                   billing_used=args.billing_used if args.dry_run else None)
        planned_level = complete_levels(target, ready.union(word for _, word in plan))
        print(f"Through level {target[-1][0]:,}: {len(missing):,} missing, {len(plan):,} planned; "
              f"complete levels after plan: {planned_level:,}.", flush=True)
        if args.dry_run:
            if available is None:
                print("Provide --billing-used to see how much of the plan fits the free allowance.")
            return

        if missing and args.billing_used is None:
            check_free_allowance(None, tracked, 0)
        output.mkdir(parents=True, exist_ok=True)
        try:
            if plan:
                generate_curriculum(args, output, plan, database, month, on_saved)
        finally:
            publish()
            level = complete_levels(target, ready)
            playable = sum(word in ready for _, word in target)
            print(f"{playable:,}/{len(target):,} curriculum MP3s ready through requested level {target[-1][0]:,}; "
                  f"complete through level {level:,}. Generated this run: {generated_count:,} "
                  f"({generated_characters:,} characters).", flush=True)
            show_usage(database, args.project, month)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", default=DEFAULT_PROJECT, help="Google Cloud quota project ID (default: wordminner)")
    parser.add_argument("--voice", default="en-US-Chirp3-HD-Kore", help="Chirp 3: HD voice name for en-US")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--samples", type=Path, help="Create three audition clips here without changing the game")
    mode.add_argument("--usage", action="store_true", help="Show the current month's usage without making requests")
    mode.add_argument("--curriculum", action="store_true", help="Generate curriculum audio in level order within the free allowance")
    parser.add_argument("--through-level", type=int, help="Limit curriculum generation to this level (default: 1000)")
    parser.add_argument("--dry-run", action="store_true", help="Preview the curriculum plan without calling Google or writing files")
    parser.add_argument("--billing-used", type=int, help="Current month's total Chirp 3: HD characters from Cloud Billing")
    args = parser.parse_args()
    if args.billing_used is not None and args.billing_used < 0:
        parser.error("--billing-used cannot be negative")
    if args.through_level is not None and not 1 <= args.through_level <= 1000:
        parser.error("--through-level must be between 1 and 1000")
    if not args.curriculum and (args.through_level is not None or args.dry_run):
        parser.error("--through-level and --dry-run require --curriculum")
    args.through_level = args.through_level or 1000
    if args.usage:
        month = billing_month()
        with closing(usage_database()) as database:
            if args.billing_used is not None:
                record_billing_check(database, args.project, month, args.billing_used)
            show_usage(database, args.project, month)
        return
    if not re.fullmatch(r"en-US-Chirp3-HD-[A-Za-z]+", args.voice):
        parser.error("--voice must be an en-US Chirp 3: HD voice name")
    if args.samples is not None and args.samples.resolve() == PRONUNCIATION_DIR.resolve():
        parser.error("Choose a separate directory for samples")

    output = (args.samples or PRONUNCIATION_DIR) / args.voice
    if args.curriculum:
        run_curriculum(args, output)
        return

    words = SAMPLE_WORDS if args.samples is not None else project_words()
    missing = [word for word in words if not has_mp3(output / f"{word}.mp3")]
    if missing:
        generate_audio(args, output, missing)

    if args.samples is None:
        write_manifest(args.voice, words + sorted(ready_words(output).difference(words)))
    print(f"{len(words)} MP3s ready in {output} ({len(missing)} generated)")


if __name__ == "__main__":
    try:
        main()
    except URLError as error:
        raise SystemExit(str(error)) from None
