(() => {
  const TONE_MARKS = {
    ngang: '', huyền: '\u0300', sắc: '\u0301', hỏi: '\u0309', ngã: '\u0303', nặng: '\u0323',
  };
  const TONE_NAMES = Object.fromEntries(Object.entries(TONE_MARKS).map(([tone, mark]) => [mark, tone]));
  const TONE_PATTERN = /[\u0300\u0301\u0309\u0303\u0323]/gu;
  const SYLLABLE_PATTERN = /^(ngh|ch|gh|gi|kh|ng|nh|ph|qu|th|tr|[bcdđghklmnrstvx])?([aăâeêioôơuưy]+)(ch|ng|nh|[cmnpt])?$/iu;
  const MARK_FIRST_VOWEL = /^(?:[aăâeêioôơuưy]|ai|ao|au|ay|âu|ây|eo|êu|ia|iu|oi|ôi|ơi|ua|ui|ưa|ưi|ưu|ya)$/iu;
  const MARK_SECOND_VOWEL = /^(?:iêu?|oa[iouy]?|oă|oeo?|oo|uây?|uê|uôi?|uơ|uy[au]?|ươ[iu]?|yêu?)$/iu;
  const CHECKED_TONES = ['sắc', 'nặng'];
  const MERGED_TONES = ['hỏi', 'ngã'];
  const SOUND_GROUPS = [
    ['bà', 'gà', 'là'], ['bò', 'bè'], ['bố', 'bó'], ['cá', 'lá', 'má'], ['có', 'cú'],
    ['đi', 'thi', 'khi'], ['mẹ', 'nhẹ'], ['nam', 'năm'], ['ngày', 'ngài'],
    ['sáu', 'sấu'], ['tai', 'tay'], ['to', 'tô'], ['tên', 'trên'], ['ba', 'ga'],
    ['bốn', 'bến'], ['bảy', 'vảy'], ['tám', 'tóm'], ['chín', 'chén'], ['cơm', 'cam'],
    ['trà', 'tà'], ['bút', 'bứt'], ['nói', 'nối'], ['đọc', 'dọc'], ['học', 'hộc'],
    ['mua', 'mưa'], ['bán', 'bám'], ['mát', 'mắt'], ['bơi', 'bôi'], ['cao', 'cau'],
    ['thấp', 'thắp'], ['vui', 'vơi'], ['buồn', 'buồm'], ['thẻ', 'thể'], ['mời', 'mùi'],
    ['bạn', 'bận'], ['hơn', 'hôn'], ['bằng', 'bồng'], ['nhất', 'nhắt'],
  ];

  // 초급 어휘는 익숙한 음절을 우선하고, 필요한 경우 같은 운모에 성조만 바꾼다.
  const STARTER_VARIANTS = new Map(Object.entries({
    chao: ['chao', 'chào', 'cháo', 'chảo'],
    // ‘cám ơn’은 ‘cảm ơn’의 다른 표기로 쓰이므로 오답에서 제외한다.
    cam: ['cam', 'càm', 'cảm', 'cạm'],
    lôi: ['lôi', 'lồi', 'lối', 'lỗi', 'lội'],
    tôi: ['tôi', 'tồi', 'tối', 'tội'],
    la: ['la', 'là', 'lá', 'lả', 'lạ'],
    ban: ['ban', 'bàn', 'bán', 'bản', 'bạn'],
    co: ['co', 'cò', 'có', 'cỏ', 'cọ'],
    không: ['không', 'khống', 'khổng'],
    muôn: ['muôn', 'muốn', 'muộn'],
    ăn: ['ăn', 'ằn', 'ắn'],
    uông: ['uông', 'uống', 'uổng'],
    nươc: ['nước', 'nược'],
    môt: ['mốt', 'một'],
    hai: ['hai', 'hài', 'hái', 'hải', 'hại'],
    nhiêu: ['nhiêu', 'nhiều', 'nhiễu'],
  }));

  function toneName(syllable) {
    if (typeof syllable !== 'string') return 'ngang';
    const [mark = ''] = syllable.normalize('NFD').match(TONE_PATTERN) ?? [];
    return TONE_NAMES[mark];
  }

  function wordSpelling(word) {
    const spelling = typeof word === 'string' ? word : word?.word;
    return typeof spelling === 'string' ? spelling.trim().normalize('NFC') : '';
  }

  function syllableShape(syllable) {
    if (syllable.length > 1 && syllable === syllable.toUpperCase()) return null;
    const base = syllable.normalize('NFD').replace(TONE_PATTERN, '').normalize('NFC');
    return base.match(SYLLABLE_PATTERN);
  }

  function tonePractice(word) {
    const spelling = wordSpelling(word);
    return spelling.split(/\s+/u).filter(syllable => syllableShape(syllable))
      .map(syllable => ({ syllable, tone: toneName(syllable) }));
  }

  function changeVowelTone(vowel, tone) {
    const base = vowel.normalize('NFD').replace(TONE_PATTERN, '').normalize('NFC');
    if (!/^[aăâeêioôơuưy]$/iu.test(base) || !Object.hasOwn(TONE_MARKS, tone)) return null;
    return (base + TONE_MARKS[tone]).normalize('NFC');
  }

  function soundChoices(word) {
    const spelling = wordSpelling(word);
    return SOUND_GROUPS.find(group => group.includes(spelling)) || [];
  }

  function sentenceParts(word) {
    if (!word.study || !word.translation) return [];
    const sentence = word.study.normalize('NFC').trim().replace(/[.!?]+$/u, '');
    if (!/^[\p{L}\p{M}\s]+$/u.test(sentence)) return [];
    const parts = sentence.split(/\s+/u);
    const target = wordSpelling(word).toLowerCase().split(/\s+/u);
    const start = parts.findIndex((_, index) =>
      target.every((syllable, offset) => parts[index + offset]?.toLowerCase() === syllable));
    if (start < 0) return [];
    parts.splice(start, target.length, parts.slice(start, start + target.length).join(' '));
    const distinct = new Set(parts.map(part => part.toLowerCase()));
    return parts.length >= 3 && parts.length <= 7 && distinct.size >= 3 ? parts : [];
  }

  function markVowel(vowels) {
    if (MARK_FIRST_VOWEL.test(vowels)) return 0;
    if (MARK_SECOND_VOWEL.test(vowels)) return 1;
    return /^uyê$/iu.test(vowels) ? 2 : -1;
  }

  function analyzeSyllable(syllable, mode, index) {
    const decomposed = syllable.normalize('NFD');
    const marks = decomposed.match(TONE_PATTERN) ?? [];
    if (marks.length > 1) return null;

    const match = syllableShape(syllable);
    if (!match) return null;
    const [base, onset = '', vowels, ending = ''] = match;
    const nucleus = markVowel(vowels);
    if (nucleus < 0) return null;

    // 원래 성조 부호가 있으면 그 자리를 유지한다. 없으면 교과서식 위치를 따른다.
    const markIndex = marks.length
      ? decomposed.slice(0, decomposed.indexOf(marks[0])).replace(/\p{M}/gu, '').length - 1
      : onset.length + nucleus;
    if (!/[aăâeêioôơuưy]/iu.test(base[markIndex] ?? '')) return null;

    const tone = toneName(syllable);
    const allowedTones = /^(?:[cpt]|ch)$/iu.test(ending) ? CHECKED_TONES : Object.keys(TONE_MARKS);
    if (!allowedTones.includes(tone)) return null;
    const curated = STARTER_VARIANTS.get(base.toLowerCase());
    const variants = (curated?.map(toneName) ?? allowedTones).filter(candidate =>
      candidate !== tone && allowedTones.includes(candidate) &&
      !(mode === 'tone-listening' && MERGED_TONES.includes(tone) && MERGED_TONES.includes(candidate))
    );
    return { index, base, markIndex, tone, variants, curated: Boolean(curated) };
  }

  function shuffle(items, seed) {
    let state = 2166136261;
    for (const char of seed) state = Math.imul(state ^ char.codePointAt(0), 16777619);

    const result = [...items];
    for (let index = result.length - 1; index > 0; index--) {
      state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
      const swap = Math.floor(state / 0x100000000 * (index + 1));
      [result[index], result[swap]] = [result[swap], result[index]];
    }
    return result;
  }

  function makeToneQuestion(word, mode, seed = 0) {
    if (mode !== 'tone-mark' && mode !== 'tone-listening') return null;
    const correct = wordSpelling(word);
    const gloss = typeof word?.gloss === 'string' ? word.gloss.trim().normalize('NFC') : '';
    if (!correct || (mode === 'tone-mark' && !gloss)) return null;

    const parts = correct.split(/(\s+)/u);
    const targets = [];
    for (let index = 0; index < parts.length; index += 2) {
      const target = analyzeSyllable(parts[index], mode, index);
      if (target?.variants.length) targets.push(target);
    }
    targets.sort((a, b) => Math.min(2, b.variants.length) - Math.min(2, a.variants.length) ||
      Number(b.curated) - Number(a.curated) || Number(b.tone !== 'ngang') - Number(a.tone !== 'ngang'));
    const [target] = targets;
    if (!target) return null;

    const id = word?.id ?? correct;
    const questionSeed = `${mode}:${id}:${seed}`;
    const accepted = new Set((word.variants || []).map(variant => variant.normalize('NFC')));
    const distractors = shuffle(target.variants, `${questionSeed}:tones`).map(tone => {
      const { base, markIndex, index } = target;
      const syllable = `${base.slice(0, markIndex + 1)}${TONE_MARKS[tone]}${base.slice(markIndex + 1)}`.normalize('NFC');
      const option = [...parts];
      option[index] = syllable;
      return option.join('');
    }).filter(option => !accepted.has(option)).slice(0, 2);
    if (!distractors.length) return null;

    const prompt = mode === 'tone-mark'
      ? `성조 부호를 뺀 음절 ‘${target.base}’를 단서로 ‘${gloss}’의 올바른 표기를 고르세요.`
      : '베트남어를 듣고 올바른 표기를 고르세요.';
    const options = shuffle([correct, ...distractors], `${questionSeed}:options`);
    return { id, mode, prompt, correct, options };
  }

  window.wordMinerVietnameseQuiz = {
    toneName, tonePractice, makeToneQuestion, soundChoices, sentenceParts, changeVowelTone,
  };
})();
