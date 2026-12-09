"""Generate missing Korean or Vietnamese course headwords with the shared Chirp usage ledger."""
import argparse
import json
import os
import re
import sys
import time
from pathlib import Path
from types import SimpleNamespace
from urllib.error import URLError

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import generate_pronunciation as speech


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--language', choices=['vi', 'ko'], required=True)
    parser.add_argument('sources', nargs='+', type=Path)
    parser.add_argument('--rpm', type=int, choices=range(1, 121), metavar='1..120', default=120)
    opts = parser.parse_args()
    course = 'korean-course' if opts.language == 'ko' else 'vietnamese-course'
    output = HERE / course / 'audio'
    output.mkdir(parents=True, exist_ok=True)
    planned = {}
    for source in opts.sources:
        records = json.loads(source.read_text())
        for row in records:
            for item in row.get('entries', [row]):
                word = item['word']
                if opts.language == 'ko':
                    source_id = item['sourceId']
                    if not isinstance(source_id, int) or source_id <= 0 or not re.fullmatch('[가-힣]+', word):
                        raise ValueError('Invalid Korean source record in ' + str(source))
                    key = 'ko-' + str(source_id)
                else:
                    key = item['id']
                    if not re.fullmatch(r'[a-z0-9][a-z0-9-]*', key) or not word.strip() or not all(
                            ch.isalpha() or ch in " -’'" for ch in word):
                        raise ValueError('Invalid Vietnamese source record in ' + str(source))
                if key in planned and planned[key] != word:
                    raise ValueError('Conflicting headwords for ' + key)
                planned[key] = word
    for key in planned:
        existing = output / (key + '.mp3')
        if existing.is_file() and not speech.is_mp3(existing.read_bytes()):
            raise ValueError('Invalid existing recording: ' + str(existing))
    if all((output / (key + '.mp3')).is_file() for key in planned):
        print(f'{len(planned)}/{len(planned)} recordings already present.')
        return
    env_file = ROOT / '.env'
    settings = {}
    if env_file.is_file():
        for line in env_file.read_text().splitlines():
            if line.strip() and not line.lstrip().startswith('#') and '=' in line:
                key, value = line.split('=', 1)
                settings[key.strip()] = value.strip().strip("'\"")
    project = os.environ.get('GOOGLE_TTS_PROJECT_ID') or settings.get('GOOGLE_TTS_PROJECT_ID')
    credentials = os.environ.get('GOOGLE_TTS_CREDENTIALS_PATH') or settings.get('GOOGLE_TTS_CREDENTIALS_PATH')
    if credentials:
        os.environ.setdefault('GOOGLE_APPLICATION_CREDENTIALS', str(Path(credentials).expanduser()))
    if not project:
        raise SystemExit('Set GOOGLE_TTS_PROJECT_ID in the environment or project .env.')
    speech.BULK_REQUESTS_PER_MINUTE = opts.rpm
    speech.BULK_WORKERS = 3
    voice = ('ko-KR' if opts.language == 'ko' else 'vi-VN') + '-Chirp3-HD-Aoede'
    with speech.usage_database() as db:
        month = speech.billing_month()
        billing = db.execute('SELECT characters FROM billing_checks WHERE project=? AND month=?', (project, month)).fetchone()
        args = SimpleNamespace(voice=voice, project=project, billing_used=billing[0] if billing else None,
                               vietnamese=False, examples=False, require_audible=True)
        retried_audio = False
        for attempt in range(5):
            missing = [(key, value) for key, value in planned.items() if not (output / (key + '.mp3')).is_file()]
            if not missing:
                break
            chars = sum(len(text) for _, text in missing)
            speech.check_free_allowance(args.billing_used, speech.local_usage(db, project, month)[1], chars)
            print(f'{len(missing)} remaining headwords, {chars} characters, {speech.BULK_REQUESTS_PER_MINUTE} RPM.', flush=True)
            saved = len(planned) - len(missing)

            def report_saved(_key):
                nonlocal saved
                saved += 1
                if saved % 25 == 0 or saved == len(planned):
                    print(f'{saved}/{len(planned)} complete.', flush=True)

            try:
                speech.generate_curriculum(args, output, missing, db, month, report_saved)
                break
            except (SystemExit, URLError, TimeoutError) as error:
                if not retried_audio and ('has no audible signal' in str(error) or 'Invalid MP3 returned' in str(error)) and attempt < 4:
                    retried_audio = True
                    print('Retrying the missing recording after an invalid audio response.', flush=True)
                    continue
                transient = isinstance(error, (TimeoutError, URLError)) or re.search(r'HTTP (429|5\d\d)', str(error))
                if not transient or attempt == 4:
                    raise
                speech.BULK_REQUESTS_PER_MINUTE = max(1, speech.BULK_REQUESTS_PER_MINUTE // 2)
                pause = 30 * 2 ** attempt
                print(f'Temporary service error. Resuming missing recordings in {pause} seconds.', flush=True)
                time.sleep(pause)


if __name__ == '__main__':
    main()
