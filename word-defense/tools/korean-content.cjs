const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const units = require('./korean-course/units.json');
const expansion = require('./korean-course/expansion.json');

const source = {
  author: 'National Institute of Korean Language',
  researchers: '김중섭 외 13명',
  originalTitle: '국제 통용 한국어 표준 교육과정 적용 연구',
  title: '2017 Standard Curriculum for Korean Language Education, Phase 4',
  edition: 'Graded vocabulary and grammar workbook, revised 2020-11-17',
  url: 'https://www.korean.go.kr/front/reportData/reportDataView.do?report_seq=932',
  license: 'Korea Open Government License, Type 1 (Attribution)',
  licenseUrl: 'https://www.kogl.or.kr/info/license.do',
  scope: 'Headwords and curriculum grades. English glosses, translations, examples and stage selection were created for this game.',
};

function getKoreanCourse() {
  const entries = [];
  const words = new Set();
  const ids = new Set();
  const meanings = new Set();
  function lesson(unit) {
    const stageWords = unit.entries.map(entry => {
      const { sourceId, word, grade, example, meaning, translation, reading } = entry;
      assert.ok(Number.isInteger(sourceId) && Number.isInteger(grade) && grade >= 3 && grade <= 6);
      assert.match(word, /^[가-힣]+$/u);
      if (reading) assert.match(reading, /^[가-힣]+$/u);
      assert.match(meaning, /^[A-Za-z]/u);
      assert.match(translation, /^[A-Za-z]/u);
      assert.match(example, /[가-힣]/u);
      // An inflected predicate may be a valid example without a literal gap.
      const cloze = example.split(word).length === 2 ? example.replace(word, '_____') : '';
      const id = 'ko-' + sourceId;
      assert.ok(!ids.has(id) && !words.has(word) && !meanings.has(meaning), 'Duplicate course item: ' + word);
      words.add(word);
      ids.add(id);
      meanings.add(meaning);
      entries.push({ ...entry, id, cloze, contrast: unit.name,
        audio: 'res://content/audio/' + id + '.mp3' });
      return id;
    });
    return { name: unit.name, sample: unit.entries.slice(0, 3).map(entry => entry.word).join(' · '),
      words: stageWords, unlockThrough: entries.length };
  }
  function review() {
    return { name: 'Comprehensive review', sample: 'Review all ' + entries.length + ' words',
      words: [], unlockThrough: entries.length };
  }
  const stages = units.map(lesson);
  stages.push(review()); // Keep the 45-word checkpoint at stage ten.
  stages.push(...expansion.map(lesson));
  stages.push(review());
  return { language: 'ko', label: 'Korean', locale: 'ko-KR', baseLanguage: 'en',
    voice: 'ko-KR-Chirp3-HD-Aoede', speed: 1, source, stages, entries };
}

function writeKoreanContent(stagedProjectDir, check = false) {
  const course = getKoreanCourse();
  const content = path.join(stagedProjectDir, 'content');
  const audio = path.join(content, 'audio');
  if (!check) fs.mkdirSync(audio, { recursive: true });
  for (const { id } of course.entries) {
    const file = id + '.mp3';
    const recording = path.join(__dirname, 'korean-course', 'audio', file);
    assert.ok(fs.statSync(recording).size > 0, 'Empty Korean recording: ' + file);
    if (check) assert.ok(fs.readFileSync(recording).equals(fs.readFileSync(path.join(audio, file))), 'Recording mismatch: ' + id);
    else fs.copyFileSync(recording, path.join(audio, file));
  }
  const manifest = path.join(content, 'course.json');
  const json = JSON.stringify(course, null, 2) + '\n';
  if (check) assert.equal(fs.readFileSync(manifest, 'utf8'), json, 'Stale Korean course manifest');
  else fs.writeFileSync(manifest, json);
  return course;
}

module.exports = { getKoreanCourse, writeKoreanContent };
