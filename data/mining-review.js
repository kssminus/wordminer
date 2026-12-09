(() => {
  const ADDITIONAL_REVIEW_LEVEL = 30;
  const MIN_VEIN_SIZE = 3;
  const REQUIRED_LEARNING_HITS = 3;
  const CURRENT_WORD_CHANCES = [0.30, 0.60, 0.70, 0.80];
  const MISS_PRIORITY_TURNS = 4;
  const MAX_COUNTED_MISSES = 3;
  const STRONG_PRIORITY_TURNS = 8;
  const CHECKPOINT_GAPS = [2, 5, 12];

  function isStrong(stats) {
    if (!stats) return false;

    const { attempted, correct } = stats;
    return Number.isInteger(attempted) && attempted >= 4 && Number.isInteger(correct) &&
      correct <= attempted && correct / attempted >= 0.85;
  }

  function firstCheckpoint(level) {
    return { stage: 0, dueLevel: level + CHECKPOINT_GAPS[0] };
  }

  function advanceCheckpoint(checkpoint, level) {
    if (!checkpoint || checkpoint.stage >= CHECKPOINT_GAPS.length ||
        !Number.isInteger(checkpoint.dueLevel) || level < checkpoint.dueLevel) return checkpoint;

    const stage = checkpoint.stage + 1;
    const gap = CHECKPOINT_GAPS[stage];
    return { stage, dueLevel: gap == null ? null : level + gap };
  }

  function reviewCount(level, hardness = 1) {
    if (level <= 1) return 0;

    return level >= ADDITIONAL_REVIEW_LEVEL || hardness >= 4 ? 2 : 1;
  }

  function drawForWord(seed, index) {
    let value = seed ^ Math.imul(index + 1, 0x9e3779b9);
    value = Math.imul(value ^ (value >>> 16), 0x7feb352d);
    value = Math.imul(value ^ (value >>> 15), 0x846ca68b);
    return ((value ^ (value >>> 16)) >>> 0) / 0x100000000;
  }

  function makePlan({
    level, hardness, words, misses = {}, lastPracticed = {}, checkpoints = {}, wordStats = {}, turn = 0,
    reviewOnly = false, learningHits, veinsRemaining, questionCount, seed = 0,
  }) {
    const current = new Set();
    const earlier = new Set();
    for (const word of words) {
      if (word.level > level) break;
      (word.level === level ? current : earlier).add(word.id);
    }

    const hasQuestionCount = Number.isInteger(questionCount) && questionCount > 0;
    const standardReviewCount = reviewCount(level, hardness);
    if (!hasQuestionCount && standardReviewCount === 0) return [...current];

    const candidates = [];
    for (const id of earlier) {
      if (current.has(id)) continue;

      const practicedAt = Number.isFinite(lastPracticed[id]) ? lastPracticed[id] : 0;
      const elapsed = Math.max(0, turn - practicedAt);
      const missCount = Number.isFinite(misses[id]) ? misses[id] : 0;
      const checkpoint = checkpoints[id];
      const dueLevel = checkpoint?.dueLevel;
      const due = checkpoint?.stage < CHECKPOINT_GAPS.length && Number.isInteger(dueLevel) && dueLevel <= level;
      // 오답과 정답률에 따른 조정 폭을 제한해 마지막 출제 시점도 반영한다.
      const missPriority = Math.min(missCount, MAX_COUNTED_MISSES) * MISS_PRIORITY_TURNS;
      const strongPenalty = !due && isStrong(wordStats[id]) ? STRONG_PRIORITY_TURNS : 0;
      const priority = elapsed + missPriority - strongPenalty;
      candidates.push({ id, elapsed, priority, dueLevel: due ? dueLevel : Infinity });
    }

    const targetSize = hasQuestionCount ? Math.min(questionCount, current.size + earlier.size) :
      MIN_VEIN_SIZE + standardReviewCount;
    const adaptive = !reviewOnly && learningHits && Number.isInteger(veinsRemaining) && veinsRemaining > 0;
    let selectedCurrent = reviewOnly ? [] : [...current];
    if (adaptive) {
      selectedCurrent = [...current].filter((id, index) => {
        const hits = Number.isInteger(learningHits[id]) ? Math.max(0, learningHits[id]) : 0;
        const deficit = Math.max(0, REQUIRED_LEARNING_HITS - hits);
        // 남은 광맥마다 성공해야 목표에 도달하는 단어는 항상 출제한다.
        return (deficit > 0 && veinsRemaining <= deficit) || drawForWord(seed, index) < CURRENT_WORD_CHANCES[deficit];
      });
      const shortage = MIN_VEIN_SIZE - selectedCurrent.length - candidates.length;
      if (shortage > 0) {
        const unselected = [...current].filter(id => !selectedCurrent.includes(id));
        selectedCurrent.push(...unselected.slice(0, shortage));
      }
    }

    if (hasQuestionCount) {
      selectedCurrent = selectedCurrent.slice(0, targetSize);
      // A review-only request may not have enough earlier words in the first few levels.
      const shortage = targetSize - selectedCurrent.length - candidates.length;
      if (shortage > 0) {
        const unselected = [...current].filter(id => !selectedCurrent.includes(id));
        selectedCurrent.push(...unselected.slice(0, shortage));
      }
    }
    const budget = hasQuestionCount || adaptive || reviewOnly ? targetSize - selectedCurrent.length : standardReviewCount;
    candidates.sort((a, b) => {
      if (a.dueLevel !== b.dueLevel) return a.dueLevel - b.dueLevel;
      return b.priority - a.priority || b.elapsed - a.elapsed;
    });
    const selected = candidates.slice(0, budget);
    if (budget > 1 && candidates.length > budget) {
      // 복습 일정이 밀려도 마지막으로 출제한 지 가장 오래된 단어에 한 자리를 준다.
      const oldest = candidates.reduce((best, word) => word.elapsed > best.elapsed ? word : best);
      if (!selected.includes(oldest)) selected[budget - 1] = oldest;
    }
    const reviews = selected.map(word => word.id);
    if (!hasQuestionCount && reviewOnly && reviews.length === 0) return [...current];

    const total = selectedCurrent.length + reviews.length;
    const currentSlots = new Map(selectedCurrent.map((id, index) => [
      selectedCurrent.length === 1 ? Math.floor(total / 2) : Math.round(index * (total - 1) / (selectedCurrent.length - 1)), id,
    ]));
    let reviewIndex = 0;
    return Array.from({ length: total }, (_, index) => currentSlots.get(index) ?? reviews[reviewIndex++]);
  }

  window.wordMinerReview = { makePlan, reviewCount, firstCheckpoint, advanceCheckpoint, isStrong };
})();
