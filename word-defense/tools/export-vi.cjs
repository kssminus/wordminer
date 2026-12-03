const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const repository = path.resolve(__dirname, '..', '..');
const out = path.resolve(__dirname, '..', 'content');
const rootAudio = 'assets/audio/pronunciation';
const speed = 0.75;
const check = process.argv.includes('--check');

// Start with short, common expressions. Later upgrades introduce function words,
// numbers, longer expressions, and the next few everyday conversation topics.
const orderedIds = [
  'xin-chao', 'cam-on', 'xin-loi', 'an', 'uong', 'nuoc', 'ban', 'toi',
  'co', 'khong', 'muon', 'la', 'mot', 'hai', 'bao-nhieu', 'tam-biet',
  'ten', 'gia-dinh', 'me', 'bo', 'rat', 'day', 'do', 'kia', 'khoe', 'chung-toi',
];
const contrasts = {
  'xin-chao': 'greetings', 'tam-biet': 'greetings',
  'toi': 'speaker', 'chung-toi': 'speaker',
  'mot': 'numbers', 'hai': 'numbers',
  'day': 'demonstratives', 'do': 'demonstratives', 'kia': 'demonstratives',
};
const adaptedMeaning = { khong: '안 ~하다' };

function sourceData() {
  const window = {};
  const context = vm.createContext({ window });
  for (const file of [
    'data/vietnamese-curriculum.js',
    'data/vietnamese-units-02-07.js',
    rootAudio + '/vietnamese-manifest.js',
  ]) {
    vm.runInContext(fs.readFileSync(path.join(repository, file), 'utf8'), context, { filename: file });
  }
  return window;
}

function text(value) {
  assert.equal(typeof value, 'string');
  const normalized = value.trim().normalize('NFC');
  assert.ok(normalized);
  return normalized;
}

function exactCloze(sentence, word, id) {
  const escaped = Array.from(word).map(char => '\\^$.*+?()[]{}|'.includes(char) ? '\\' + char : char).join('');
  const regex = new RegExp('(^|[^\\p{L}\\p{M}\\p{N}])(' + escaped + ')(?=$|[^\\p{L}\\p{M}\\p{N}])', 'giu');
  const matches = Array.from(sentence.matchAll(regex));
  assert.equal(matches.length, 1, 'Expected one exact cloze target in ' + id);
  const [match] = matches;
  const start = match.index + match[1].length;
  return sentence.slice(0, start) + '_____' + sentence.slice(start + match[2].length);
}

const src = sourceData();
const allWords = new Map([
  ...src.wordMinerVietnameseCurriculum.entries,
  ...src.wordMinerVietnameseUnits02To07.flatMap(unit => unit.entries),
].map(entry => [entry.id, entry]));
const { voice, words: voicedIds } = src.wordMinerVietnamesePronunciation;
const voiced = new Set(voicedIds);

const entries = orderedIds.map(id => {
  const source = allWords.get(id);
  assert.ok(source && voiced.has(id), 'Missing source word or recorded pronunciation for ' + id);
  const word = text(source.word);
  const meaning = text(adaptedMeaning[id] ?? source.gloss);
  const example = text(source.study);
  const translation = text(source.translation);
  const original = path.join(repository, rootAudio, voice, id + '.mp3');
  assert.ok(fs.statSync(original).size > 0, 'Missing audio input for ' + id);
  return {
    id, word, meaning, example, translation, cloze: exactCloze(example, word, id),
    contrast: contrasts[id] ?? '',
    audio: 'res://content/audio/' + id + '.mp3',
  };
});
for (const field of ['id', 'word', 'meaning']) {
  assert.equal(new Set(entries.map(entry => entry[field])).size, entries.length, 'Repeated ' + field);
}
const serialized = JSON.stringify({ locale: 'vi-VN', voice, speed, entries }, null, 2) + '\n';
const manifest = path.join(out, 'vi_words.json');

if (check) {
  assert.equal(fs.readFileSync(manifest, 'utf8'), serialized, 'Regenerate the vocabulary manifest.');
  for (const { id } of entries) {
    assert.ok(fs.statSync(path.join(out, 'audio', id + '.mp3')).size > 0, 'Missing exported audio for ' + id);
  }
  console.log('Verified', entries.length, 'Vietnamese words, exact blanks and audio files.');
} else {
  fs.mkdirSync(path.join(out, 'audio'), { recursive: true });
  for (const { id } of entries) {
    const from = path.join(repository, rootAudio, voice, id + '.mp3');
    const into = path.join(out, 'audio', id + '.mp3');
    const temp = path.join(out, 'audio', id + '.tmp.mp3');
    try {
      const run = spawnSync('ffmpeg', [
        '-nostdin', '-hide_banner', '-loglevel', 'error', '-y', '-i', from,
        '-af', 'atempo=' + speed, '-c:a', 'libmp3lame', '-q:a', '5', '-ac', '1',
        '-ar', '24000', '-map_metadata', '-1', temp,
      ], { encoding: 'utf8' });
      if (run.error) throw run.error;
      if (run.status !== 0) throw new Error('ffmpeg failed for ' + id + ': ' + run.stderr);
      fs.renameSync(temp, into);
    } finally {
      fs.rmSync(temp, { force: true });
    }
  }
  fs.writeFileSync(manifest, serialized);
  console.log('Exported', entries.length, 'existing', voice, 'recordings at', speed, 'speed.');
}
