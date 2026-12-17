#!/usr/bin/env node
// Run after tools/japanese.cjs. Embed the game's actual artwork and voice so
// the single HTML file can travel to a classroom without a server or network.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const project = path.join(root, 'build/japanese/project');
const {language, stages, entries} = JSON.parse(fs.readFileSync(path.join(project, 'content/course.json'), 'utf8'));
assert.equal(language, 'ja');
assert.equal(stages.length, 30);
assert.equal(entries.length, 150);
assert.equal(new Set(entries.map(row => row.id)).size, entries.length);

const escape = s => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
const number = i => String(i + 1).padStart(2, '0');
function embed(file) {
  assert(file.startsWith('res://') && !file.includes('..'), file);
  const type = {'.svg': 'image/svg+xml', '.png': 'image/png', '.mp3': 'audio/mpeg'}[path.extname(file)];
  const bytes = fs.readFileSync(path.join(project, file.slice(6)));
  assert(type && bytes.length, file);
  return `data:${type};base64,${bytes.toString('base64')}`;
}
function card({id, word, kanji, meaning, reading, tip, image, audio}) {
  assert(word && kanji && meaning && reading && tip, id);
  // Leave an empty line when kana is already the usual written form.
  return `<button class="card" aria-haspopup="dialog" id="${escape(id)}" data-parts="${escape(reading)}" data-tip="${escape(tip)}" data-voice="${embed(audio)}">
    <img alt="" width="256" height="256" src="${embed(image)}">
    <strong lang="ja">${escape(word)}</strong>
    <span lang="ja">${kanji === word ? '' : escape(kanji)}</span>
    <b>${escape(meaning)}</b></button>`;
}
const options = stages.map((title, i) => `<option value="${i+1}">${number(i)} · ${escape(title)}</option>`);
const sections = stages.map((title, i) => `<section data-stage="${i+1}">
  <h2><span>${number(i)}</span> ${escape(title)}</h2>
  <div class="grid">${entries.slice(i*5, i*5+5).map(card).join('\n')}</div>
</section>`);

const page = String.raw`<!doctype html>
<html lang="ko">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>워드버블 일본어 그림 단어장</title>
<style>
*{box-sizing:border-box}
:root{color-scheme:light;--ink:#272f58;--soft:#596385;--pink:#b42d59;--blue:#335ac1;--edge:#dce1f1}
body{margin:0;font:16px/1.45 system-ui,"Apple SD Gothic Neo","Malgun Gothic",sans-serif;color:var(--ink);background:linear-gradient(#ffe8ee,#f1f5ff 30rem) fixed;word-break:keep-all}
[lang=ja]{font-family:"Hiragino Sans","Yu Gothic","Noto Sans JP",sans-serif;overflow-wrap:anywhere}
[hidden]{display:none!important}
button,input,select{font:inherit;color:inherit;background:#fff;border:1px solid var(--edge);border-radius:14px;padding:0 16px;min-height:46px;font-weight:600}
button,select{cursor:pointer}
button:disabled{opacity:.4;cursor:default}
button:enabled:hover{border-color:var(--blue)}
:focus-visible{outline:3px solid var(--blue);outline-offset:2px}
header,main,nav>div{width:min(1080px,100% - 32px);margin:auto}
header{display:flex;align-items:center;gap:16px;padding:28px 0 12px}
header svg{width:72px;flex:none}
h1,h2,p{margin:0}
h1{font-size:clamp(20px,3vw,32px);letter-spacing:-.045em}
em{font-style:normal;color:var(--pink)}
header p{margin-top:4px;color:var(--soft);font-size:15px}
nav{position:sticky;z-index:1;top:0;background:#fff1f6ed;backdrop-filter:blur(10px);border-bottom:1px solid #e6dce7}
nav>div,footer,dialog header,.actions{display:flex;gap:10px;align-items:center;justify-content:space-between}
nav>div{padding:12px 0}
input{flex:1;min-width:0}
output{min-width:7em;text-align:right;font-weight:700;color:var(--pink)}
main{padding-bottom:50px}
section{margin-top:26px;break-inside:avoid}
h2{display:flex;align-items:center;gap:10px;font-size:21px;letter-spacing:-.025em;margin-bottom:10px}
h2 span{background:var(--pink);color:white;font-size:16px;border-radius:13px;padding:3px 12px;font-variant-numeric:tabular-nums}
section:nth-child(3n+2) h2 span{background:#11786d}
section:nth-child(3n) h2 span{background:var(--blue)}
.grid{display:grid;grid-template-columns:repeat(5,minmax(0,1fr));gap:12px}
.card{display:flex;flex-direction:column;align-items:center;gap:2px;border-radius:22px;padding:10px 5px 14px;box-shadow:0 3px 0 #dfe4f3}
.card img{width:74%;max-width:140px;aspect-ratio:1;height:auto;object-fit:contain;margin-bottom:6px}
.card strong{font-size:clamp(17px,2vw,23px);line-height:1.35;font-weight:700}
.card span{color:var(--blue);font-size:16px;min-height:1.45em}
.card b{font-size:18px;color:var(--soft);font-weight:600}
#empty{text-align:center;margin-top:60px}
body:has(dialog[open]){overflow:hidden}
dialog{color:inherit;border:0;border-radius:26px;width:min(740px,95vw);padding:20px;box-shadow:0 16px 64px #14245030}
dialog::backdrop{background:#141944b8}
dialog header{padding:0;width:100%;font-weight:700;color:var(--pink)}
#close{color:var(--ink)}
.detail{display:grid;grid-template-columns:40% 1fr;align-items:center;gap:14px;text-align:center;padding:16px 0}
#big{width:100%;height:auto;max-height:48vh;object-fit:contain;background:#f6f8ff;border-radius:22px}
#word{display:block;font-size:clamp(26px,4.5vw,38px);line-height:1.25}
#kanji{font-size:23px;color:var(--blue)}
#meaning{font-size:21px;font-weight:700;color:var(--soft)}
#parts{font-size:22px;color:var(--pink);margin:16px 0 6px;font-weight:650}
#tip{max-width:23em;margin:auto}
.actions{margin:20px 0 0;justify-content:center}
.actions button{color:var(--blue);background:#ecf0ff;border-color:transparent}
#play{background:var(--blue);color:white}
.actions button.playing{box-shadow:0 0 0 3px #a2befb}
#error{margin-top:12px;color:var(--pink)}
footer{border-top:1px solid var(--edge);padding-top:14px;color:var(--soft);font-weight:650}
@media(max-width:840px){
 .grid{grid-template-columns:repeat(3,minmax(0,1fr));gap:9px}
 header{padding:16px 0;gap:8px}header p{font-size:13px}header svg{width:46px}
 nav>div{flex-wrap:wrap;gap:6px}
 input{flex:1 0 100%}select{min-width:0;flex:1}
 nav button,select,output{font-size:14px}button,input,select{padding:0 10px}
}
@media(max-width:580px){
 .grid{grid-template-columns:repeat(2,minmax(0,1fr))}
 .card{border-radius:16px}.card img{max-width:110px}.card b{font-size:16px}
 dialog{padding:14px}.detail{grid-template-columns:100%;gap:8px;padding:8px 0 14px}
 #big{width:min(46vw,23vh);margin:auto}
 #parts,.actions{margin-top:10px}#tip{font-size:15px}
}
@media print{
 @page{size:A4 portrait;margin:8mm}
 nav,header,dialog{display:none!important}
 body{background:#fff;print-color-adjust:exact;-webkit-print-color-adjust:exact}
 main{width:100%;padding:0}section{margin-top:3mm}h2{font-size:13pt;margin-bottom:1mm}h2 span{font-size:10pt}
 .grid{grid-template-columns:repeat(5,minmax(0,1fr));gap:2mm}
 .card{padding:1mm;box-shadow:none;gap:0;line-height:1.25}
 .card img{width:21mm;margin:0}.card strong,.card b{font-size:10pt}.card span{font-size:9pt}
}
</style>
</head>
<body>
<header>
<svg viewBox="0 0 80 80" aria-hidden="true">
  <circle cx="35" cy="44" r="31" fill="#ffb8ce" stroke="#dc658f" stroke-width="2.5"/>
  <path d="M14 34 Q19 24 29 23" fill="none" stroke="white" stroke-width="6" stroke-linecap="round"/>
  <g fill="#303465"><ellipse cx="23" cy="45" rx="3" ry="4"/><ellipse cx="47" cy="45" rx="3" ry="4"/></g>
  <path d="M30 52 Q35 59 40 52" stroke="#303465" stroke-width="3" fill="none" stroke-linecap="round"/>
  <circle cx="66" cy="14" r="11" fill="#8ce8dd" stroke="#389e9e" stroke-width="2"/><circle cx="63" cy="10" r="3" fill="#fff"/>
</svg>
<div><h1>워드버블 <em>일본어</em> 그림 단어장</h1>
<p>그림을 누르면 단어를 크게 보고 발음을 들을 수 있어요.</p></div>
</header>
<nav aria-label="단어 찾기"><div>
<input type="search" id="query" autocomplete="off" placeholder="가나, 한자, 한국어 뜻으로 검색" aria-label="가나, 한자, 한국어 뜻으로 검색">
<select id="stage" aria-label="단계 선택"><option value="">전체 단계</option>${options.join('')}</select>
<button id="reset">초기화</button><output id="count" aria-live="polite">150 / 150개</output>
</div></nav>
<main>${sections.join('\n')}
<p id="empty" hidden>찾는 단어가 없어요. 단계나 검색어를 바꿔 보세요.</p></main>
<dialog aria-labelledby="word">
<header><span id="topic"></span><button id="close">닫기</button></header>
<div class="detail">
<img id="big" alt="">
<div aria-live="polite">
<strong id="word" lang="ja"></strong><div id="kanji" lang="ja"></div><div id="meaning"></div>
<div id="parts" lang="ja"></div><p id="tip"></p>
<div class="actions"><button id="play">▶ 듣기</button><button id="slow">천천히 듣기</button></div>
<p id="error" hidden>음성을 재생할 수 없어요. 다시 눌러 보세요.</p>
</div></div>
<footer><button id="prev">← 이전</button><span id="position"></span><button id="next">다음 →</button></footer>
</dialog>
<script>
const $ = id => document.getElementById(id);
const cards = [...document.querySelectorAll('.card')];
const sections = document.querySelectorAll('section');
const dialog = document.querySelector('dialog');
const audio = new Audio();
let visible = cards, current = 0;

// Let beginners search across both scripts and ignore the reading separators.
function normalize(text) {
  return text.normalize('NFKC').replace(/[\s·]/g, '').replace(/[ァ-ヶ]/g, c => String.fromCharCode(c.charCodeAt(0)-96));
}
const terms = cards.map(card => [...card.querySelectorAll('strong,span,b')].map(field => normalize(field.textContent)));
function filter() {
  const term = normalize($('query').value), stage = $('stage').value;
  visible = cards.filter((card, i) => {
    const match = !stage || stage === card.closest('section').dataset.stage;
    card.hidden = !match || !terms[i].some(field => field.includes(term));
    return !card.hidden;
  });
  for (const section of sections) section.hidden = !section.querySelector('.card:not([hidden])');
  $('count').textContent = visible.length+' / '+cards.length+'개';
  $('empty').hidden = visible.length > 0;
  window.scrollTo(0, 0);
}
function stop() {
  audio.pause();
  $('play').classList.remove('playing');
  $('slow').classList.remove('playing');
  $('error').hidden = true;
}
async function play(slow) {
  stop();
  audio.currentTime = 0;
  audio.preservesPitch = true;
  audio.playbackRate = slow ? 0.72 : 1;
  $(slow ? 'slow' : 'play').classList.add('playing');
  try { await audio.play(); }
  catch (error) {
    if (error.name === 'AbortError') return;
    stop();
    $('error').hidden = false;
  }
}
function view(index) {
  stop();
  current = (index + visible.length) % visible.length;
  const card = visible[current];
  const heading = card.closest('section').querySelector('h2');
  $('topic').textContent = heading.querySelector('span').textContent+'단계 · '+heading.lastChild.textContent.trim();
  $('big').src = card.querySelector('img').src;
  $('word').textContent = card.querySelector('strong').textContent;
  $('kanji').textContent = card.querySelector('span').textContent;
  $('meaning').textContent = card.querySelector('b').textContent;
  $('parts').textContent = card.dataset.parts;
  $('tip').textContent = card.dataset.tip;
  $('position').textContent = (current+1)+' / '+visible.length;
  $('prev').disabled = $('next').disabled = visible.length === 1;
  audio.src = card.dataset.voice;
  if (!dialog.open) dialog.showModal();
}
audio.onended = stop;
$('query').oninput = filter;
$('stage').onchange = filter;
$('reset').onclick = () => { $('query').value = $('stage').value = ''; filter(); };
for (const card of cards) card.onclick = () => view(visible.indexOf(card));
$('play').onclick = () => play(false);
$('slow').onclick = () => play(true);
$('close').onclick = () => dialog.close();
dialog.onclose = stop;
$('prev').onclick = () => view(current-1);
$('next').onclick = () => view(current+1);
dialog.onkeydown = event => {
  if (event.key === 'ArrowLeft') view(current-1);
  if (event.key === 'ArrowRight') view(current+1);
};
filter();
</script>
</body>
</html>
`;
fs.writeFileSync(path.join(root, 'docs/japanese/word-pairs.html'), page);
console.log('Word Bubble Japanese gallery:', entries.length, 'cards');
