#!/usr/bin/env node
// Run after tools/english.cjs. Use exactly the pictures and entries selected for the game.
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const root = path.resolve(__dirname,'..');
const project = path.join(root,'build/english/project');
const read = file => fs.readFileSync(path.join(project,file),'utf8');
const course = JSON.parse(read('content/course.json'));
const byId = new Map(course.entries.map(entry => [entry.id,entry]));
const stageList = read('game/lesson.gd').match(/const STAGES := (\[[\s\S]*?\n\])/)[1];
const stages = JSON.parse(stageList.replace(/,\s*\]$/,']'));
const seen = new Set();
const html = text => text.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
const num = n => String(n).padStart(2,'0');
assert.equal(course.language,'en');
assert.equal(stages.length,30);
assert.equal(byId.size,150);
const sections = stages.map(([title,ids],index) => {
  assert.equal(ids.length,5);
  const cards = ids.map((slot,i) => {
    const id = 'en-'+String(slot).padStart(3,'0');
    const {word,meaning,reading,image} = byId.get(id);
    assert(!seen.has(id) && word && meaning && reading, id);
    seen.add(id);
    const mime = image.endsWith('.png') ? 'image/png' : 'image/svg+xml';
    const content = fs.readFileSync(path.join(project,image.slice('res://'.length))).toString('base64');
    return `<button type="button" class="card" data-id="${id}" data-reading="${html(reading)}" aria-label="${index+1}단계 ${i+1}번 ${html(word)} ${html(meaning)} 확대">
      <img width="256" height="256" alt="${html(meaning)}" src="data:${mime};base64,${content}">
      <b lang="en">${html(word)}</b><span>${html(meaning)}</span></button>`;
  });
  return `<section id="stage-${index+1}"><h2><i>${num(index+1)}</i>${html(title)}</h2><div class="grid">${cards.join('\n')}</div></section>`;
});
const options = stages.map(([title],i)=>`<option value="${i+1}">${num(i+1)} · ${html(title)}</option>`);
const sheets = [];
for(let i=0;i<30;i+=5) {
  sheets.push(`<article><header><strong>워드버블 <em>영어</em></strong><span>${num(i+1)} – ${num(i+5)}단계</span></header>${sections.slice(i,i+5).join('\n')}</article>`);
}
const template = fs.readFileSync(path.join(__dirname,'english-gallery.html'),'utf8');
const output = template.replace('<!--OPTIONS-->',options.join('')).replace('<!--STAGES-->',sheets.join('\n'));
fs.writeFileSync(path.join(root,'docs/english/word-pairs.html'),output);
console.log('Word Bubble English gallery:',seen.size,'cards');
