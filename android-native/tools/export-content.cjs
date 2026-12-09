const fs = require('node:fs');
const { createHash } = require('node:crypto');
const path = require('node:path');
const vm = require('node:vm');

const project = path.resolve(__dirname, '../..');
const wordsPerLevel = 3;
const levelsPerMine = 5;
const minesPerVillage = 5;
const pronunciationRoot = 'assets/audio/pronunciation';
const vietnameseBatches = ['02-07', '08-13', '14-20', '21-31', '32-42', '43-54'];

const spriteSheets = [
  'mine_tiles_16.png', 'mine_earth_16.png', 'campaign_ores_16.png',
  'campaign_surfaces_16.png', 'campaign_deep_tiles_16.png',
  'miner_walk_24.png', 'miner_pick_24.png',
  'campaign_miner_walk_wear_24.png', 'campaign_miner_pick_wear_24.png',
];
const soundEffects = [
  'mining_hit.wav', 'mining_break.wav', 'ore_pickup.wav',
  'ui_click.wav', 'answer_correct.wav', 'answer_wrong.wav',
  'footstep_stone_01.wav', 'footstep_stone_02.wav', 'footstep_stone_03.wav',
  'footstep_gravel_01.wav', 'footstep_gravel_02.wav', 'footstep_gravel_03.wav',
];

function readSources() {
  const window = {};
  const context = vm.createContext({ window });
  for (const filename of [
    'data/mining-campaign.js', 'data/english-curriculum.js', 'data/korean-glossary.js',
    'data/vietnamese-curriculum.js', 'data/vietnamese-quiz.js',
    ...vietnameseBatches.map(range => `data/vietnamese-units-${range}.js`),
    `${pronunciationRoot}/manifest.js`, `${pronunciationRoot}/vietnamese-manifest.js`,
    `${pronunciationRoot}/examples-manifest.js`,
    'data/ja-curriculum.js', 'data/zh-curriculum.js', `${pronunciationRoot}/east-asian-manifest.js`,
  ]) {
    const source = fs.readFileSync(path.join(project, filename), 'utf8');
    vm.runInContext(source, context, { filename });
  }
  return window;
}

function normalize(value) {
  return value.normalize('NFC').trim().toLowerCase().replace(/\s+/gu, ' ');
}

function validateCourse(course, words, levelCount) {
  if (words.length !== levelCount * wordsPerLevel ||
      new Set(words.map(word => word.id)).size !== words.length) {
    throw new Error(`${course} needs ${wordsPerLevel} unique words per level across ${levelCount} levels.`);
  }
  words.forEach((word, index) => {
    const level = Math.floor(index / wordsPerLevel) + 1;
    if (word.level !== level || !word.text || !word.pos || !word.meaning || !word.example) {
      throw new Error(`${course} word ${word.id} is incomplete or out of order at level ${level}.`);
    }
  });
}

function exportEnglish(data, audio) {
  return data.wordMinerCurriculum.entries
    .map(({ headword, level }) => {
      const glossary = data.wordMinerKoreanGlossary[headword];
      if (!glossary) throw new Error(`Missing Korean glossary entry for ${headword}.`);
      const [pos, meaning, example] = glossary;
      return { id: headword, level, text: headword, pos, meaning, example, audioPath: audio(headword) };
    });
}

function exportVietnamese(data, units, audio) {
  const quiz = data.wordMinerVietnameseQuiz;
  return units.flatMap((unit, mineIndex) => unit.entries.map((entry, index) => {
    const { id, word, pos, gloss, study, translation = '', usage = '', variants = [] } = entry;
    const level = mineIndex * levelsPerMine + Math.floor(index / wordsPerLevel) + 1;
    const situations = unit.situations.filter(situation => situation.wordId === id)
      .map(({ prompt, options, explanation }) => {
        const normalized = options.map(normalize);
        const correct = normalize(word);
        if (normalized.length < 2 || new Set(normalized).size !== normalized.length ||
            !normalized.includes(correct) || variants.some(variant => normalized.includes(normalize(variant)))) {
          throw new Error(`Situation for ${id} needs exactly one canonical answer and distinct distractors.`);
        }
        return { prompt, options, explanation };
      });
    return {
      id, level, text: word, pos, meaning: gloss, example: study, translation, usage, situations, variants,
      soundOptions: quiz.soundChoices(entry),
      toneLabels: quiz.tonePractice(entry).map(({ syllable, tone }) => ({ syllable, name: tone })),
      audioPath: audio(id),
    };
  }));
}

function exportContent(output) {
  const data = readSources();
  const campaign = data.wordMinerCampaign;
  const vietnameseUnits = [
    { topic: '인사와 기초 표현', entries: data.wordMinerVietnameseCurriculum.entries, situations: [] },
    ...vietnameseBatches.flatMap(range => data[`wordMinerVietnameseUnits${range.replace('-', 'To')}`]),
  ];
  const mineCount = campaign.villages.reduce((count, village) => count + village.mines.length, 0);
  if (campaign.villages.some(village => village.mines.length !== minesPerVillage) ||
      vietnameseUnits.length > mineCount ||
      vietnameseUnits.some(unit => unit.entries.length !== wordsPerLevel * levelsPerMine)) {
    throw new Error('Campaign mines and lesson groups are inconsistent.');
  }

  const files = new Map();
  function recordedAudio(manifest) {
    const recorded = new Set(manifest.words);
    return id => {
      if (!recorded.has(id)) throw new Error(`Missing ${manifest.voice} manifest entry for ${id}.`);
      const name = `${manifest.voice}/${id}.mp3`;
      const relative = `audio/${name}`;
      files.set(relative, `${pronunciationRoot}/${name}`);
      return relative;
    };
  }

  const englishAudio = recordedAudio(data.wordMinerPronunciation);
  const vietnameseManifest = data.wordMinerVietnamesePronunciation;
  const vietnameseAudio = recordedAudio(vietnameseManifest);
  const english = exportEnglish(data, englishAudio);
  const vietnamese = exportVietnamese(data, vietnameseUnits, vietnameseAudio);
  const eastUnits = { ja: data.wordMinerJaUnits, zh: data.wordMinerZhUnits };
  const east = {};
  for (const [key, units] of Object.entries(eastUnits)) {
    if (![20, 67].includes(units.length)) continue;
    const manifest = data.wordMinerEastAsianPronunciation[key];
    const expectedLocale = key === 'ja' ? 'ja-JP' : 'cmn-CN';
    if (manifest && !new RegExp('^' + expectedLocale + '-Chirp3-HD-[A-Za-z]+$').test(manifest.voice)) {
      throw new Error(`Invalid voice for ${key}`);
    }
    function clip(id, raw, mapping) {
      const digest = createHash('sha256').update(raw.trim().normalize('NFC')).digest('hex');
      if (mapping?.[id] !== digest) return null;
      const name = `east-asian/${manifest.voice}/${digest}.mp3`;
      const output = `audio/${name}`;
      files.set(output, `${pronunciationRoot}/${name}`);
      return output;
    }
    east[key] = units.flatMap((unit, mine) => {
      if (unit.entries.length !== wordsPerLevel * levelsPerMine || !unit.topic) throw new Error(`Invalid ${key} unit ${mine + 1}`);
      return unit.entries.map((entry, index) => {
        const { id, word, reading, pos, gloss, study, translation, tones = [] } = entry;
        const expectedId = `${key}-${String(mine * wordsPerLevel * levelsPerMine + index + 1).padStart(3, '0')}`;
        if (id !== expectedId || !reading || !translation ||
            (key === 'zh' && (tones.length !== reading.split(' ').length || tones.some(tone => ![0, 1, 2, 3, 4].includes(tone)))) ||
            (key === 'ja' && !/^[ぁ-ゖー ]+$/u.test(reading))) {
          throw new Error(`Invalid reading or translation for ${id}.`);
        }
        return { id, text: word, reading, tones, pos, meaning: gloss, example: study, translation,
          level: mine * levelsPerMine + Math.floor(index / wordsPerLevel) + 1,
          audioPath: clip(id, entry.speech ?? word, manifest?.wordFiles),
          exampleAudioPath: clip(id, entry.exampleSpeech ?? study, manifest?.examples),
        };
      });
    });
    validateCourse(key, east[key], units.length * levelsPerMine);
    if (new Set(east[key].map(word => normalize(word.text))).size !== east[key].length) throw new Error(`Duplicate ${key} headword`);
    if (manifest && east[key].some(word => !word.audioPath || !word.exampleAudioPath)) throw new Error(`Incomplete ${key} audio manifest`);
  }
  for (const [course, words, voice] of [
    ['en', english, data.wordMinerPronunciation.voice],
    ['vi', vietnamese, vietnameseManifest.voice],
  ]) {
    const manifest = data.wordMinerExamplePronunciation[course];
    if (manifest.voice !== voice) throw new Error(`Wrong example voice for ${course}: ${manifest.voice}.`);
    for (const word of words) {
      const digest = createHash('sha256').update(word.example.trim().normalize('NFC')).digest('hex');
      if (manifest.entries[word.id] !== digest) continue;
      const name = `examples/${voice}/${digest}.mp3`;
      word.exampleAudioPath = `audio/${name}`;
      files.set(word.exampleAudioPath, `${pronunciationRoot}/${name}`);
    }
  }
  validateCourse('English', english, mineCount * levelsPerMine);
  validateCourse('Vietnamese', vietnamese, vietnameseUnits.length * levelsPerMine);

  const toneSamples = vietnameseManifest.toneSamples.map(({ id, syllable, tone }) => ({
    id, level: 0, text: syllable, pos: '성조', meaning: tone, example: '',
    toneLabels: [{ syllable, name: tone }], audioPath: vietnameseAudio(id),
  }));
  if (toneSamples.length !== 6 || new Set(toneSamples.map(word => word.id)).size !== 6) {
    throw new Error('The Vietnamese manifest needs six distinct tone samples.');
  }

  function validateMine({ name, map, veinTargets }) {
    const tiles = [...map.join('')];
    const oreCount = tiles.filter(tile => Object.hasOwn(campaign.oreTypes, tile)).length;
    if (veinTargets.length !== levelsPerMine || veinTargets.some(target => !Number.isInteger(target) || target < 1) ||
        veinTargets.reduce((sum, target) => sum + target, 0) !== oreCount ||
        map.some(row => row.length !== map[0].length) || tiles.filter(tile => tile === 'S').length !== 1) {
      throw new Error(`${name} has inconsistent map tiles or vein targets.`);
    }
  }

  if (campaign.villages.length !== campaign.pacedVillages.length) throw new Error('Paced campaign village count changed.');
  const villages = campaign.villages.map((village, villageIndex) => {
    const pacedVillage = campaign.pacedVillages[villageIndex];
    if (pacedVillage.name !== village.name || pacedVillage.mines.length !== village.mines.length) {
      throw new Error(`${village.name} has a different paced campaign layout.`);
    }
    return {
      name: village.name,
      mines: village.mines.map((mine, index) => {
        const { name, map, veinTargets } = mine;
        const pacedMine = pacedVillage.mines[index];
        const { map: pacedRows, veinTargets: pacedVeinTargets } = pacedMine;
        validateMine(mine);
        validateMine(pacedMine);
        if (pacedMine.name !== name || pacedRows.length !== map.length || pacedRows[0].length !== map[0].length ||
            pacedRows.join('').indexOf('S') !== map.join('').indexOf('S')) {
          throw new Error(`${name} has a different paced layout size or entrance.`);
        }
        const mineIndex = villageIndex * minesPerVillage + index;
        const topic = vietnameseUnits[mineIndex]?.topic ?? '';
        const topics = { vi: topic, ...Object.fromEntries(Object.entries(eastUnits)
          .filter(([key, units]) => east[key] && units[mineIndex])
          .map(([key, units]) => [key, units[mineIndex].topic])) };
        return { name, topics, rows: map, veinTargets, pacedRows, pacedVeinTargets };
      }),
    };
  });
  const ores = Object.fromEntries(Object.entries(campaign.oreTypes)
    .map(([tile, { name, price, hardness, frame, quizMin, quizMax }]) => {
      if (!Number.isInteger(quizMin) || !Number.isInteger(quizMax) || quizMin < 1 || quizMin > quizMax) {
        throw new Error(`${name} has an invalid quiz question range.`);
      }
      return [tile, { name, value: price, hardness, frame, quizMin, quizMax }];
    }));
  const pickaxes = Object.values(campaign.pickaxes).map(({ name, price }) => ({ name, price }));
  const boots = Object.values(campaign.boots).map(({ name, price, requiresTool, speed }) => ({
    name, price, requiresTool, speed: Math.round(speed),
  }));
  const content = {
    villages, ores, pickaxes, boots,
    curriculum: { en: english, vi: vietnamese, ...east }, toneSamples,
  };

  for (const name of spriteSheets) files.set(`art/${name}`, `assets/${name}`);
  for (const name of soundEffects) files.set(`sfx/${name}`, `assets/audio/${name}`);
  const missing = [...files.values()].filter(source => !fs.statSync(path.join(project, source), { throwIfNoEntry: false })?.isFile());
  if (missing.length) throw new Error(`Missing asset files:\n${missing.join('\n')}`);

  fs.mkdirSync(output, { recursive: true });
  for (const [relative, source] of files) {
    const destination = path.join(output, relative);
    fs.mkdirSync(path.dirname(destination), { recursive: true });
    fs.copyFileSync(path.join(project, source), destination);
  }
  fs.writeFileSync(path.join(output, 'content.json'), `${JSON.stringify(content, null, 2)}\n`);
  console.log(`Exported ${mineCount} mines, ${english.length} English words, ${vietnamese.length} Vietnamese words, ` +
    Object.entries(east).map(([course, words]) => `${words.length} ${course} words, `).join('') +
    `${toneSamples.length} tone samples, and ${files.size} media files.`);
}

if (process.argv.length !== 3) {
  console.error('Usage: node android-native/tools/export-content.cjs <output-assets-dir>');
  process.exitCode = 1;
} else {
  try {
    exportContent(path.resolve(process.argv[2]));
  } catch (error) {
    console.error(`WordMiner content export failed: ${error.message}`);
    process.exitCode = 1;
  }
}
