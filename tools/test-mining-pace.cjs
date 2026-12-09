const assert = require('node:assert/strict');
const test = require('node:test');
const fs = require('node:fs');
const { resolve } = require('node:path');
const vm = require('node:vm');

const window = {};
vm.runInNewContext(
  fs.readFileSync(resolve(__dirname, '../data/mining-campaign.js'), 'utf8'),
  { window },
);
const { villages, pacedVillages, oreTypes, miningQuestionCount } = window.wordMinerCampaign;
const legacyMines = villages.flatMap(village => village.mines);
const pacedMines = pacedVillages.flatMap(village => village.mines);
const targets = pacedMines.flatMap(mine => mine.veinTargets);
const countOre = mine => Array.from(mine.map.join('')).filter(tile => Object.hasOwn(oreTypes, tile)).length;

test('XP starts slowly, rises nonlinearly, and stays at or below 14', () => {
  assert.equal(targets.length, 1_000);
  const levels = [1, 5, 10, 25, 50, 100, 200, 270, 335, 1_000];
  assert.deepEqual(levels.map(level => targets[level - 1]), [4, 5, 5, 8, 10, 12, 13, 14, 14, 14]);
  assert.ok(targets.every((xp, index) =>
    Number.isInteger(xp) && xp >= 4 && xp <= 14 && (index === 0 || xp >= targets[index - 1])));
  assert.ok(targets.every((xp, index) => index === 0 || xp - targets[index - 1] <= 1));
  assert.equal(targets.findIndex(xp => xp === 14) + 1, 215);
});

test('each of the 200 maps contains exactly the veins needed for its 5 levels', () => {
  assert.equal(pacedMines.length, 200);
  for (const [index, mine] of pacedMines.entries()) {
    const original = legacyMines[index];
    assert.equal(mine.name, original.name);
    assert.equal(mine.veinTargets.length, 5);
    assert.equal(countOre(mine), mine.veinTargets.reduce((sum, xp) => sum + xp, 0), mine.name);
    assert.equal(mine.map.length, original.map.length);
    assert.ok(mine.map.every((row, offset) => row.length === original.map[offset].length));
    assert.equal(mine.map.at(-1).indexOf('S'), original.map.at(-1).indexOf('S'));
  }
  assert.deepEqual(Array.from(legacyMines[0].veinTargets), [4, 4, 4, 4, 4]);
  assert.deepEqual(Array.from(legacyMines.at(-1).veinTargets), [24, 24, 24, 24, 24]);
});

test('harder ores keep higher prices and never roll fewer questions than a softer tier', () => {
  const ordered = Object.values(oreTypes).sort((left, right) => left.hardness - right.hardness);
  assert.deepEqual(ordered.map(ore => ore.price), [4, 6, 10, 14, 20, 28, 36, 48]);
  assert.deepEqual(ordered.map(ore => [ore.quizMin, ore.quizMax]),
    [[3, 3], [4, 4], [4, 5], [5, 5], [5, 6], [6, 6], [6, 7], [7, 7]]);
  for (let index = 1; index < ordered.length; index += 1) {
    assert.ok(ordered[index].quizMin >= ordered[index - 1].quizMax);
  }
});

test('mixed ore types share a mine and variable quiz lengths are stable by actual map tile', () => {
  for (const campaign of [legacyMines, pacedMines]) {
    const fourthMine = campaign[3].map.join('');
    assert.ok(fourthMine.includes('C') && fourthMine.includes('I'));
    assert.equal(miningQuestionCount('C', 4, fourthMine.indexOf('C')), 3);
    assert.equal(miningQuestionCount('I', 4, fourthMine.indexOf('I')), 4);
    const observed = Object.fromEntries(Object.keys(oreTypes).map(ore => [ore, new Set()]));
    campaign.forEach((mine, mineIndex) => Array.from(mine.map.join('')).forEach((ore, tileIndex) => {
      if (!Object.hasOwn(oreTypes, ore)) return;
      const count = miningQuestionCount(ore, mineIndex + 1, tileIndex);
      assert.equal(miningQuestionCount(ore, mineIndex + 1, tileIndex), count);
      const { quizMin, quizMax } = oreTypes[ore];
      assert.ok(count >= quizMin && count <= quizMax);
      observed[ore].add(count);
    }));
    for (const [ore, { quizMin, quizMax }] of Object.entries(oreTypes)) {
      assert.ok(observed[ore].has(quizMin) && observed[ore].has(quizMax), ore);
    }
  }
});
