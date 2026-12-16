#!/usr/bin/env node
// Run before importing the Godot project. All content comes from this checkout.
const fs = require('node:fs');
const path = require('node:path');
const { getCourse } = require('../../word-defense/tools/language-content.cjs');

const project = path.resolve(__dirname, '..');
const defense = path.resolve(project, '../word-defense');
const fonts = path.join(project, 'content/fonts');
const { course, recordingsById } = getCourse('zh');

// Keep the slot IDs used by existing boards, learned words and review lists.
// Move the original passport to the unused map slot in this edition only.
const slots = new Map([['zh-965', 'zh-258'], ['zh-258', 'zh-965']]);
const slotFor = id => slots.get(id) || id;
const audio = path.join(project, 'content/audio');
fs.mkdirSync(audio, { recursive: true });
for (const entry of course.entries) {
  const source = entry.id;
  const id = slotFor(source);
  let recording = recordingsById.get(source);
  if (id === 'zh-950') {
    Object.assign(entry, {
      word: '气球', meaning: '풍선', reading: 'qì qiú', tones: [4, 2],
      example: '我喜欢红色的气球。', translation: '저는 빨간 풍선을 좋아해요.',
      cloze: '我喜欢红色的_____。',
    });
    recording = path.join(project, 'editions/zh/balloon.mp3');
  }
  entry.id = id;
  entry.audio = 'res://content/audio/' + id + '.mp3';
  const target = path.join(audio, id + '.mp3');
  if (!fs.existsSync(target) || !fs.readFileSync(recording).equals(fs.readFileSync(target))) {
    fs.copyFileSync(recording, target);
  }
}
for (const stage of course.stages) stage.words = stage.words.map(slotFor);
fs.writeFileSync(path.join(project, 'content/course.json'), JSON.stringify(course, null, 2) + '\n');

fs.mkdirSync(fonts, { recursive: true });
for (const [from, to] of [
  ['assets/fonts/NotoSansKR.ttf', 'ko.ttf'],
  ['assets/fonts/OFL.txt', 'ko-OFL.txt'],
  ['tools/course-fonts/zh.ttf', 'zh.ttf'],
  ['tools/course-fonts/zh-OFL.txt', 'zh-OFL.txt'],
]) {
  fs.copyFileSync(path.join(defense, from), path.join(fonts, to));
}
console.log(`Prepared ${course.entries.length} Chinese words and recordings, Korean and Chinese fonts and OFL licenses.`);
