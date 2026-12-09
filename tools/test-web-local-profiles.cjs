'use strict';

// Run with node --test tools/test-web-local-profiles.cjs.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const root = path.join(__dirname, '..');
const html = fs.readFileSync(path.join(root, 'WordMiner.html'), 'utf8');
const prefix = 'wordminer.local.profile.v1.';
const marker = 'wordminer.local.migrated.v1.';
const englishKey = 'wordminer.campaign.v1';
const vietnameseKey = 'wordminer.campaign.vi.v1';

class Storage {
  entries = new Map();
  get length() { return this.entries.size; }
  key(i) { return [...this.entries.keys()][i] ?? null; }
  getItem(key) { return this.entries.get(key) ?? null; }
  setItem(key, value) { this.entries.set(key, String(value)); }
  removeItem(key) { this.entries.delete(key); }
}

// Use the actual inline save loader and curricula, with a DOM stub only for startup.
function boot(localStorage = new Storage()) {
  const elements = new Map();
  const makeNode = () => ({
    children: [], dataset: {}, textContent: '', hidden: false,
    append(...children) { this.children.push(...children); },
    replaceChildren(...children) { this.children = children; },
    addEventListener() {}, setAttribute() {},
  });
  const context = vm.createContext({
    DOMException, localStorage, crypto: require('node:crypto').webcrypto, console,
    setTimeout() { return 1; }, clearTimeout() {},
    document: {
      createElement: makeNode,
      addEventListener() {},
      getElementById(id) {
        if (!elements.has(id)) elements.set(id, makeNode());
        return elements.get(id);
      },
    },
    Audio: class Audio {
      pause() {}
      play() { return Promise.resolve(); }
    },
    addEventListener() {},
  });
  context.window = context;
  for (const match of html.matchAll(/<script(?: src="([^"]+)"[^>]*)?>([\s\S]*?)<\/script>/g)) {
    const [,, inline] = match;
    const source = match[1]?.split('?')[0];
    if (source?.startsWith('https://')) continue;
    vm.runInContext(source ? fs.readFileSync(path.join(root, source), 'utf8') : inline, context,
      { filename: source || 'WordMiner.html' });
  }
  return {
    storage: localStorage,
    run: source => vm.runInContext(source, context),
    json: source => JSON.parse(vm.runInContext('JSON.stringify(' + source + ')', context)),
  };
}

test('Vietnamese pronunciation and examples use 0.75x without leaking into other courses', () => {
  const app = boot();
  app.run(`course = courses.vi; let ended = 0;
    speakWord(course.words[0], result => { if (result === 'ended') ended++; });`);
  const rate = '[pronunciationAudio.defaultPlaybackRate, pronunciationAudio.playbackRate, pronunciationAudio.preservesPitch]';
  assert.deepEqual(app.json(rate), [0.75, 0.75, true]);
  assert.equal(app.run('ended'), 0);
  app.run('pronunciationAudio.onended()');
  assert.equal(app.run('ended'), 1);
  app.run('speakExample(course.words[0])');
  assert.deepEqual(app.json(rate), [0.75, 0.75, true]);
  for (const id of ['en', 'ja', 'zh']) {
    app.run(`course = courses.${id}; speakWord(course.words[0]); speakExample(course.words[0]);`);
    assert.deepEqual(app.json(rate), [1, 1, true]);
  }
});

test('quiz headers identify the ore during normal, review, and bonus mining', () => {
  const app = boot();
  assert.deepEqual(app.json(`[
    miningQuizTitle({ore: 'C', kind: 'base', studyLevel: 1}),
    miningQuizTitle({ore: 'I', kind: 'base', reviewOnly: true, studyLevel: 16}),
    miningQuizTitle({ore: 'G', kind: 'bonus', reviewOnly: true, studyLevel: 42})
  ]`), ['구리 광맥 채광 / 레벨 1', '철 광맥 복습 채광 / 레벨 16', '금 광맥 추가 채광']);
  assert.ok(app.run(`Object.keys(ORE_TYPES).every(ore => miningQuizTitle({ore, kind:'bonus'}).startsWith(ORE_TYPES[ore].name + ' '))`));
});

test('ore-specific question counts respect the actual word pool and prioritize needed learning', () => {
  const app = boot();
  assert.deepEqual(app.json(`(() => {
    const base = {words: courses.vi.words, level: 2, questionCount: 7};
    const skillCheck = makePlan({...base, questionCount: 3, learningHits: {}, veinsRemaining: 1});
    const reviewOnly = makePlan({...base, questionCount: 5, reviewOnly: true});
    return [
      makePlan({...base, level: 1, reviewOnly: true}).length,
      new Set(makePlan(base)).size,
      skillCheck.every(id => courses.vi.wordsById.get(id).level === 2),
      reviewOnly.filter(id => courses.vi.wordsById.get(id).level === 1).length,
      new Set(reviewOnly).size,
      makePlan({words: courses.vi.words, level: 2, hardness: 1}).length,
    ];
  })()`), [3, 6, true, 3, 5, 4]);
  for (const [ore, expected] of Object.entries({C: [3], I: [4], A: [4, 5], G: [5], X: [5, 6], U: [6], E: [6, 7], D: [7]})) {
    assert.deepEqual(app.json(`[...new Set(Array.from({length: 60}, (_, i) =>
      miningQuestionCount('${ore}', 4, i)))].sort((a,b) => a-b)`), expected);
  }
});

test('mixed copper and iron veins vary in challenge and sale value without changing XP or retry length', () => {
  const app = boot();
  const key = app.run(`localProfiles.create('vi').id`);
  const start = instance => instance.run(`
    activeProfile = localProfiles.open(${JSON.stringify(key)});
    course = courses.vi;
    state = activeProfile.progress;
    selectVillage(state.village);
    questionFor = word => ({id: word.id, mode: 'meaning', correct: word.gloss,
      options: [word.gloss, '__mistake__'], deadline: Date.now() + 20000});
    commit = renderQuiz = renderBonusOffer = returnToMine = playFeedback = showMiningFeedback = () => {};
    const solve = () => {
      while (state.quiz?.phase === 'question') answer(state.quiz.question.correct, state.quiz.question);
    };
  `);
  start(app);
  app.run(`const mixedIndex = course.pacedVillages.flatMap(v => v.mines)
      .findIndex(mine => mine.map.join('').includes('C') && mine.map.join('').includes('I'));
    state.village = Math.floor(mixedIndex / MINES_PER_VILLAGE) + 1;
    state.level = mixedIndex % MINES_PER_VILLAGE + 1;
    selectVillage(state.village);
    Object.assign(state, stageFields(state.level));
    state.earnedLevel = mixedIndex * LEVELS_PER_MINE;
    state.tool = 2;
    mineTile(state.map.indexOf('C'), 'C');`);
  assert.equal(app.run('target()'), 3);
  app.run('solve(); chooseBonus(state.quiz, false)');
  const level = app.run('playerLevel(state.earnedLevel)');
  assert.equal(app.run(`experienceProgress(${level}).xp`), 1);
  assert.equal(app.run('saleValue()'), 4);
  const ironTile = app.run("state.map.indexOf('I')");
  app.run(`mineTile(${ironTile}, 'I')`);
  assert.equal(app.run('target()'), 4);
  const plan = app.json('state.quiz.plan');
  app.run(`answer('__mistake__', state.quiz.question);
    activeProfile = localProfiles.save(activeProfile, state);`);
  assert.equal(app.run(`experienceProgress(${level}).xp`), 1);
  const reloaded = boot(app.storage);
  start(reloaded);
  reloaded.run(`mineTile(${ironTile}, 'I')`);
  assert.deepEqual(reloaded.json('state.quiz.plan'), plan);
  assert.equal(reloaded.run('target()'), 4);
  reloaded.run('solve()');
  assert.equal(reloaded.run(`experienceProgress(${level}).xp`), 2);
  assert.equal(reloaded.run('saleValue()'), 10);
  reloaded.run('chooseBonus(state.quiz, true)');
  assert.equal(reloaded.run('target()'), 4);
  reloaded.run('solve()');
  assert.equal(reloaded.run(`experienceProgress(${level}).xp`), 2);
  assert.equal(reloaded.run('saleValue()'), 16);
});

test('local startup renders the menu without creating a save or starting the game', () => {
  const app = boot();
  assert.deepEqual(app.json('[activeProfile, state, Boolean(mineGame), $(\'gameScreen\').hidden, $(\'startScreen\').hidden]'),
    [null, null, false, true, false]);
  assert.deepEqual(app.json('localProfiles.list().profiles'), []);
  assert.equal(app.run('localProfiles.effectsEnabled()'), true);
  assert.deepEqual(app.json('[courses.ja.words.length, courses.zh.words.length]'), [1005, 1005]);
});

test('migration retains per-language maps, quiz, XP and journal while leaving legacy bytes untouched', () => {
  const seed = boot();
  const storage = new Storage();
  const en = seed.json(`(() => {
    const entry = fresh(courses.en);
    delete entry.legacyMineCount;
    Object.assign(entry, stageFields(1, courses.en.villages[0].mines));
    const word = courses.en.words[0].id;
    entry.earnedLevel = 4;
    entry.coins = 37;
    entry.bag.c = 2;
    entry.wordStats[word] = {attempted: 5, correct: 4};
    entry.reviewCheckpoints[word] = firstCheckpoint(1);
    entry.learningHits[word] = 3;
    for (let i = 0; i < 17; i++) entry.map[entry.map.findIndex(isOre)] = '.';
    return entry;
  })()`);
  const vi = seed.json(`(() => {
    const entry = fresh(courses.vi);
    delete entry.legacyMineCount;
    Object.assign(entry, stageFields(1, courses.vi.villages[0].mines));
    const word = courses.vi.words[6];
    entry.earnedLevel = 2;
    entry.coins = 19;
    entry.modeStats[word.id] = {meaning: {attempted: 2, correct: 2}};
    for (let i = 0; i < 8; i++) entry.map[entry.map.findIndex(isOre)] = '.';
    const tile = entry.map.findIndex(isOre);
    entry.view = 'mine';
    entry.quiz = {ore: entry.map[tile], tile, kind: 'base', phase: 'question', score: 0,
      streak: 0, studyLevel: 3, plan: [word.id], question: {id: word.id,
        mode: 'meaning', prompt: 'Prompt', correct: word.gloss, options: [word.gloss],
        deadline: null, pausedRemaining: 5000}};
    return entry;
  })()`);
  storage.setItem(englishKey, JSON.stringify(en, null, 2));
  storage.setItem(vietnameseKey, JSON.stringify(vi, null, 2));
  storage.setItem('wordminer.course.v1', 'vi');
  const app = boot(storage);
  assert.deepEqual(app.json('localProfiles.list().profiles.map(p => [p.id, p.name, profileLevel(p)])'),
    [['legacy-vi', '베트남어 1', 3], ['legacy-en', '영어 1', 5]]);
  assert.deepEqual(app.json('localProfiles.list().profiles.map(p => p.progress)'),
    [{...vi, legacyMineCount: 1}, {...en, legacyMineCount: 1}]);
  app.run('localProfiles.initialize()');
  assert.equal(app.run('localProfiles.list().profiles.length'), 2);
  assert.equal(storage.getItem(englishKey), JSON.stringify(en, null, 2));
  assert.equal(storage.getItem(vietnameseKey), JSON.stringify(vi, null, 2));
  assert.equal(storage.getItem(marker + 'en'), '1');
  assert.equal(storage.getItem(marker + 'vi'), '1');
});

test('new same-language saves stay independent, honor recency and validate names', () => {
  const app = boot();
  const keys = app.json(`[
    localProfiles.create('en').id,
    localProfiles.create('en').id,
  ]`);
  const [one, two] = keys;
  assert.throws(() => app.run("localProfiles.create('invalid')"), /언어/);
  assert.throws(() => app.run("localProfiles.create('en', 'x'.repeat(25))"), /24자/);
  assert.throws(() => app.run("localProfiles.create('vi', '영어 1')"), /이미 사용/);
  assert.deepEqual(app.json('localProfiles.list().profiles.map(p => [p.name, p.courseId])'),
    [['영어 2', 'en'], ['영어 1', 'en']]);
  app.run(`{
    const entry = localProfiles.open(${JSON.stringify(one)});
    localProfiles.save(entry, {...entry.progress, earnedLevel: 4, coins: 30, wordStats: {the: {attempted: 1, correct: 1}}});
  }`);
  assert.equal(app.run('localProfiles.list().profiles[0].id'), one);
  assert.equal(JSON.parse(app.storage.getItem(prefix + one)).progress.coins, 30);
  assert.equal(JSON.parse(app.storage.getItem(prefix + two)).progress.coins, 0);
  const restarted = boot(app.storage);
  assert.deepEqual(restarted.json('localProfiles.list().profiles.map(p => [p.name, profileLevel(p)])'),
    [['영어 1', 5], ['영어 2', 1]]);
});

test('the pre-expansion English layout remains loadable without altering its legacy key', () => {
  const storage = new Storage();
  const old = boot().json(`(() => {
    const saved = fresh(courses.en);
    delete saved.legacyMineCount;
    saved.layoutVersion = 3;
    saved.map = [...courses.en.villages[0].mines[0].previousMap.join('')];
    saved.home = saved.pos = saved.map.indexOf('S');
    saved.position.y -= courses.en.layouts[0].passageTop - 20;
    saved.coins = 11;
    return saved;
  })()`);
  const raw = JSON.stringify(old);
  storage.setItem(englishKey, raw);
  const app = boot(storage);
  assert.deepEqual(app.json('localProfiles.list().profiles.map(p => [p.id, p.progress.layoutVersion, p.progress.coins, p.progress.legacyMineCount])'),
    [['legacy-en', 4, 11, 1]]);
  assert.equal(storage.getItem(englishKey), raw);
});

test('reset is selected-save-only, preserves identity, and cannot reimport old data', () => {
  const app = boot();
  app.storage.setItem(englishKey, JSON.stringify(app.json('({...fresh(courses.en), earnedLevel: 6})')));
  app.storage.removeItem(marker + 'en');
  app.run('localProfiles.initialize()');
  const other = app.run("localProfiles.create('en', '학습용').id");
  const oldRaw = app.storage.getItem(englishKey);
  const otherRaw = app.storage.getItem(prefix + other);
  app.run(`const openOld = localProfiles.open('legacy-en');
    localProfiles.reset(openOld);`);
  assert.throws(() => app.run('localProfiles.save(openOld, openOld.progress)'), /다른 탭/);
  const reset = JSON.parse(app.storage.getItem(prefix + 'legacy-en'));
  assert.deepEqual([reset.name, reset.courseId, reset.progress.earnedLevel, reset.progress.wordStats,
    reset.progress.legacyMineCount], ['영어 1', 'en', 0, {}, 0]);
  assert.equal(app.storage.getItem(englishKey), oldRaw);
  assert.equal(app.storage.getItem(prefix + other), otherRaw);
  assert.equal(boot(app.storage).run('localProfiles.list().profiles.length'), 2);
  app.storage.removeItem(prefix + 'legacy-en');
  assert.equal(boot(app.storage).run('localProfiles.list().profiles.length'), 1);
});

test('invalid and partially initialized storage is never overwritten implicitly', () => {
  const storage = new Storage();
  storage.setItem(englishKey, '{broken');
  storage.setItem(vietnameseKey, '{"layoutVersion":4,"earnedLevel":9000}');
  storage.setItem(prefix + 'damaged', '{also broken');
  const app = boot(storage);
  assert.deepEqual(app.json('localProfiles.list()'), { profiles: [], damaged: 1 });
  assert.equal(storage.getItem(englishKey), '{broken');
  assert.equal(storage.getItem(vietnameseKey), '{"layoutVersion":4,"earnedLevel":9000}');
  assert.equal(storage.getItem(prefix + 'damaged'), '{also broken');

  const good = app.run("localProfiles.create('en').id");
  const brokenProgress = { ...JSON.parse(storage.getItem(prefix + good)), progress: { earnedLevel: 4 } };
  const raw = JSON.stringify(brokenProgress);
  storage.setItem(prefix + good, raw);
  assert.throws(() => app.run('localProfiles.open(' + JSON.stringify(good) + ')'), /원래 기록/);
  assert.equal(storage.getItem(prefix + good), raw);

  storage.setItem(englishKey, JSON.stringify(app.json('fresh(courses.en)')));
  storage.setItem(prefix + 'legacy-en', '{previous partial import');
  storage.removeItem(marker + 'en');
  boot(storage);
  assert.equal(storage.getItem(prefix + 'legacy-en'), '{previous partial import');
  assert.equal(storage.getItem(marker + 'en'), '1');
});

test('effects settings persist across reloads independently from progress', () => {
  const app = boot();
  const key = app.run("localProfiles.create('ja').id");
  const before = app.storage.getItem(prefix + key);
  app.run('localProfiles.setEffectsEnabled(false)');
  assert.equal(boot(app.storage).run('effectsEnabled'), false);
  assert.equal(app.storage.getItem(prefix + key), before);
  app.run('localProfiles.setEffectsEnabled(true)');
  assert.equal(boot(app.storage).run('effectsEnabled'), true);
});

test('new profiles use paced maps in every language, including a capped English endgame', () => {
  const app = boot();
  for (const id of ['en', 'vi', 'ja', 'zh']) {
    app.run(`course = courses.${id}; state = fresh(course); selectVillage(1)`);
    assert.equal(app.run('state.legacyMineCount'), 0);
    assert.equal(app.run('remainingOres(state.map)'), 21);
    assert.deepEqual(app.json('experienceProgress(1)'), {xp: 0, xpTarget: 4});
    assert.deepEqual(app.json('experienceProgress(5)'), {xp: 0, xpTarget: 5});
    assert.deepEqual(app.json('experienceProgress(6)'), {xp: 0, xpTarget: 5});
  }
  app.run('course = courses.en; state = fresh(course); selectVillage(1)');
  assert.deepEqual(app.json('experienceProgress(1000)'), {xp: 0, xpTarget: 14});
});

test('existing XP, map, position and quiz survive; the next unvisited mine uses the paced curve', () => {
  const app = boot();
  const key = app.run("localProfiles.create('vi').id");
  app.run(`{
    const old = localProfiles.open(${JSON.stringify(key)});
    course = courses.vi;
    const entry = old.progress;
    delete entry.legacyMineCount;
    Object.assign(entry, stageFields(1, course.villages[0].mines));
    entry.earnedLevel = 4;
    for (let i = 0; i < 19; i++) entry.map[entry.map.findIndex(isOre)] = '.';
    const tile = entry.map.findIndex(isOre);
    const word = course.words[12];
    entry.quiz = {ore: entry.map[tile], tile, kind: 'base', phase: 'question', score: 0,
      streak: 0, studyLevel: 5, plan: [word.id], question: {id: word.id,
        mode: 'meaning', prompt: 'Prompt', correct: word.gloss, options: [word.gloss],
        deadline: null, pausedRemaining: 5000}};
    localProfiles.save(old, entry);
  }`);
  const before = JSON.parse(app.storage.getItem(prefix + key)).progress;
  const resumed = boot(app.storage);
  resumed.run(`activeProfile = localProfiles.open(${JSON.stringify(key)});
    course = courses.vi; state = activeProfile.progress; selectVillage(state.village);`);
  assert.equal(resumed.run('state.legacyMineCount'), 1);
  assert.deepEqual(resumed.json('[state.map, state.position, state.quiz]'), [before.map, before.position, before.quiz]);
  assert.deepEqual(resumed.json('experienceProgress(5)'), {xp: 3, xpTarget: 4});
  resumed.run(`let awarded = '';
    playFeedback = () => {};
    celebrateMining = () => {};
    finishMiningResult = (_, message) => { awarded = message; };
    answer(state.quiz.question.correct, state.quiz.question);`);
  assert.equal(resumed.run('state.earnedLevel'), 5);
  assert.equal(resumed.run('awarded'), '레벨 6로 올랐어요!');
  assert.deepEqual(resumed.json('experienceProgress(6)'), {xp: 0, xpTarget: 5});
  resumed.run(`state.quiz = null;
    storeMine();
    activateMine(2);
    activeProfile = localProfiles.save(activeProfile, state);`);
  assert.equal(resumed.run('remainingOres(state.map)'), 25);
  assert.equal(resumed.run('normalizeProgress(activeProfile.progress, course).legacyMineCount'), 1);
  resumed.run('storeMine(); activateMine(1)');
  assert.equal(resumed.run('remainingOres(state.map)'), 0);
  assert.deepEqual(resumed.json('cfg().veinTargets'), [4, 4, 4, 4, 4]);
});
