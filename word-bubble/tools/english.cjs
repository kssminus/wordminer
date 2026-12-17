#!/usr/bin/env node
// Build an isolated Godot project from the shared game. Do not switch a live
// project in place: the two editions must have separate data, builds and keys.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.resolve(__dirname, '..');
const edition = path.join(root, 'editions/en');
const audio = path.join(root, '../assets/audio/pronunciation');
const profile = {window: {}};
vm.runInNewContext(fs.readFileSync(path.join(audio, 'manifest.js'), 'utf8'), profile);
const {voice, words} = profile.window.wordMinerPronunciation;
const vocabulary = require(path.join(edition, 'course.json'));
const phonics = require(path.join(edition, 'phonics.json'));
const sounds = require(path.join(edition, 'sounds.json'));

function entries() {
  assert.equal(Object.keys(vocabulary).length, 150);
  assert.equal(Object.keys(phonics).length, 150);
  const seen = new Set(), meanings = new Set();
  return Object.entries(vocabulary).map(([key, [word, meaning]]) => {
    const id = 'en-' + key;
    assert.match(key, /^\d{3}$/);
    assert.match(word, /^[A-Za-z]+(?: [A-Za-z]+)*$/);
    const [reading, steps, tip] = phonics[word];
    const codes = steps.split(' ');
    assert.equal(reading.split('·').join(''), word);
    const parts = reading.split(/[· ]/);
    assert(parts.every(Boolean) && parts.length === codes.length, word);
    assert(codes.every(code => sounds[code]) && tip && tip.length <= 42, word);
    assert(meaning && !seen.has(word.toLowerCase()) && !meanings.has(meaning), id);
    seen.add(word.toLowerCase());
    meanings.add(meaning);
    const mp3 = words.includes(word) ? path.join(audio, voice, word + '.mp3')
      : path.join(edition, 'audio', word.replaceAll(' ', '-') + '.mp3');
    const picture = [path.join(edition, 'words', key + '.png'), path.join(edition, 'words', key + '.svg'),
      path.join(root, 'assets/words/zh-' + key + '.svg')].find(file => fs.existsSync(file));
    assert(fs.statSync(mp3).size > 0 && picture, id);
    const image = 'res://assets/words/' + id + path.extname(picture);
    return {entry: {id, word, meaning, reading, codes, tip, image,
      audio: 'res://content/audio/' + id + '.mp3', slow: 'res://content/slow/' + id + '.mp3'}, mp3, picture};
  });
}

function prepareSounds(copy) {
  const result = {};
  for (const [code, [guide, marked]] of Object.entries(sounds)) {
    const example = marked.replace('[', '').replace(']', '');
    const file = 'content/examples/' + code + '.mp3';
    if (example) {
      assert.match(marked, /^[a-z]*\[[a-z]+\][a-z]*$/);
      assert(words.includes(example), example);
      copy(path.join(audio, voice, example + '.mp3'), file);
    } else assert.equal(code, 'silent');
    result[code] = {guide, example, start: marked.indexOf('['),
      length: marked.indexOf(']') - marked.indexOf('[') - 1, audio: example ? 'res://' + file : ''};
  }
  return result;
}

require('./build-edition.cjs')({
  language: 'en', name: 'English', label: '영어', voice, locale: 'en-US', entries, font: 'NotoSans.ttf',
  resources: copy => ({sounds: prepareSounds(copy)}),
});
