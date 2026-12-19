#!/usr/bin/env node
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const { parseArgs } = require('node:util');

const project = path.resolve(__dirname, '..');
const languages = { vi: '베트남어', en: '영어', ja: '일본어', zh: '중국어', ko: 'Korean' };
const macBundleLanguages = { en: 'English', ja: 'Japanese', zh: 'Chinese' };
const platforms = { android: 'Android', macos: 'macOS' };
const usage = 'node tools/build-language.cjs --language vi|en|ja|zh|ko|all --platform android|macos [--godot <binary>] [--output <file>]';

function options() {
  const { values } = parseArgs({ options: {
    language: { type: 'string' }, platform: { type: 'string' }, godot: { type: 'string' },
    output: { type: 'string' }, help: { type: 'boolean', short: 'h' },
  } });
  if (values.help) {
    console.log(usage);
    return null;
  }
  const all = values.language === 'all';
  if (all && values.output !== undefined) throw new Error('--output requires a single language.');
  if ((!all && !Object.hasOwn(languages, values.language)) || !Object.hasOwn(platforms, values.platform)) {
    throw new Error(usage);
  }
  const android = values.platform === 'android';
  const extension = android ? '.apk' : '.zip';
  if (values.output && path.extname(values.output).toLowerCase() !== extension) {
    throw new Error(`The ${values.platform} output must end in ${extension}.`);
  }
  const godot = values.godot || process.env.GODOT || 'godot';
  return (all ? Object.keys(languages) : [values.language]).map(language => {
    const name = 'word-defense-' + language + (android ? '' : '-mac') + extension;
    const output = values.output ? path.resolve(values.output) : path.join(project, 'build', name);
    return { language, android, preset: platforms[values.platform], output, godot };
  });
}

function copyTree(from, to) {
  fs.cpSync(from, to, { recursive: true, filter: source => !path.basename(source).startsWith('.') });
}

function stageProject(language, stage, platform) {
  for (const directory of ['game', 'assets']) {
    copyTree(path.join(project, directory), path.join(stage, directory));
  }
  const content = path.join(stage, 'content');
  fs.mkdirSync(content);
  fs.copyFileSync(path.join(project, 'content', 'roster_gaits.json'), path.join(content, 'roster_gaits.json'));

  if (language === 'ko') require('./korean-content.cjs').writeKoreanContent(stage);
  else require('./language-content.cjs').writeLanguageContent(language, stage);

  let config = fs.readFileSync(path.join(project, 'project.godot'), 'utf8');
  let presets = fs.readFileSync(path.join(project, 'export_presets.cfg'), 'utf8');
  const identifier = 'com.wordminer.wordzombiedefence.' + language;
  presets = setValue(presets, 'package/unique_name', JSON.stringify(identifier));
  presets = setValue(presets, 'application/bundle_identifier', JSON.stringify(identifier));
  // Preserve the original Vietnamese macOS app name and save directory.
  if (language !== 'vi' || platform === 'android') {
    const label = 'Word Zombie Defence ' + languages[language];
    let bundleName = label;
    if (platform === 'macos' && macBundleLanguages[language]) {
      // Godot names both the Mach-O executable and its signed PCK after config/name.
      // ASCII resource names survive macOS ZIP extraction without normalization changes.
      bundleName = 'Word Zombie Defence ' + macBundleLanguages[language];
      config = config.replace('[application]', [
        '[application]', 'config/use_custom_user_dir=true',
        'config/custom_user_dir_name=' + JSON.stringify('Godot/app_userdata/' + label),
      ].join('\n'));
    }
    config = setValue(config, 'config/name', JSON.stringify(bundleName));
    config = setValue(config, 'config/name_localized', JSON.stringify({ en: label, ko: label }));
    presets = setValue(presets, 'package/name', JSON.stringify(label));
  }
  if (language === 'ja' || language === 'zh') {
    const source = path.join(__dirname, 'course-fonts');
    const fonts = path.join(stage, 'assets', 'fonts');
    fs.copyFileSync(path.join(source, language + '.ttf'), path.join(fonts, 'CourseFallback.ttf'));
    fs.copyFileSync(path.join(source, language + '-OFL.txt'), path.join(fonts, 'CourseFallback-OFL.txt'));
    presets = presets.replaceAll('assets/fonts/OFL.txt', 'assets/fonts/*.txt');
  }
  fs.writeFileSync(path.join(stage, 'project.godot'), config);
  fs.writeFileSync(path.join(stage, 'export_presets.cfg'), presets);
  validateCourse(language, content);
}

function setValue(config, key, value) {
  const lines = config.split('\n');
  const index = lines.findIndex(line => line.startsWith(key + '='));
  if (index < 0) throw new Error('Missing build setting: ' + key);
  lines[index] = key + '=' + value;
  return lines.join('\n');
}

function validateCourse(language, content) {
  const course = JSON.parse(fs.readFileSync(path.join(content, 'course.json'), 'utf8'));
  if (course.language !== language || !course.entries?.length || !course.stages?.length) {
    throw new Error('Invalid staged course for ' + language);
  }
  const expected = new Set();
  const ids = new Set();
  for (const entry of course.entries) {
    const resource = entry.audio || '';
    const match = /^res:\/\/content\/audio\/([^/\\]+\.mp3)$/u.exec(resource);
    if (!entry.word || !entry.meaning || !entry.example || !match || match[1] !== entry.id + '.mp3' || ids.has(entry.id)) {
      throw new Error('Invalid or repeated course entry: ' + entry.id);
    }
    if (entry.cloze && (!entry.cloze.includes('_____') || entry.cloze.split('_____').length !== 2 ||
        entry.cloze.replace('_____', entry.word).toLowerCase() !== entry.example.toLowerCase())) {
      throw new Error('Cloze does not reconstruct the example: ' + entry.id);
    }
    ids.add(entry.id);
    expected.add(match[1]);
    if (!fs.statSync(path.join(content, 'audio', match[1])).size) {
      throw new Error('Empty pronunciation: ' + resource);
    }
  }
  const introductory = new Set(course.entries.slice(0, language === 'ko' ? 0 : 26).map(entry => entry.id));
  for (const stage of course.stages.slice(0, language === 'ko' ? 0 : 10)) {
    if (!stage.words.every(id => introductory.has(id))) throw new Error('Unknown introductory word in ' + stage.name);
  }
  let unlocked = introductory.size;
  for (const stage of course.stages.slice(language === 'ko' ? 0 : 10, -1)) {
    const words = stage.words;
    // An earlier edition's final review stays playable at its original position.
    if (words.length === 0 && unlocked > 0 && stage.unlockThrough === unlocked) continue;
    if (!words.length || words.length > 15 || stage.unlockThrough !== unlocked + words.length ||
        !words.every((id, index) => id === course.entries[unlocked + index]?.id)) {
      throw new Error('Out-of-order or incomplete vocabulary stage: ' + stage.name);
    }
    unlocked = stage.unlockThrough;
  }
  const review = course.stages.at(-1);
  if (unlocked !== course.entries.length || review.unlockThrough !== unlocked || review.words.length) {
    throw new Error('The final review must cover the full course: ' + language);
  }
  for (const file of fs.readdirSync(path.join(content, 'audio'))) {
    if (file.endsWith('.mp3') && !expected.has(file)) throw new Error('Unused pronunciation: ' + file);
  }
}

function runGodot(command, args) {
  const result = spawnSync(command, args, { encoding: 'utf8', maxBuffer: 32 * 1024 * 1024 });
  if (result.error) throw result.error;
  const diagnostics = (result.stdout + '\n' + result.stderr).split('\n')
    .filter(line => /^(?:SCRIPT ERROR|ERROR):/.test(line));
  if (result.status !== 0 || diagnostics.length) {
    throw new Error(`Godot failed (${result.signal || result.status}).\n` +
      (diagnostics.join('\n') || result.stderr.trim() || result.stdout.trim().split('\n').slice(-8).join('\n')));
  }
}

function build(settings) {
  const { language, android, preset, godot, output } = settings;
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'word-defense-' + language + '-'));
  try {
    const stage = path.join(temp, 'project');
    fs.mkdirSync(stage);
    stageProject(language, stage, android ? 'android' : 'macos');
    const base = ['--headless', '--path', stage];
    console.log(`Importing ${language} assets for ${preset}…`);
    runGodot(godot, [...base, '--editor', '--import']);
    console.log(`Exporting ${preset}…`);
    const artifact = path.join(temp, 'game' + (android ? '.apk' : '.zip'));
    runGodot(godot, [...base, android ? '--export-debug' : '--export-release', preset, artifact]);
    if (!fs.statSync(artifact).size) throw new Error('Godot produced an empty package.');

    const directory = path.dirname(output);
    fs.mkdirSync(directory, { recursive: true });
    // Publish by rename on the destination filesystem, even when TMPDIR is on another drive.
    const publication = fs.mkdtempSync(path.join(directory, '.word-defense-publish-'));
    try {
      const file = path.join(publication, path.basename(output));
      fs.copyFileSync(artifact, file);
      fs.renameSync(file, output);
    } finally {
      fs.rmSync(publication, { recursive: true, force: true });
    }
    console.log(output);
  } finally {
    fs.rmSync(temp, { recursive: true, force: true });
  }
}

if (require.main === module) {
  try {
    const settings = options();
    for (const edition of settings || []) build(edition);
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}

module.exports = { stageProject, validateCourse };
