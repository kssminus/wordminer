const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const { createHash } = require('node:crypto');
const { spawnSync } = require('node:child_process');
const vm = require('node:vm');

const root = path.resolve(__dirname, '../..');
const recordings = 'assets/audio/pronunciation';

// Preserve the original campaign and word IDs before attaching WordMiner units.
const curricula = {
  vi: { label: '베트남어', locale: 'vi-VN' },
  en: {
    label: '영어', locale: 'en-US',
    groups: [
      ['만나고 헤어지기', ['hello', 'goodbye', 'thank']],
      ['자기소개', ['I', 'you', 'name', 'friend']],
      ['먹고 마시기', ['water', 'bread', 'drink']],
      ['교실에서', ['school', 'book', 'pen']],
      ['가족 소개', ['family', 'mother', 'father']],
      ['수 세기', ['one', 'two', 'three']],
      ['하루와 시간', ['today', 'tomorrow', 'morning']],
      ['교통수단', ['bus', 'train']],
      ['왼쪽과 오른쪽', ['left', 'right']],
    ],
  },
  ja: {
    label: '일본어', locale: 'ja-JP', units: 'wordMinerJaUnits',
    groups: [
      ['첫 인사', [1, 2, 3]],
      ['자기소개', [6, 7, 8]],
      ['네와 아니요', [4, 5]],
      ['수 세기', [16, 17, 18]],
      ['음식과 음료', [91, 93, 105]],
      ['가족과 친구', [122, 128, 132]],
      ['위치와 방향', [31, 32, 46, 48, 51]],
      ['교통수단', [61, 62]],
      ['오늘과 내일', [76, 77]],
    ],
  },
  zh: {
    label: '중국어', locale: 'zh-CN', units: 'wordMinerZhUnits',
    groups: [
      ['인사와 작별', [1, 2, 10, 12]],
      ['자기소개', [4, 5, 9]],
      ['음식과 음료', [91, 97, 101]],
      ['가족과 사람', [121, 122, 124, 184]],
      ['수 세기', [17, 18, 19]],
      ['가격 묻기', [3, 31, 32]],
      ['왼쪽과 오른쪽', [53, 54]],
      ['교통과 이동', [64, 68]],
      ['오늘과 내일', [76, 77]],
    ],
  },
};

// WordMiner's English glossary contains the example and gloss. Its examples
// have no Korean translations, so supply the matching sentences here.
const englishTranslations = {
  hello: '안녕하세요, 제 이름은 지나예요.',
  goodbye: '잘 가요! 내일 봐요.',
  thank: '도와주셔서 감사하다는 말을 전하고 싶어요.',
  I: '저는 음악을 무척 좋아해요.',
  you: '당신은 제 친구예요.',
  name: '카드에 이름을 쓰세요.',
  friend: '저는 공원에서 친구를 만났어요.',
  water: '물을 좀 마시세요.',
  bread: '샌드위치를 만들 빵이 좀 필요해요.',
  drink: '운동한 뒤에 물을 마시세요.',
  school: '우리 학교에는 큰 체육관이 있어요.',
  book: '이 책에는 그림이 많아요.',
  pen: '파란색 펜으로 이름을 쓰세요.',
  family: '우리 가족은 저녁을 함께 먹어요.',
  mother: '저희 어머니는 노래 부르기를 좋아하세요.',
  father: '저희 아버지는 아침 식사를 준비하세요.',
  one: '저는 달걀이 한 개 필요해요.',
  two: '우리에게는 의자가 두 개 있어요.',
  three: '저는 오리 세 마리를 봤어요.',
  today: '우리는 오늘 시험이 있어요.',
  tomorrow: '내일 만나요.',
  morning: '우리는 아침에 산책해요.',
  bus: '우리는 버스를 타고 학교에 가요.',
  train: '우리는 기차를 타고 도시로 갔어요.',
  left: '제 왼쪽 신발이 젖었어요.',
  right: '오른손을 드세요.',
};

function readWordMinerScript(relativePath, binding) {
  const window = {};
  const filename = path.join(root, relativePath);
  vm.runInNewContext(fs.readFileSync(filename, 'utf8'), { window }, { filename });
  return window[binding];
}

const viStarterOrder = ["xin-chao", "cam-on", "xin-loi", "an", "uong", "nuoc", "ban", "toi", "co", "khong", "muon", "la", "mot", "hai", "bao-nhieu", "tam-biet", "ten", "gia-dinh", "me", "bo", "rat", "day", "do", "kia", "khoe", "chung-toi"];
const viContrasts = {"xin-chao": "greetings", "toi": "speaker", "mot": "numbers", "hai": "numbers", "tam-biet": "greetings", "day": "demonstratives", "do": "demonstratives", "kia": "demonstratives", "chung-toi": "speaker"};
const viStarterStages = [
  {"name": "첫 인사", "sample": "xin chào · cảm ơn · xin lỗi", "words": ["xin-chao", "cam-on", "xin-loi", "toi", "ban"]},
  {"name": "먹고 마시기", "sample": "ăn · uống · nước", "words": ["an", "uong", "nuoc", "co", "khong", "muon"]},
  {"name": "이름과 가족", "sample": "tên · gia đình · mẹ · bố", "words": ["ten", "gia-dinh", "me", "bo", "ban", "toi"]},
  {"name": "숫자와 수량", "sample": "một · hai · bao nhiêu", "words": ["mot", "hai", "bao-nhieu", "co", "khong", "nuoc"]},
  {"name": "여기와 저기", "sample": "đây · đó · kia", "words": ["day", "do", "kia", "la", "co", "ten"]},
  {"name": "만남과 작별", "sample": "xin chào · khỏe · tạm biệt", "words": ["xin-chao", "khoe", "tam-biet", "cam-on", "xin-loi", "ban"]},
  {"name": "성조로 구분하기", "sample": "nước · bạn · bố · rất", "words": ["nuoc", "ban", "bo", "rat", "me", "la", "uong", "co"]},
  {"name": "원하는 것 말하기", "sample": "muốn · có · không", "words": ["muon", "co", "khong", "an", "uong", "nuoc", "bao-nhieu"]},
  {"name": "우리와 일상 대화", "sample": "chúng tôi · tôi · bạn", "words": ["chung-toi", "toi", "ban", "khoe", "rat", "la", "gia-dinh"]},
  {"name": "종합 복습", "sample": "지금까지 배운 표현 전체", "words": []},
];

function englishSource() {
  const { entries, source } = readWordMinerScript('data/english-curriculum.js', 'wordMinerCurriculum');
  const glossary = readWordMinerScript('data/korean-glossary.js', 'wordMinerKoreanGlossary');
  const manifest = readWordMinerScript(recordings + '/manifest.js', 'wordMinerPronunciation');
  const recorded = new Set(manifest.words);
  const units = [];
  for (const [tier, label] of Object.entries(source.tierLabels)) {
    const tierEntries = entries.filter(entry => entry.tier === tier);
    for (let start = 0; start < tierEntries.length; start += 15) {
      const group = tierEntries.slice(start, start + 15);
      units.push({ name: `${label} 어휘 ${Math.floor(start / 15) + 1}`, entries: group.map(({ headword: word }) => {
        assert.ok(recorded.has(word), 'Missing English recording: ' + word);
        const [, meaning, example] = glossary[word];
        return { id: 'en-' + word.toLowerCase(), word, meaning, example, translation: englishTranslations[word] || '',
          file: path.join(root, recordings, manifest.voice, word + '.mp3') };
      }) });
    }
  }
  return { units, voice: manifest.voice };
}

function vietnameseSource() {
  const data = readWordMinerScript('data/vietnamese-curriculum.js', 'wordMinerVietnameseCurriculum');
  const raw = [{ topic: '인사와 기초 표현', entries: data.entries }];
  for (const [first, last] of [['02', '07'], ['08', '13'], ['14', '20'], ['21', '31'], ['32', '42'], ['43', '54']]) {
    const units = readWordMinerScript(`data/vietnamese-units-${first}-${last}.js`, `wordMinerVietnameseUnits${first}To${last}`);
    raw.push(...units);
  }
  const manifest = readWordMinerScript(recordings + '/vietnamese-manifest.js', 'wordMinerVietnamesePronunciation');
  const recorded = new Set(manifest.words);
  const units = raw.map(({ topic: name, entries }) => ({ name, entries: entries.map(({ id, word, gloss, study: example, translation }) => {
    assert.ok(recorded.has(id), 'Missing Vietnamese recording: ' + id);
    return { id, word, meaning: id === 'khong' ? '안 ~하다' : gloss, example, translation,
      file: path.join(root, recordings, manifest.voice, id + '.mp3') };
  }) }));
  return { units, voice: manifest.voice };
}

function eastAsianSource(lang) {
  const raw = readWordMinerScript('data/' + lang + '-curriculum.js', curricula[lang].units);
  const manifest = readWordMinerScript(recordings + '/east-asian-manifest.js', 'wordMinerEastAsianPronunciation')[lang];
  const units = raw.map(({ topic: name, entries }) => ({ name, entries: entries.map(({ id, word, gloss: meaning, study: example, translation, reading, tones }) => {
    const token = manifest.wordFiles[id];
    assert.match(token, /^[a-f0-9]{64}$/, 'Missing recording: ' + id);
    return { id, word, meaning, example, translation, reading, ...(tones ? { tones } : {}),
      file: path.join(root, recordings, 'east-asian', manifest.voice, token + '.mp3') };
  }) }));
  return { units, voice: manifest.voice };
}

function makeCloze({ word, example }, lang) {
  const literal = word.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  // Preserve the actual surface form. Conjugated or repeated targets remain
  // eligible for meaning/listening cards, without manufacturing a sentence.
  const expression = ['vi', 'en'].includes(lang)
    ? '(?<![\\p{L}\\p{M}\\p{N}])' + literal + '(?![\\p{L}\\p{M}\\p{N}])' : literal;
  const pattern = new RegExp(expression, 'giu');
  return [...example.matchAll(pattern)].length === 1 ? example.replace(pattern, '_____') : '';
}

function reviewStage(count) {
  return { name: '전체 어휘 복습', sample: `${count.toLocaleString('ko-KR')}개 단어 종합 복습`, words: [], unlockThrough: count };
}

function getCourse(lang) {
  assert.ok(Object.hasOwn(curricula, lang), 'Unsupported content language: ' + lang);
  const { label, locale, groups } = curricula[lang];
  const { units, voice } = lang === 'en' ? englishSource() : lang === 'vi' ? vietnameseSource() : eastAsianSource(lang);
  const entriesById = new Map();
  for (const word of units.flatMap(unit => unit.entries)) {
    assert.ok(!entriesById.has(word.id), 'Repeated source ID: ' + word.id);
    assert.ok(word.word && word.meaning && word.example && fs.statSync(word.file).size > 0, 'Incomplete source entry: ' + word.id);
    entriesById.set(word.id, word);
  }
  const entries = [];
  const recordingsById = new Map();
  function append(id, contrast) {
    const { file, ...word } = entriesById.get(id);
    assert.ok(!recordingsById.has(id), 'Repeated course entry: ' + id);
    recordingsById.set(id, file);
    entries.push({ ...word, cloze: makeCloze(word, lang), contrast, audio: 'res://content/audio/' + id + '.mp3' });
  }
  function stage(name, ids) {
    return { name, sample: ids.slice(0, 3).map(id => entriesById.get(id).word).join(' · '), words: ids };
  }
  let stages;
  if (lang === 'vi') {
    for (const id of viStarterOrder) append(id, viContrasts[id] || '');
    stages = viStarterStages.slice();
  } else {
    stages = groups.map(([name, keys]) => {
      const ids = keys.map(key => lang + '-' + (lang === 'en' ? key.toLowerCase() : String(key).padStart(3, '0')));
      for (const id of ids) append(id, name);
      return stage(name, ids);
    });
    stages.push({ name: '종합 복습', sample: '지금까지 배운 표현 전체', words: [] });
  }
  assert.equal(entries.length, 26, 'The introductory campaign must keep all original word IDs.');
  for (const { name, entries: unit } of units) {
    const ids = unit.map(word => word.id).filter(id => !recordingsById.has(id));
    if (!ids.length) continue;
    for (const id of ids) append(id, name);
    stages.push({ ...stage(name, ids), unlockThrough: entries.length });
  }
  stages.push(reviewStage(entries.length));
  if (lang === 'vi') {
    // Keep the 0.5.0 ending in place: saved wave 346 refers to this 810-word review.
    assert.equal(stages.length, 64);
    assert.equal(entries.length, 810);
    const directory = path.join(__dirname, 'vietnamese-course');
    const units = JSON.parse(fs.readFileSync(path.join(directory, 'units.json'), 'utf8'));
    assert.ok(Array.isArray(units) && units.length > 0, 'Missing Vietnamese expansion units.');
    const headwords = new Set(entries.map(entry => entry.word.normalize('NFC').toLowerCase()));
    for (const { name, level, goal, entries: unit } of units) {
      assert.ok(name && goal && [2, 3].includes(level) && unit.length > 0 && unit.length <= 15, 'Invalid Vietnamese unit: ' + name);
      for (const word of unit) {
        assert.match(word.id, /^vi-ext-[a-z0-9-]+$/u);
        const key = word.word.trim().normalize('NFC').toLowerCase();
        assert.ok(key && !headwords.has(key) && !entriesById.has(word.id), 'Duplicate Vietnamese word or ID: ' + word.id);
        const file = path.join(directory, 'audio', word.id + '.mp3');
        assert.ok(word.meaning && word.example && word.translation && fs.statSync(file).size > 0, 'Incomplete Vietnamese entry: ' + word.id);
        headwords.add(key);
        entriesById.set(word.id, { ...word, file });
        append(word.id, name);
      }
      stages.push({ ...stage(name, unit.map(word => word.id)), level, goal, unlockThrough: entries.length });
    }
    stages.push(reviewStage(entries.length));
  }
  assert.equal(entries.length, entriesById.size, 'Every original word must remain reachable');
  const course = { language: lang, label, locale, voice, speed: lang === 'vi' ? 0.75 : 1, stages, entries };
  return { course, recordingsById };
}

// The derived files are disposable. A change to the source recording or to
// the ffmpeg recipe generates a new cache key. Concurrent exports publish by
// rename so another build never reads an unfinished file.
function slowedVietnamese(file) {
  const args = ['-af', 'atempo=0.75', '-c:a', 'libmp3lame', '-q:a', '5', '-ac', '1', '-ar', '24000', '-map_metadata', '-1'];
  const hash = createHash('sha256').update(JSON.stringify(args)).update(fs.readFileSync(file)).digest('hex');
  const cache = path.join(os.tmpdir(), 'word-defense-vi-audio');
  fs.mkdirSync(cache, { recursive: true });
  const target = path.join(cache, hash + '.mp3');
  if (fs.existsSync(target) && fs.statSync(target).size) return target;
  const tmp = target + '.' + process.pid + '.tmp.mp3';
  try {
    const result = spawnSync('ffmpeg', ['-nostdin', '-hide_banner', '-loglevel', 'error', '-y', '-i', file, ...args, tmp], { encoding: 'utf8' });
    if (result.error) throw result.error;
    assert.equal(result.status, 0, `ffmpeg failed for ${file}: ${result.stderr}`);
    fs.renameSync(tmp, target);
    return target;
  } finally {
    fs.rmSync(tmp, { force: true });
  }
}

function writeLanguageContent(lang, project, check = false) {
  const { course, recordingsById } = getCourse(lang);
  const dir = path.join(project, 'content');
  const audio = path.join(dir, 'audio');
  const json = JSON.stringify(course, null, 2) + '\n';
  if (check) assert.ok(fs.readFileSync(path.join(dir, 'course.json'), 'utf8') === json, 'Regenerate the course manifest.');
  else fs.mkdirSync(audio, { recursive: true });
  if (lang === 'vi') {
    // Three Hanja disambiguate the original day, week and month glosses.
    const subset = fs.readFileSync(path.join(__dirname, 'vietnamese-course', 'gloss-fallback.ttf'));
    const target = path.join(dir, 'gloss-fallback.ttf');
    if (check) assert.ok(fs.readFileSync(target).equals(subset), 'Vietnamese gloss font mismatch.');
    else fs.writeFileSync(target, subset);
  }
  for (const [id, file] of recordingsById) {
    const source = lang === 'vi' ? slowedVietnamese(file) : file;
    const target = path.join(audio, id + '.mp3');
    if (check) assert.ok(fs.readFileSync(source).equals(fs.readFileSync(target)), 'Recording mismatch: ' + id);
    else if (!fs.existsSync(target) || !fs.readFileSync(source).equals(fs.readFileSync(target))) fs.copyFileSync(source, target);
  }
  if (!check) fs.writeFileSync(path.join(dir, 'course.json'), json);
  return course;
}

module.exports = { getCourse, writeLanguageContent };
