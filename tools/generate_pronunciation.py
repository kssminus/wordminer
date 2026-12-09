"""Generate WordMiner pronunciation MP3s with Google Cloud Chirp 3: HD."""

import argparse
import base64
import hashlib
import json
import re
import shutil
import sqlite3
import subprocess
import tempfile
import time
import unicodedata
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
VIETNAMESE_VOICE = "vi-VN-Chirp3-HD-Aoede"
ENGLISH_VOICE = "en-US-Chirp3-HD-Kore"
EXAMPLE_VOICES = {"en": ENGLISH_VOICE, "vi": VIETNAMESE_VOICE}
VIETNAMESE_UNIT_RANGES = ((2, 7), (8, 13), (14, 20), (21, 31), (32, 42), (43, 54))
VIETNAMESE_LEVELS_PER_MINE = 5
VIETNAMESE_MAX_LEVEL = VIETNAMESE_UNIT_RANGES[-1][1] * VIETNAMESE_LEVELS_PER_MINE
VIETNAMESE_TONES = (
    ("tone-ngang", "ma", "ngang"),
    ("tone-huyen", "mà", "huyền"),
    ("tone-sac", "má", "sắc"),
    ("tone-hoi", "mả", "hỏi"),
    ("tone-nga", "mã", "ngã"),
    ("tone-nang", "mạ", "nặng"),
)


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
        "voice": {"languageCode": voice.split("-Chirp3-HD-", 1)[0], "name": voice},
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
    start = 0
    if data.startswith(b"ID3"):
        if len(data) < 10 or any(byte & 0x80 for byte in data[6:10]):
            return False
        size = 0
        for byte in data[6:10]:
            size = (size << 7) | byte
        start = 10 + size
        if data[3] == 4 and data[5] & 0x10:
            start += 10
    if len(data) < start + 4 or data[start] != 0xFF:
        return False
    header = data[start + 1]
    return header & 0xE0 == 0xE0 and header & 0x06 != 0


def has_mp3(path):
    try:
        with path.open("rb") as audio:
            return is_mp3(audio.read(4096))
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


def has_audible_signal(audio):
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        return True
    result = subprocess.run([
        ffmpeg, "-nostdin", "-hide_banner", "-xerror", "-i", "pipe:0",
        "-af", "volumedetect", "-f", "null", "-",
    ], input=audio, capture_output=True, check=False)
    peak = re.search(rb"max_volume: (-?[\d.]+) dB", result.stderr)
    return result.returncode == 0 and peak is not None and float(peak[1]) >= -38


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


def save_audio(database, output, word, request_id, audio, *, require_audible=False):
    with database:
        database.execute("UPDATE chirp_requests SET confirmed = 1 WHERE id = ?", (request_id,))
    if not is_mp3(audio):
        raise SystemExit(f"Invalid MP3 returned for {word!r}.")
    audio = trim_leading_silence(audio)
    if require_audible and not has_audible_signal(audio):
        raise SystemExit(f"MP3 for {word!r} has no audible signal. Check the synthesis text.")
    write_atomic(output / f"{word}.mp3", audio)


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
    next_request_at = getattr(args, "next_request_at", 0)
    failure = None

    def save_next():
        file_id, request_id, future = pending.popleft()
        save_audio(database, output, file_id, request_id, future.result(),
                   require_audible=args.vietnamese or args.examples or getattr(args, "require_audible", False))
        on_saved(file_id)

    with ThreadPoolExecutor(max_workers=BULK_WORKERS) as workers:
        try:
            for file_id, text in plan:
                while pending and (pending[0][2].done() or len(pending) == BULK_WORKERS):
                    save_next()
                if time.monotonic() >= refresh_at:
                    token = access_token()
                    refresh_at = time.monotonic() + 55 * 60
                time.sleep(max(0, next_request_at - time.monotonic()))
                request_id = reserve_request(database, args, month, text)
                future = workers.submit(request_audio, text, args.voice, args.project, token)
                pending.append((file_id, request_id, future))
                next_request_at = time.monotonic() + 60 / BULK_REQUESTS_PER_MINUTE
                args.next_request_at = next_request_at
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
                generate_curriculum(args, output, ((word, word) for _, word in plan), database, month, on_saved)
        finally:
            publish()
            level = complete_levels(target, ready)
            playable = sum(word in ready for _, word in target)
            print(f"{playable:,}/{len(target):,} curriculum MP3s ready through requested level {target[-1][0]:,}; "
                  f"complete through level {level:,}. Generated this run: {generated_count:,} "
                  f"({generated_characters:,} characters).", flush=True)
            show_usage(database, args.project, month)


def read_data_file(filename, variable):
    path = ROOT / "data" / filename
    try:
        contents = path.read_text(encoding="utf-8")
        assignment = re.fullmatch(rf"\s*window\.{variable}\s*=\s*(.*?);\s*", contents, re.DOTALL)
        if not assignment:
            raise ValueError(f"expected an assignment to window.{variable}")
        return json.loads(assignment[1])
    except (OSError, ValueError) as error:
        raise SystemExit(f"Could not read Vietnamese curriculum {path}: {error}") from None


def vietnamese_synthesis_text(entry):
    if "speech" in entry:
        return entry["speech"]
    word = entry["word"]
    # Very short inputs can be silent without a sentence boundary.
    if len(word) <= 3 and word.isalpha():
        return word[0].upper() + word[1:] + "."
    return word


def vietnamese_entries(through_level):
    entries = read_data_file("vietnamese-curriculum.js", "wordMinerVietnameseCurriculum")["entries"]
    for first_mine, last_mine in VIETNAMESE_UNIT_RANGES:
        if through_level <= (first_mine - 1) * VIETNAMESE_LEVELS_PER_MINE:
            break
        units = read_data_file(
            f"vietnamese-units-{first_mine:02d}-{last_mine:02d}.js",
            f"wordMinerVietnameseUnits{first_mine:02d}To{last_mine:02d}",
        )
        if len(units) != last_mine - first_mine + 1:
            raise SystemExit(f"Expected Vietnamese mines {first_mine}–{last_mine}")
        for unit in units:
            if len(unit["entries"]) != 15:
                raise SystemExit(f"Expected 15 Vietnamese items in {unit['topic']!r}")
            entries.extend(unit["entries"])

    entries = entries[:through_level * 3]
    if len(entries) != through_level * 3:
        raise SystemExit(f"Expected three Vietnamese items per level through level {through_level}")
    return entries


def vietnamese_pronunciations(through_level):
    items = [(entry["id"], vietnamese_synthesis_text(entry)) for entry in vietnamese_entries(through_level)]
    items.extend((file_id, text) for file_id, text, _ in VIETNAMESE_TONES)
    if len({file_id for file_id, _ in items}) != len(items) or any(
        not re.fullmatch(r"[a-z]+(?:-[a-z]+)*", file_id) or not text.strip()
        or text != unicodedata.normalize("NFC", text) for file_id, text in items
    ):
        raise SystemExit("Use unique ASCII file IDs and NFC Vietnamese headwords")
    return items


def run_vietnamese(args, output):
    target = vietnamese_pronunciations(args.through_level)
    ready = ready_words(output)
    missing = [(file_id, text) for file_id, text in target if file_id not in ready]
    planned = sum(len(text) for _, text in missing)
    month = billing_month()
    with closing(usage_database(readonly=args.dry_run)) as database:
        if args.billing_used is None:
            check = database.execute(
                "SELECT characters FROM billing_checks WHERE project = ? AND month = ?",
                (args.project, month),
            ).fetchone()
            if check:
                args.billing_used = check[0]
            show_usage(database, args.project, month, planned)
        else:
            if not args.dry_run:
                record_billing_check(database, args.project, month, args.billing_used)
            show_usage(database, args.project, month, planned,
                       billing_used=args.billing_used if args.dry_run else None)
        print(f"Vietnamese through level {args.through_level}: {len(missing)}/{len(target)} clips missing.", flush=True)
        if args.dry_run:
            return
        if missing:
            _, tracked = local_usage(database, args.project, month)
            check_free_allowance(args.billing_used, tracked, planned)
            output.mkdir(parents=True, exist_ok=True)

            def on_saved(file_id):
                ready.add(file_id)
                completed = sum(file_id in ready for file_id, _ in target)
                if completed % 50 == 0:
                    print(f"{completed}/{len(target)} Vietnamese MP3s ready.", flush=True)

            generate_curriculum(args, output, missing, database, month, on_saved)

        manifest = {
            "voice": args.voice,
            "words": ([file_id for file_id, _ in target]
                      if args.through_level == VIETNAMESE_MAX_LEVEL else sorted(ready)),
            "region": f"베트남어 · Google Chirp 3: HD {args.voice.rsplit('-', 1)[-1]}",
            "toneSamples": [
                {"id": file_id, "syllable": text, "tone": tone} for file_id, text, tone in VIETNAMESE_TONES
            ],
        }
        write_atomic(PRONUNCIATION_DIR / "vietnamese-manifest.js",
                     ("window.wordMinerVietnamesePronunciation = " +
                      json.dumps(manifest, ensure_ascii=False, indent=2) + ";\n").encode("utf-8"))
        print(f"{len(target)} Vietnamese MP3s ready ({len(missing)} generated).", flush=True)
        show_usage(database, args.project, month)


def example_plan():
    glossary_path = ROOT / "data" / "korean-glossary.js"
    glossary_source = glossary_path.read_text(encoding="utf-8").split("window.wordMinerKoreanGlossary = ", 1)[1]
    glossary = json.loads(re.sub(r",\s*}$", "}", glossary_source.strip().removesuffix(";")))
    courses = {
        "en": [(word, glossary[word][2]) for _, word in curriculum_entries()],
        "vi": [(entry["id"], entry["study"]) for entry in vietnamese_entries(VIETNAMESE_MAX_LEVEL)],
    }
    plan = {}
    for course, entries in courses.items():
        voice = EXAMPLE_VOICES[course]
        paths, texts = {}, {}
        for word, raw in entries:
            text = unicodedata.normalize("NFC", raw.strip())
            if not text or len(text.encode("utf-8")) > 5000:
                raise SystemExit(f"Invalid example text for {course}/{word}")
            key = hashlib.sha256(text.encode("utf-8")).hexdigest()
            paths[word] = key
            texts[key] = text
        output = PRONUNCIATION_DIR / "examples" / voice
        ready = {key for key in texts if has_mp3(output / f"{key}.mp3")}
        plan[course] = (voice, output, paths, texts, ready)
    return plan


def publish_examples(plan):
    manifest = {
        course: {"voice": voice, "entries": {word: key for word, key in paths.items() if key in ready}}
        for course, (voice, _, paths, _, ready) in plan.items()
    }
    write_atomic(PRONUNCIATION_DIR / "examples-manifest.js", (
        "window.wordMinerExamplePronunciation = " + json.dumps(manifest, ensure_ascii=False, indent=2) + ";\n"
    ).encode("utf-8"))


def run_examples(args):
    plan = example_plan()
    total = 0
    for course, (_, _, paths, texts, ready) in plan.items():
        characters = sum(len(text) for key, text in texts.items() if key not in ready)
        total += characters
        print(f"{course}: {len(paths):,} examples, {len(texts) - len(ready):,} unique clips missing, "
              f"{characters:,} characters.", flush=True)
    month = billing_month()
    with closing(usage_database(readonly=args.dry_run)) as database:
        tracked = show_usage(database, args.project, month, total, billing_used=args.billing_used)
        if args.dry_run:
            return
        if total:
            check_free_allowance(args.billing_used, tracked, total)
            record_billing_check(database, args.project, month, args.billing_used)
        try:
            for course, (voice, output, _, texts, ready) in plan.items():
                missing = [(key, text) for key, text in texts.items() if key not in ready]
                if not missing:
                    continue
                output.mkdir(parents=True, exist_ok=True)
                args.voice = voice

                def saved(key):
                    ready.add(key)
                    if len(ready) % 50 == 0:
                        print(f"{course}: {len(ready):,}/{len(texts):,} example clips ready.", flush=True)
                        publish_examples(plan)

                generate_curriculum(args, output, missing, database, month, saved)
        finally:
            publish_examples(plan)
        show_usage(database, args.project, month)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", default=DEFAULT_PROJECT, help="Google Cloud quota project ID (default: wordminner)")
    parser.add_argument("--voice", help="Chirp 3: HD voice name for the selected curriculum locale")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--samples", type=Path, help="Create three audition clips here without changing the game")
    mode.add_argument("--usage", action="store_true", help="Show the current month's usage without making requests")
    mode.add_argument("--curriculum", action="store_true", help="Generate curriculum audio in level order within the free allowance")
    mode.add_argument("--vietnamese", action="store_true", help="Generate Vietnamese curriculum and tone comparison audio")
    mode.add_argument("--examples", action="store_true", help="Generate English and Vietnamese example sentence audio")
    parser.add_argument("--through-level", type=int, help="Limit curriculum generation to this level")
    parser.add_argument("--dry-run", action="store_true", help="Preview the curriculum plan without calling Google or writing files")
    parser.add_argument("--billing-used", type=int, help="Current month's total Chirp 3: HD characters from Cloud Billing")
    args = parser.parse_args()
    if args.billing_used is not None and args.billing_used < 0:
        parser.error("--billing-used cannot be negative")
    max_level = VIETNAMESE_MAX_LEVEL if args.vietnamese else 1000
    if args.through_level is not None and not 1 <= args.through_level <= max_level:
        parser.error(f"--through-level must be between 1 and {max_level}")
    if args.examples:
        if args.voice or args.through_level is not None:
            parser.error("--examples uses the existing course voices and all levels")
        run_examples(args)
        return
    if not (args.curriculum or args.vietnamese) and (args.through_level is not None or args.dry_run):
        parser.error("--through-level and --dry-run require --curriculum, --vietnamese, or --examples")
    args.through_level = args.through_level or max_level
    locale = "vi-VN" if args.vietnamese else "en-US"
    args.voice = args.voice or (VIETNAMESE_VOICE if args.vietnamese else ENGLISH_VOICE)
    if args.usage:
        month = billing_month()
        with closing(usage_database()) as database:
            if args.billing_used is not None:
                record_billing_check(database, args.project, month, args.billing_used)
            show_usage(database, args.project, month)
        return
    if not re.fullmatch(rf"{locale}-Chirp3-HD-[A-Za-z]+", args.voice):
        parser.error(f"--voice must be a {locale} Chirp 3: HD voice name")
    if args.samples is not None and args.samples.resolve() == PRONUNCIATION_DIR.resolve():
        parser.error("Choose a separate directory for samples")

    output = (args.samples or PRONUNCIATION_DIR) / args.voice
    if args.vietnamese:
        run_vietnamese(args, output)
        return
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
