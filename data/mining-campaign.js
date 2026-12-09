(() => {
  const oreTypes = {
    C: { name: '구리', price: 4, hardness: 1, frame: 0, color: '#ed9b5c', quizMin: 3, quizMax: 3 },
    I: { name: '철', price: 6, hardness: 2, frame: 1, color: '#b6d6e1', quizMin: 4, quizMax: 4 },
    A: { name: '은', price: 10, hardness: 3, frame: 2, color: '#e0e4f1', quizMin: 4, quizMax: 5 },
    G: { name: '금', price: 14, hardness: 4, frame: 3, color: '#ffd467', quizMin: 5, quizMax: 5 },
    X: { name: '수정', price: 20, hardness: 5, frame: 4, color: '#bfa4fc', quizMin: 5, quizMax: 6 },
    U: { name: '흑요석', price: 28, hardness: 6, frame: 5, color: '#a38fcf', quizMin: 6, quizMax: 6 },
    E: { name: '에메랄드', price: 36, hardness: 7, frame: 6, color: '#75f5a6', quizMin: 6, quizMax: 7 },
    D: { name: '다이아몬드', price: 48, hardness: 8, frame: 7, color: '#a8efff', quizMin: 7, quizMax: 7 },
  };

  function miningQuestionCount(ore, mineNumber, tileIndex) {
    const { quizMin, quizMax } = oreTypes[ore];
    // A vein's difficulty varies by location, but retrying or reloading cannot reroll it.
    const hash = Math.imul(mineNumber, 73856093) ^ Math.imul(tileIndex, 19349663);
    const spread = quizMax - quizMin + 1;
    return quizMin + (((hash ^ (hash >>> 16)) >>> 1) % spread);
  }

  const pickaxes = {
    1: { name: '기본 곡괭이', price: 0, outline: '#4b372c', metal: '#ab7850', light: '#e2af75', handle: '#ae7442' },
    2: { name: '강철 곡괭이', price: 180, outline: '#263847', metal: '#89b6c9', light: '#e4f7ff', handle: '#806450' },
    3: { name: '은빛 곡괭이', price: 900, outline: '#383d56', metal: '#adafc9', light: '#f2efff', handle: '#786155' },
    4: { name: '황금 곡괭이', price: 1950, outline: '#533725', metal: '#dfa531', light: '#fff2a4', handle: '#896141' },
    5: { name: '수정 곡괭이', price: 3600, outline: '#463269', metal: '#a989e8', light: '#f0ddff', handle: '#76628e' },
    6: { name: '흑요석 곡괭이', price: 5600, outline: '#20182e', metal: '#685582', light: '#d7b3f3', handle: '#79635b' },
    7: { name: '에메랄드 곡괭이', price: 6500, outline: '#173e30', metal: '#4abe78', light: '#c6ffda', handle: '#79635b' },
    8: { name: '다이아몬드 곡괭이', price: 7200, outline: '#214859', metal: '#67cedf', light: '#e3ffff', handle: '#79635b' },
  };

  const boots = {
    1: { name: '기본 작업 장화', price: 0, speed: 50, requiresTool: 1, leather: '#644455', trim: '#9d6f75', sole: '#302237' },
    2: { name: '경량 가죽 장화', price: 40, speed: 65, requiresTool: 1, leather: '#a97044', trim: '#edbb79', sole: '#513626' },
    3: { name: '강철 보강 장화', price: 120, speed: 80, requiresTool: 2, leather: '#789aab', trim: '#d5edf0', sole: '#334759' },
    4: { name: '갱도 탐사 장화', price: 360, speed: 100, requiresTool: 3, leather: '#467f74', trim: '#b9e9bc', sole: '#183f40' },
    5: { name: '광휘 장화', price: 950, speed: 112.5, requiresTool: 4, leather: '#8157b2', trim: '#ffe2a0', sole: '#3b2958' },
  };

  const regions = [
    ['솔바람 마을', ['햇살 굴', '솔뿌리 갱도', '샘물 동굴', '붉은 층계', '솔바람 심층']],
    ['갈대나루 마을', ['마른 물길', '진흙 골짜기', '갈대 언덕', '나루 밑 갱도', '물굽이 심층']],
    ['돌여울 마을', ['조약돌 굴', '여울 굴곡', '두 물길 갱도', '은빛 물살', '돌여울 심층']],
    ['산울림 마을', ['메아리 입구', '높은 바위 굴', '소리골 갱도', '겹바위 동굴', '산울림 심층']],
    ['단풍고개 마을', ['낙엽 굴', '고갯마루 갱도', '붉은 절벽', '황금 단층', '단풍고개 심층']],
    ['달내 마을', ['초승달 굴', '달그늘 통로', '물비늘 갱도', '월광 동굴', '달내 심층']],
    ['서릿골 마을', ['얼어붙은 굴', '서리꽃 갱도', '차가운 바람굴', '푸른 결정층', '서릿골 심층']],
    ['별무리 마을', ['별빛 입구', '별가루 동굴', '부서진 별돌 굴', '은하 갱도', '별무리 심층']],
    ['검은재 마을', ['재바람 굴', '검은 유리 갱도', '식은 용암길', '화산재 동굴', '검은재 심층']],
    ['깊은샘 마을', ['샘가 입구', '심연 물길', '마지막 물굽이', '고요한 동굴', '깊은샘 심층']],
  ];

  const deeperRegions = [
    ['푸른못 마을', ['못가 굴', '수련 뿌리 갱도', '물안개 동굴', '못바닥 단층', '푸른못 심층']],
    ['갈매끝 마을', ['갈매기 절벽굴', '물거품 굴', '해풍 통로', '갯바위 갱도', '갈매끝 심층']],
    ['잔물결 마을', ['파문 입구', '조개껍질 굴', '얕은 조류 갱도', '밀물 회랑', '잔물결 심층']],
    ['무명섬 마을', ['등대 밑 굴', '새벽 포구 갱도', '닻바위 동굴', '섬허리 단층', '무명섬 심층']],
    ['소금바람 마을', ['소금 결정굴', '마른 파도 갱도', '하얀 소금벽', '해무 단층', '소금바람 심층']],
    ['참나무숲 마을', ['도토리 굴', '참나무 뿌리길', '덤불 갱도', '그늘 층계', '참나무숲 심층']],
    ['솔잎재 마을', ['송진 동굴', '솔잎 언덕 굴', '바늘잎 갱도', '바람등 절벽', '솔잎재 심층']],
    ['이끼다리 마을', ['이끼문 굴', '물방울 회랑', '초록 바위 갱도', '돌다리 아래', '이끼다리 심층']],
    ['키다리숲 마을', ['고목 밑 굴', '나무틈 동굴', '뿌리 얽힌 갱도', '숲그늘 단층', '키다리숲 심층']],
    ['꽃구름 마을', ['꽃잎 굴', '구름턱 갱도', '향기골 동굴', '꽃무늬 단층', '꽃구름 심층']],
    ['바람마루 마을', ['고갯바람 굴', '마루턱 통로', '큰바위 갱도', '맞바람 절벽', '바람마루 심층']],
    ['산새목 마을', ['새벽 능선 굴', '새둥지 절벽', '높은 고갯길', '비탈 갱도', '산새목 심층']],
    ['흰안개 마을', ['안개문 굴', '안개등 갱도', '흰구름 계단', '구름 밑 절벽', '흰안개 심층']],
    ['매바위 마을', ['깃바위 굴', '매울음 갱도', '봉우리 회랑', '겹절벽 동굴', '매바위 심층']],
    ['구름고개 마을', ['구름눈 동굴', '봉우리 문턱', '맑은 하늘 갱도', '등성이 단층', '구름고개 심층']],
    ['붉은매듭 마을', ['적갈색 돌문', '금 간 비탈', '붉은 맥 갱도', '매듭바위 동굴', '붉은매듭 심층']],
    ['불꽃재 마을', ['잿빛 문턱', '식은 불씨 굴', '잿돌 회랑', '붉은 불꽃 갱도', '불꽃재 심층']],
    ['검은유리 마을', ['반짝돌 굴', '유리등 통로', '검은 파편 갱도', '반사벽 단층', '검은유리 심층']],
    ['용암등 마을', ['용암 껍질굴', '마른 분화구', '열기 통로', '용암줄기 갱도', '용암등 심층']],
    ['불씨분지 마을', ['그을음 굴', '분지 가장자리', '재구름 갱도', '숨은 분화구', '불씨분지 심층']],
    ['눈바람 마을', ['눈발 굴', '쌓인 눈길', '고드름 갱도', '바람막이 절벽', '눈바람 심층']],
    ['얼음나루 마을', ['얼음문 동굴', '얼어붙은 나루', '푸른 얼음굴', '얼음층 갱도', '얼음나루 심층']],
    ['흰능선 마을', ['눈 덮인 고개', '눈꽃 동굴', '흰바위 갱도', '서리 능선', '흰능선 심층']],
    ['빙하끝 마을', ['빙하 문턱', '얼음 틈새 굴', '빙하 밑 물길', '얼음기둥 갱도', '빙하끝 심층']],
    ['오로라 마을', ['새벽빛 문턱', '초록빛 동굴', '빛기둥 통로', '한밤의 갱도', '오로라 심층']],
    ['달무늬 마을', ['달무리 굴', '반달 통로', '흩어진 달빛 갱도', '달돌 계단', '달무늬 심층']],
    ['밤거울 마을', ['어둠비늘 굴', '거울벽 통로', '반짝이는 균열', '밤거울 갱도', '밤거울 심층']],
    ['별그늘 마을', ['별그늘 굴', '밤하늘 회랑', '별울림 갱도', '은빛 기둥', '별그늘 심층']],
    ['빛우물 마을', ['우물가 굴', '빛번짐 통로', '반딧불 갱도', '빛바닥 단층', '빛우물 심층']],
    ['땅끝별 마을', ['별문 입구', '깊은 뿌리 회랑', '별빛 결정굴', '땅끝 단층', '새벽의 심층']],
  ];

  // 짝을 이루는 지형 원형을 마을마다 교대로 사용한다.
  // ?는 광맥 후보, ~는 바닥이나 채굴 가능한 지형으로 바뀌는 자리다.
  const layouts = [
    [
      [
        '#######',
        '#?d?~?#',
        '#~#d#?#',
        '#??.d?#',
        '###S###',
      ],
      [
        '#######',
        '#??#??#',
        '#.~d~.#',
        '#?d.??#',
        '###S###',
      ],
    ],
    [
      [
        '########',
        '#?d?##?#',
        '#.#d.?d#',
        '#?~#~.?#',
        '#.d??~.#',
        '#S######',
      ],
      [
        '########',
        '##?~d??#',
        '#?d##~.#',
        '#d#??d?#',
        '#.~.d#?#',
        '#S######',
      ],
    ],
    [
      [
        '#########',
        '#?~#?d??#',
        '#d.#~##d#',
        '#.??.~.?#',
        '##d##~#d#',
        '#?..d..?#',
        '##S######',
      ],
      [
        '#########',
        '#??~d##?#',
        '#d#?#??d#',
        '#.~.d#~.#',
        '#?#d#d.?#',
        '#..~?.#?#',
        '##S######',
      ],
    ],
    [
      [
        '##########',
        '#?d##??~?#',
        '#~###d##d#',
        '#.?~d.d.?#',
        '#d##~##d##',
        '#?d#?d.~?#',
        '#...~#d??#',
        '###S######',
      ],
      [
        '##########',
        '##??~.d??#',
        '#?d##d##~#',
        '#.~?~.#?d#',
        '##d####~.#',
        '#.?d.??#?#',
        '#~#.d~d.?#',
        '###S######',
      ],
    ],
    [
      [
        '###########',
        '#??~d##??##',
        '#d#.#?d.~?#',
        '#.~.d~##d##',
        '###d##.?~?#',
        '#??.d?#d###',
        '#d##..~?d?#',
        '#?..~#d~??#',
        '####S######',
      ],
      [
        '###########',
        '#?d~?##??##',
        '#~##d##~.?#',
        '#??.?d?##d#',
        '###.##~d.?#',
        '#??d.~##d##',
        '#~##d?~.??#',
        '#?d..d#~.?#',
        '####S######',
      ],
    ],
  ];

  const firstMineByTier = [1, 4, 12, 22, 32, 42];
  const oreSymbols = Object.keys(oreTypes);
  const extensionSize = 4;
  const lessonsPerMine = 5;
  const fixedVeinsPerMine = 20;
  const originalMineCount = regions.reduce((count, [, mineNames]) => count + mineNames.length, 0);
  const deeperMineCount = deeperRegions.reduce((count, [, mineNames]) => count + mineNames.length, 0);

  function makeLegacyMap(layout, mineNumber) {
    const currentTier = firstMineByTier.findLastIndex(firstMine => firstMine <= mineNumber);
    const topTierVeins = 2 + mineNumber % 3;
    const candidates = [...layout.join('').matchAll(/\?/g)].map(match => match.index);
    const firstCandidate = (mineNumber * 11) % candidates.length;
    const orderedCandidates = candidates.slice(firstCandidate).concat(candidates.slice(0, firstCandidate));
    const veins = new Map(orderedCandidates.slice(0, 5).map((cell, index) => [
      cell, oreSymbols[index < topTierVeins ? currentTier : Math.max(0, currentTier - 1)],
    ]));
    const ground = currentTier === 0 ? ['.', 'd', '.'] : ['.', 'd', 'r', '.'];
    const width = layout[0].length;
    let groundIndex = mineNumber * 7;

    return layout.map((row, y) => [...row].map((tile, x) => {
      if (tile === '?') return veins.get(y * width + x) ?? '.';
      if (tile === '~') {
        const groundTile = ground[groundIndex % ground.length];
        groundIndex += 1;
        return groundTile;
      }
      return tile;
    }).join(''));
  }

  function createExtension(legacyMap, mineNumber) {
    const legacyWidth = legacyMap[0].length;
    const width = legacyWidth + extensionSize;
    const height = legacyMap.length + extensionSize;
    const northCells = [];
    const eastCells = [];
    const map = Array.from({ length: height }, (_, y) => Array.from({ length: width }, (_, x) => {
      // 기존 타일을 같은 열에 두고 위쪽과 오른쪽만 확장한다.
      if (y >= extensionSize && x < legacyWidth) return legacyMap[y - extensionSize][x];
      if (x === 0 || x === width - 1 || y === 0 || y === height - 1) return '#';

      const north = y < extensionSize;
      const pillar = north
        ? y === 2 && (x + mineNumber) % 4 === 0
        : (y + mineNumber) % 3 === 0 && x === (y % 2 ? legacyWidth : width - 2);
      if (pillar) return '#';

      const cells = north ? northCells : eastCells;
      cells.push([x, y]);
      return (x * 3 + y * 2 + mineNumber) % 11 === 0 ? 'd' : '.';
    }));

    // 원래 광산의 벽 일부를 통로로 열어 확장 공간과 연결한다.
    const northOpenings = [];
    for (let x = 1; x < legacyWidth - 1; x += 1) {
      if (legacyMap[1][x] !== '#') northOpenings.push(x);
    }
    const eastOpenings = [];
    for (let y = extensionSize + 1; y < height - 1; y += 1) {
      if (map[y][legacyWidth - 2] !== '#' && map[y][legacyWidth] !== '#') eastOpenings.push(y);
    }
    for (const x of northOpenings.filter((_, index) => index % 2 === mineNumber % 2)) {
      map[extensionSize][x] = '.';
    }
    for (const y of eastOpenings.filter((_, index) => index % 2 === (mineNumber + 1) % 2)) {
      map[y][legacyWidth - 1] = '.';
    }

    return { map, northCells, eastCells };
  }

  function placeVeins({ map, northCells, eastCells }, mineNumber, veins) {
    let seed = mineNumber;
    for (const [index, ore] of veins.entries()) {
      const [primaryCells, spareCells] = index % 2 === 0 ? [northCells, eastCells] : [eastCells, northCells];
      const cells = primaryCells.length > 0 ? primaryCells : spareCells;
      // 같은 광산에는 새로고침 후에도 동일한 광맥 좌표를 사용한다.
      seed = seed * 16807 % 2147483647;
      const [[x, y]] = cells.splice(seed % cells.length, 1);
      map[y][x] = ore;
    }
  }

  function enlargeExtension(baseMap, extraWidth, extraHeight, mineNumber, farVeins) {
    const baseWidth = baseMap[0].length;
    const baseHeight = baseMap.length;
    if (extraWidth === 0 && extraHeight === 0) return baseMap;

    const width = baseWidth + extraWidth;
    const height = baseHeight + extraHeight;
    const northCells = [];
    const eastCells = [];
    const map = Array.from({ length: height }, (_, y) => Array.from({ length: width }, (_, x) => {
      const baseY = y - extraHeight;
      const baseTile = baseMap[baseY]?.[x];
      if (baseTile && baseTile !== '#') return baseTile;
      if (x === 0 || x === width - 1 || y === 0 || y === height - 1) return '#';

      // 기존 광산의 외벽을 새 구역의 입구로 활용한다.
      const north = y < extraHeight || (y === extraHeight && baseMap[1][x] !== '#');
      const east = x >= baseWidth ||
        (x === baseWidth - 1 && baseY >= 1 && baseMap[baseY][x - 1] !== '#');
      if (!north && !east) return '#';

      const cells = north ? northCells : eastCells;
      cells.push([x, y]);
      return '.';
    }));

    placeVeins({ map, northCells, eastCells }, mineNumber, farVeins);
    const rock = mineNumber >= 46 ? 'v' : mineNumber >= 42 ? 'b' : mineNumber >= 22 ? 'q' : 'd';
    const rockCells = northCells.concat(eastCells);
    for (const [index, [x, y]] of rockCells.entries()) {
      if (index % 4 === mineNumber % 4) map[y][x] = rock;
    }

    return map;
  }

  function repeatVeins(legacyVeins, count) {
    return Array.from({ length: count }, (_, index) => legacyVeins[index % legacyVeins.length]);
  }

  function addGems(veins, mineNumber) {
    return veins.map((ore, index) => {
      if (mineNumber >= 50 && index % 3 === 0) return 'D';
      if (mineNumber >= 46 && ore === 'U' && index % 2 === 0) return 'E';
      return ore;
    });
  }

  function targetsForVeins(veinCount) {
    const baseTarget = Math.floor(veinCount / lessonsPerMine);
    const largerTargets = veinCount % lessonsPerMine;
    return Array.from({ length: lessonsPerMine }, (_, index) =>
      baseTarget + Number(index >= lessonsPerMine - largerTargets));
  }

  // Grow early like compound interest, then approach a ceiling instead of
  // compounding through all 1,000 levels. One successfully mined vein is one XP.
  const xpGrowthEnd = 28;
  const xpMaximum = 14;
  const xpEarlyTarget = level => 4 * 1.03 ** (level - 1);
  function xpTargetForLevel(level) {
    const target = level <= xpGrowthEnd ? xpEarlyTarget(level) :
      xpMaximum - (xpMaximum - xpEarlyTarget(xpGrowthEnd)) * Math.exp(-(level - xpGrowthEnd) / 80);
    return Math.round(target);
  }

  function pacedTargetsForMine(mineNumber) {
    const firstLevel = (mineNumber - 1) * lessonsPerMine + 1;
    return Array.from({ length: lessonsPerMine }, (_, index) => xpTargetForLevel(firstLevel + index));
  }

  function totalVeins(targets) {
    return targets.reduce((sum, count) => sum + count, 0);
  }

  function addVeins(previousMap, legacyMap, mineNumber, totalVeins) {
    const map = previousMap.map(row => [...row]);
    const legacyStart = map.length - legacyMap.length;
    const legacyWidth = legacyMap[0].length;
    const entranceX = map.at(-1).indexOf('S');
    const candidates = [];
    const previousOres = [];
    for (const [y, row] of map.entries()) {
      for (const [x, tile] of row.entries()) {
        if (Object.hasOwn(oreTypes, tile)) previousOres.push(tile);
        if (tile !== '.' || (x + y + mineNumber) % 2 !== 0) continue;
        if (y >= legacyStart && x < legacyWidth) continue;
        if (Math.abs(x - entranceX) + map.length - 1 - y <= 4) continue;

        // 새 광맥끼리 붙지 않고 양옆으로 접근할 바닥이 남는 자리를 고른다.
        const neighbors = [row[x - 1], row[x + 1], map[y - 1]?.[x], map[y + 1]?.[x]];
        if (neighbors.filter(neighbor => neighbor === '.').length >= 2) candidates.push([x, y]);
      }
    }

    const additions = totalVeins - previousOres.length;
    previousOres.sort((first, second) => oreTypes[first].hardness - oreTypes[second].hardness);
    let seed = mineNumber * 31;
    for (let index = 0; index < additions; index += 1) {
      seed = seed * 16807 % 2147483647;
      const [[x, y]] = candidates.splice(seed % candidates.length, 1);
      const oreIndex = Math.floor((index + 0.5) * previousOres.length / additions);
      map[y][x] = previousOres[oreIndex];
    }
    return map.map(row => row.join(''));
  }

  function addPacedVeins(mine, mineNumber, additions) {
    const map = mine.map.map(row => [...row]);
    const entranceX = map.at(-1).indexOf('S');
    const floorOrDirt = tile => tile === '.' || tile === 'd';
    const existing = map.flat().filter(tile => Object.hasOwn(oreTypes, tile))
      .sort((first, second) => oreTypes[first].hardness - oreTypes[second].hardness);
    const candidates = [];
    const choose = mineRandom(mineNumber);
    for (let y = 1; y < map.length - 1; y += 1) {
      for (let x = 1; x < map[y].length - 1; x += 1) {
        const tile = map[y][x];
        if (!floorOrDirt(tile) || Math.abs(x - entranceX) + map.length - 1 - y <= 2) continue;
        const neighbors = [map[y - 1][x], map[y + 1][x], map[y][x - 1], map[y][x + 1]];
        if (!neighbors.some(floorOrDirt)) continue;
        // Prefer open floor, then soft rock. Favor cells with other ways around.
        const priority = Number(tile === '.') * 20 + neighbors.filter(floorOrDirt).length * 3 +
          Number((x + y + mineNumber) % 2 === 0) * 2;
        candidates.push({ x, y, priority, tie: choose(2147483647) });
      }
    }
    if (candidates.length < additions) throw new Error(`Not enough vein sites in mine ${mineNumber}`);
    candidates.sort((first, second) => second.priority - first.priority || first.tie - second.tie);
    for (const [index, { x, y }] of candidates.slice(0, additions).entries()) {
      map[y][x] = existing[Math.floor((index + 0.5) * existing.length / additions)];
    }
    return map.map(row => row.join(''));
  }

  function mineRandom(mineNumber) {
    let seed = mineNumber * 461 + 9329;
    return limit => {
      seed = seed * 16807 % 2147483647;
      return seed % limit;
    };
  }

  function roomEdges(size, count, choose) {
    const edges = [0];
    for (let index = 1; index < count; index += 1) {
      const ideal = Math.round(index * (size - 1) / count) + choose(3) - 1;
      const latest = size - 1 - (count - index) * 4;
      edges.push(Math.max(edges.at(-1) + 4, Math.min(ideal, latest)));
    }
    return edges.concat(size - 1);
  }

  function carveDeepMine(width, height, entranceX, mineNumber, choose) {
    const columnCount = Math.floor((width - 1) / 6);
    const rowCount = Math.max(3, Math.floor((height - 1) / 5.5));
    const columns = roomEdges(width, columnCount, choose);
    const rows = roomEdges(height, rowCount, choose);
    const map = Array.from({ length: height }, (_, y) => Array.from({ length: width }, (_, x) =>
      rows.includes(y) || columns.includes(x) ? '#' : '.'));

    // 가로 또는 세로 통로를 먼저 연결하고, 교차 방향에는 층마다 하나 이상의 통로를 둔다.
    const connectEast = mineNumber % 2 === 0;
    const eastConnections = columns.slice(1, -1).map(() => choose(rowCount));
    const southConnections = rows.slice(1, -1).map(() => choose(columnCount));
    for (let row = 0; row < rowCount; row += 1) {
      const top = rows[row];
      const bottom = rows[row + 1];
      for (let column = 0; column < columnCount; column += 1) {
        const left = columns[column];
        const right = columns[column + 1];
        const corners = [[left + 1, top + 1], [right - 1, top + 1],
          [left + 1, bottom - 1], [right - 1, bottom - 1]];
        for (const [x, y] of corners) {
          const fromEntrance = Math.abs(x - entranceX) + height - 1 - y;
          if (choose(3) === 0 && fromEntrance > 3) map[y][x] = '#';
        }

        if (column < columnCount - 1 && (connectEast || row === eastConnections[column] || choose(3) !== 0)) {
          const opening = top + 2 + choose(bottom - top - 3);
          map[opening][right] = '.';
          if (choose(4) === 0) map[opening + 1][right] = '.';
        }
        if (row < rowCount - 1 && (!connectEast || column === southConnections[row] || choose(3) !== 0)) {
          const opening = left + 2 + choose(right - left - 3);
          map[bottom][opening] = '.';
          if (choose(4) === 0) map[bottom][opening + 1] = '.';
        }
      }
    }
    map[height - 1][entranceX] = 'S';
    return map;
  }

  function fillDeepMine(map, entranceX, progress, veinCount, choose) {
    const height = map.length;
    const width = map[0].length;
    const candidates = [];
    const oreParity = choose(2);
    const rockLayers = [
      ['v', 9 + 14 * progress], ['b', 20 + 19 * progress], ['q', 31 + 16 * progress],
      ['r', 43 + 11 * progress], ['d', 52 + 8 * progress],
    ];

    for (let y = 1; y < height - 1; y += 1) {
      for (let x = 1; x < width - 1; x += 1) {
        const distance = Math.abs(x - entranceX) + height - 1 - y;
        if (map[y][x] !== '.' || distance <= 3) continue;
        const roll = choose(100);
        const rock = rockLayers.find(([, threshold]) => roll < threshold);
        if (rock) map[y][x] = rock[0];
        if ((x + y) % 2 === oreParity) candidates.push({ x, y, depth: distance + choose(width + height) });
      }
    }

    // 광맥은 떨어뜨려 놓고, 입구에서 먼 쪽에 단단한 광석을 더 많이 배치한다.
    for (let index = 0; index < veinCount; index += 1) {
      const selected = index + choose(candidates.length - index);
      [candidates[index], candidates[selected]] = [candidates[selected], candidates[index]];
    }
    const sites = candidates.slice(0, veinCount).sort((first, second) => first.depth - second.depth);
    const crystalEnd = Math.round(veinCount * (0.15 - 0.10 * progress));
    const obsidianEnd = Math.round(veinCount * (0.52 - 0.29 * progress));
    const emeraldEnd = Math.round(veinCount * (0.76 - 0.21 * progress));
    const ores = [
      ...Array(crystalEnd).fill('X'),
      ...Array(obsidianEnd - crystalEnd).fill('U'),
      ...Array(emeraldEnd - obsidianEnd).fill('E'),
      ...Array(veinCount - emeraldEnd).fill('D'),
    ];
    for (const [index, { x, y }] of sites.entries()) map[y][x] = ores[index];
  }

  function createDeepMine(name, mineNumber, targets) {
    const progress = (mineNumber - originalMineCount - 1) / (deeperMineCount - 1);
    const width = 20 + Math.floor(progress * 14);
    const height = 17 + Math.floor(progress * 13);
    const veinCount = targets ? totalVeins(targets) : 61 + Math.floor(progress * 59);
    const entranceX = 4;
    const choose = mineRandom(mineNumber);
    const map = carveDeepMine(width, height, entranceX, mineNumber, choose);
    fillDeepMine(map, entranceX, progress, veinCount, choose);
    return { name, map: map.map(row => row.join('')), veinTargets: targets || targetsForVeins(veinCount) };
  }

  const originalVillages = regions.map(([name, mineNames], villageIndex) => ({
    name,
    mines: mineNames.map((mineName, mineIndex) => {
      const mineNumber = villageIndex * 5 + mineIndex + 1;
      // 저장된 광맥과 좌표를 이어 쓰도록 기존 50개 광산의 증가율을 유지한다.
      const previousVeinCount = 18 + Math.floor((mineNumber - 1) * 17 / (originalMineCount - 1));
      const veinCount = 20 + Math.floor((mineNumber - 1) * 40 / (originalMineCount - 1));
      const legacyMap = makeLegacyMap(layouts[mineIndex][villageIndex % 2], mineNumber);
      const legacyVeins = [...legacyMap.join('')].filter(tile => Object.hasOwn(oreTypes, tile));
      const nearVeinCount = fixedVeinsPerMine - legacyVeins.length;
      const fixedExtension = createExtension(legacyMap, mineNumber);
      placeVeins(fixedExtension, mineNumber, repeatVeins(legacyVeins, nearVeinCount));

      const previousExtension = createExtension(legacyMap, mineNumber);
      const previousVeins = addGems(repeatVeins(legacyVeins, previousVeinCount - legacyVeins.length), mineNumber);
      // Keep the size gained in earlier mines when crossing a village boundary.
      const previousGrowth = Math.min(mineNumber - 1, 4);
      const extraWidth = previousGrowth - mineIndex + Math.floor(villageIndex / 2);
      const extraHeight = previousGrowth - mineIndex + Math.floor(villageIndex / 3);
      const nearCount = extraWidth || extraHeight ? nearVeinCount : previousVeins.length;
      placeVeins(previousExtension, mineNumber, previousVeins.slice(0, nearCount));
      const previousMap = enlargeExtension(
        previousExtension.map, extraWidth, extraHeight, mineNumber, previousVeins.slice(nearCount),
      ).map(row => row.join(''));

      return {
        name: mineName,
        legacyMap,
        fixedVeinMap: fixedExtension.map.map(row => row.join('')),
        previousMap,
        previousVeinTargets: targetsForVeins(previousVeinCount),
        map: addVeins(previousMap, legacyMap, mineNumber, veinCount),
        veinTargets: targetsForVeins(veinCount),
      };
    }),
  }));

  const deeperVillages = deeperRegions.map(([name, mineNames], villageIndex) => ({
    name,
    mines: mineNames.map((mineName, mineIndex) =>
      createDeepMine(mineName, originalMineCount + villageIndex * mineNames.length + mineIndex + 1)),
  }));
  const villages = originalVillages.concat(deeperVillages);

  // Keep previous map tiles and targets available for already visited saves.
  const pacedVillages = villages.map((village, villageIndex) => ({
    ...village,
    mines: village.mines.map((mine, index) => {
      const mineNumber = villageIndex * 5 + index + 1;
      const veinTargets = pacedTargetsForMine(mineNumber);
      if (mineNumber > originalMineCount) return createDeepMine(mine.name, mineNumber, veinTargets);
      const additions = totalVeins(veinTargets) - totalVeins(mine.veinTargets);
      const map = addPacedVeins(mine, mineNumber, additions);
      return { ...mine, map, veinTargets };
    }),
  }));

  window.wordMinerCampaign = { villages, pacedVillages, oreTypes, pickaxes, boots, miningQuestionCount };
})();
