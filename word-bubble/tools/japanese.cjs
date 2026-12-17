#!/usr/bin/env node
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {getCourse} = require('../../word-defense/tools/language-content.cjs');
const stages = require('../editions/ja/course.json');
const kana = require('../editions/ja/kana.json');
const root = path.resolve(__dirname, '..');
const edition = path.join(root, 'editions/ja');
const {course, recordingsById} = getCourse('ja');
const originals = new Map(course.entries.map(e => [e.id, e]));
const sounds = {};
const roman = new Map(kana.flatMap(([h,k,r]) => [[h,r],[k,r]]));
const hira = word => word.replace(/[ァ-ヶ]/g, c => String.fromCharCode(c.charCodeAt(0)-96));

// A small ya/yu/yo shares the previous beat. The pause and vowel
// extension each take one beat and need the context of the whole word.
function readingFor(id, word, slow) {
  const parts = word.match(/.[ゃゅょャュョォ]?/gu);
  const reading = parts.join('·');
  let tip = '';
  let offset = 0;
  const codes = parts.map((part, i) => {
    const start = offset;
    offset += part.length;
    const previous = roman.get(parts[i-1]) || '';
    const vowel = previous.slice(-1);
    let romaji = roman.get(part);
    let guide;
    if (word === 'こんにちは' && part === 'は') {
      romaji = 'wa';
      guide = '인사말 끝의 は는 わ처럼 읽어요.';
    } else if (part === 'っ' || part === 'ッ') {
      guide = `작은 ${part}에서는 한 박자 멈춘 뒤 ${parts[i+1]} 소리를 내요.`;
    } else if (part === 'ー' || (part === 'う' && ['o','u'].includes(vowel))
        || (part === 'い' && ['i','e'].includes(vowel))) {
      guide = `${parts[i-1]}${part}는 ${parts[i-1]}의 모음을 한 박자 더 길게 내요.`;
      romaji = null;
    } else if (part === 'フォ') {
      guide = '두 입술 사이로 바람을 내며 작은 ォ까지 한 박자로 읽어요.';
    } else if (part.length > 1) {
      guide = `작은 ${part[1]}를 앞 글자에 붙여 ${part}를 한 박자로 읽어요.`;
    } else if (part === 'ん' || part === 'ン') {
      guide = `${part}은 코로 울리며 한 박자를 따로 세요.`;
    }
    if (guide && (!tip || !romaji || word === 'こんにちは')) tip = guide;
    assert(romaji || guide, 'Unknown sound ' + part);
    const code = romaji ? part + '-' + romaji : id + '-' + i;
    sounds[code] = {
      guide: guide || `${part} (${romaji}) 소리를 한 박자로 짧게 내요.`,
      example: romaji ? part : word, start: romaji ? 0 : start, length: part.length,
      audio: romaji ? 'res://content/kana/' + romaji + '.mp3' : slow,
    };
    return code;
  });
  return {reading, codes, tip: tip || (parts.length === 1
    ? '한 박자로 짧고 또렷하게 읽어요.'
    : `${reading} 순서로 한 박자씩 고르게 읽어요.`)};
}

function entries() {
  assert.equal(course.voice, 'ja-JP-Chirp3-HD-Aoede');
  assert.equal(stages.length, 30);
  const seen = new Set(), meanings = new Set(), pictures = new Set();
  return stages.flatMap(({title, words}) => {
    assert(title && words.length === 5);
    return words.map(({source: id, word, kanji, meaning, picture}) => {
      const original = originals.get(id);
      assert(original && kanji && meaning && !meaning.includes(','), id);
      assert.match(word, /^[ぁ-ゖァ-ヶー]+$/);
      assert.equal(hira(word), hira(original.reading), id);
      assert(!seen.has(hira(word)) && !meanings.has(meaning) && !pictures.has(picture), id);
      seen.add(hira(word));
      meanings.add(meaning);
      pictures.add(picture);
      const replacement = path.join(edition, 'audio', id + '.mp3');
      const mp3 = fs.existsSync(replacement) ? replacement : recordingsById.get(id);
      const image = 'res://assets/words/' + id + path.extname(picture);
      const slow = 'res://content/slow/' + id + '.mp3';
      const file = path.join(root, picture);
      assert(fs.statSync(mp3).size && fs.statSync(file).size, id);
      return {entry: {id, word, kanji, meaning, image, audio: original.audio, slow,
        ...readingFor(id, word, slow)}, mp3, picture: file};
    });
  });
}

function resources(copy) {
  assert.equal(kana.length, 104);
  assert.equal(roman.size, 208);
  copy(path.join(edition, 'kana.json'), 'content/kana.json');
  const clips = new Set(roman.values());
  assert.equal(clips.size, 101);
  for (const code of clips) {
    const file = 'kana/' + code + '.mp3';
    copy(path.join(edition, file), 'content/' + file);
  }
  return {sounds, stages: stages.map(stage => stage.title)};
}

require('./build-edition.cjs')({
  language: 'ja', name: 'Japanese', label: '일본어', voice: course.voice, locale: 'ja-JP',
  entries, font: 'NotoSansJP.ttf', resources,
});
