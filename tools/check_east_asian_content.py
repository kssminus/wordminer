"""Validate editorial readings, lesson shape, and published Japanese/Mandarin audio."""
import argparse
import json
from pathlib import Path
import re
import unicodedata

from generate_east_asian_audio import LOCALES, PRONUNCIATION_DIR, ROOT, clip
from generate_pronunciation import has_mp3

TONE_MARKS = {"\N{COMBINING MACRON}": 1, "\N{COMBINING ACUTE ACCENT}": 2,
              "\N{COMBINING CARON}": 3, "\N{COMBINING GRAVE ACCENT}": 4}


def payload(path, assignment):
    text = path.read_text(encoding="utf-8")
    before, after = text.split(" = ", 1)
    if before.strip() != assignment:
        raise ValueError(f"Wrong assignment in {path}")
    return json.loads(after.strip().removesuffix(";"))


def verify(course, units, manifest, audio_root):
    if len(units) not in (20, 67):
        raise ValueError(f"{course}: expected 20 or 67 mines")
    words = set()
    references = {field: {} for field in ("wordFiles", "examples")}
    for mine, unit in enumerate(units):
        if not unit["topic"] or len(unit["entries"]) != 15:
            raise ValueError(f"{course}: mine {mine + 1} needs one topic and 15 entries")
        for index, entry in enumerate(unit["entries"], mine * 15 + 1):
            word, reading = entry["word"], entry["reading"]
            normalized = unicodedata.normalize("NFC", word)
            correct_id = f"{course}-{index:03}"
            if entry["id"] != correct_id or normalized in words:
                raise ValueError(f"{correct_id}: invalid ID or duplicate word {word}")
            words.add(normalized)
            if any(not value.strip() or not unicodedata.is_normalized("NFC", value)
                   for value in entry.values() if isinstance(value, str)):
                raise ValueError(f"{correct_id}: empty or non-NFC field")
            if any(not re.search("[가-힣]", entry[field]) for field in ("pos", "gloss", "translation")):
                raise ValueError(f"{correct_id}: Korean gloss, type, or translation missing")
            if course == "ja":
                if not re.fullmatch("[ぁ-ゖー ]+", reading):
                    raise ValueError(f"{correct_id}: reading must use hiragana")
            else:
                tone_marks = [sum(TONE_MARKS.get(mark, 0) for mark in unicodedata.normalize("NFD", syllable))
                              for syllable in reading.split(" ")]
                if entry["tones"] != tone_marks or word not in entry["study"] or any(tone > 4 for tone in tone_marks):
                    raise ValueError(f"{correct_id}: pinyin tone or contextual example mismatch")
            for field, asset in (("word", "wordFiles"), ("study", "examples")):
                references[asset][correct_id] = clip(entry, field)[0]

    hashes = set().union(*[set(files.values()) for files in references.values()])
    if manifest is not None:
        voice = manifest["voice"]
        if not re.fullmatch(LOCALES[course] + r"-Chirp3-HD-[A-Za-z]+", voice) or any(
                manifest[field] != files for field, files in references.items()):
            raise ValueError(f"{course}: manifest voice, count, or content digest mismatch")
        missing = [name for name in hashes if not has_mp3(audio_root / voice / f"{name}.mp3")]
        if missing:
            raise ValueError(f"{course}: {len(missing)} invalid or missing MP3s")
    print(f"{course}: {len(words):,} entries, {len(units)} mines, {len(words)*2:,} audio references"
          + (f" → {len(hashes):,} verified MP3s" if manifest is not None else ""))


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("--data", type=Path, default=ROOT / "data")
    args.add_argument("--audio", action="store_true", help="Also validate the packaged manifest and MP3s")
    args = args.parse_args()
    manifest = payload(PRONUNCIATION_DIR / "east-asian-manifest.js", "window.wordMinerEastAsianPronunciation") if args.audio else None
    for course in LOCALES:
        units = payload(args.data / f"{course}-curriculum.js", f"window.wordMiner{course.title()}Units")
        verify(course, units, manifest[course] if manifest is not None else None, PRONUNCIATION_DIR / "east-asian")


if __name__ == "__main__":
    main()
