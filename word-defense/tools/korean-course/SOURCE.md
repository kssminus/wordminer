# Korean course for English-speaking learners

The campaign covers 1,000 Korean headwords. Stages 1–9 introduce the original 45 words and stage 10 revisits them. The next 95 stages add 955 words grouped by grade and topic, including work, civic life, technology, communication, arts and health. Stage 106 reviews the entire course.

| National curriculum grade | Introductory words | Additional words | Total |
| --- | ---: | ---: | ---: |
| 3 | 18 | 320 | 338 |
| 4 | 19 | 320 | 339 |
| 5 | 4 | 195 | 199 |
| 6 | 4 | 120 | 124 |
| **Total** | **45** | **955** | **1,000** |

## Vocabulary source and selection

The National Institute of Korean Language published *2017년 국제 통용 한국어 표준 교육과정 적용 연구(4단계)* in 2017. 김중섭 led the research team. The course uses the vocabulary and grammar workbook attached to the report, revised November 17, 2020. Its Korea Open Government License Type 1 permits reuse with attribution. The packaged manifest includes the source and license. [Original report and workbook](https://www.korean.go.kr/front/reportData/reportDataView.do?report_seq=932) · [KOGL terms](https://www.kogl.or.kr/info/license.do)

Each entry records the workbook's numeric identifier from column A as `sourceId` and the curriculum grade from column C as `grade`. Column D identifies the headword and sense. For example, row ID 5132 records 자원 in the sense of a resource. The SHA-256 of the workbook used for this edition is `2cde28ab90e04728513e65ef5df4baaa400a4055fe2abd1856889cb983c4c3ac`.

The selected grades guide intermediate and advanced learners preparing for TOPIK II. The selection and teaching order are editorial decisions. The editors used the Korean frequency data in wordfreq 3.1.1 to prioritize common terms within each grade, checked the workbook's examples to distinguish homonyms and organized the selected terms into lessons by meaning. This course does not claim an official TOPIK frequency ranking or predict test content. [wordfreq](https://github.com/rspeer/wordfreq)

## Examples and pronunciation

The English meanings, Korean example sentences and English translations were written for this game. When an example contains the headword exactly once, a cloze replaces that occurrence and retains the surrounding particles. An inflected example can still support meaning and listening questions.

Each headword has an offline MP3 in `audio/`, named after its stable curriculum ID. Google Cloud Text-to-Speech synthesized the 1,000 files with `ko-KR-Chirp3-HD-Aoede` at the default speed. The original 45 cards also have a written Hangul reading aid. The expansion uses recordings. The Korean Basic Dictionary served as an internal pronunciation reference. [Google Cloud voice list](https://docs.cloud.google.com/text-to-speech/docs/list-voices-and-types) · [Korean Basic Dictionary](https://krdict.korean.go.kr/eng)

The repository's generation tool skips existing recordings, uses the same monthly Chirp character ledger as WordMiner and checks that every new file decodes to audible sound. From the repository root, run `python3 word-defense/tools/generate-course-audio.py --language ko word-defense/tools/korean-course/{units,expansion}.json` to restore missing clips using the configured Google Cloud project.
