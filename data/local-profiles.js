(function (root) {
  'use strict';

  const PROFILE_PREFIX = 'wordminer.local.profile.v1.';
  const MIGRATION_PREFIX = 'wordminer.local.migrated.v1.';
  const EFFECTS_KEY = 'wordminer.local.effects.v1';
  const LEGACY_COURSE_KEY = 'wordminer.course.v1';
  const NAME_LIMIT = 24;
  const isRecord = value => value !== null && typeof value === 'object' && !Array.isArray(value);
  const nameKey = name => name.normalize('NFKC').toLocaleLowerCase('ko');
  const validName = name => typeof name === 'string' && name.trim() === name && name.length > 0 &&
    name.length <= NAME_LIMIT && !/\p{Cc}/u.test(name);

  function createLocalProfiles({ storage, courses, normalizeProgress, initialProgress }) {
    const keyFor = id => PROFILE_PREFIX + id;
    const hasCourse = id => typeof id === 'string' && Object.hasOwn(courses, id);

    function parseProfile(raw, id) {
      if (raw === null) return null;
      try {
        const entry = JSON.parse(raw);
        return isRecord(entry) && entry.id === id && hasCourse(entry.courseId) && validName(entry.name) &&
          Number.isSafeInteger(entry.revision) && entry.revision >= 0 &&
          Number.isSafeInteger(entry.lastPlayed) && entry.lastPlayed >= 0 && isRecord(entry.progress)
          ? entry : null;
      } catch {
        return null;
      }
    }

    function read(id) {
      return parseProfile(storage().getItem(keyFor(id)), id);
    }

    function write(entry) {
      storage().setItem(keyFor(entry.id), JSON.stringify(entry));
      return entry;
    }

    function list() {
      const local = storage();
      const profiles = [];
      let damaged = 0;
      for (let index = 0; index < local.length; index++) {
        const key = local.key(index);
        if (!key?.startsWith(PROFILE_PREFIX)) continue;
        const entry = parseProfile(local.getItem(key), key.slice(PROFILE_PREFIX.length));
        if (entry) profiles.push(entry);
        else damaged++;
      }
      profiles.sort((a, b) => b.lastPlayed - a.lastPlayed || a.id.localeCompare(b.id));
      return { profiles, damaged };
    }

    function namer(entries) {
      const used = new Set(entries.map(entry => nameKey(entry.name)));
      return (course, typedName) => {
        const name = typedName.trim();
        if (name) {
          if (!validName(name)) throw Error('저장 이름은 24자 이하로 입력해 주세요.');
          if (used.has(nameKey(name))) throw Error('이미 사용 중인 저장 이름이에요.');
          return name;
        }
        let number = 1;
        while (used.has(nameKey(course.name + ' ' + number))) number++;
        return course.name + ' ' + number;
      };
    }

    function nextPlayed(entries) {
      return entries.reduce((latest, entry) => Math.max(latest, entry.lastPlayed + 1), Date.now());
    }

    function initialize() {
      const local = storage();
      const previousCourse = local.getItem(LEGACY_COURSE_KEY);
      for (const course of Object.values(courses)) {
        const marker = MIGRATION_PREFIX + course.id;
        // A deterministic key makes partial imports safe to retry, and the separate marker
        // prevents an import after a reset or removal without touching the original save.
        if (local.getItem(marker) !== null) continue;
        const id = 'legacy-' + course.id;
        const raw = local.getItem(course.saveKey);
        if (raw !== null && local.getItem(keyFor(id)) === null) {
          let progress;
          try {
            progress = normalizeProgress(JSON.parse(raw), course);
          } catch {
            // An invalid legacy value stays byte-for-byte as it was.
          }
          if (progress) {
            // Old snapshots have no timestamp, but the old selected course is a useful tie-breaker.
            const lastPlayed = course.id === previousCourse ? 1 : 0;
            write({ id, courseId: course.id, name: namer(list().profiles)(course, ''), lastPlayed, revision: 0, progress });
          }
        }
        local.setItem(marker, '1');
      }
    }

    function create(courseId, typedName = '') {
      if (!hasCourse(courseId)) throw Error('학습 언어를 선택해 주세요.');
      const course = courses[courseId];
      const { profiles } = list();
      const name = namer(profiles)(course, typedName);
      let id;
      do {
        id = root.crypto?.randomUUID?.() || Date.now().toString(36) + '-' + Math.random().toString(36).slice(2);
      } while (storage().getItem(keyFor(id)) !== null);
      return write({ id, courseId, name, lastPlayed: nextPlayed(profiles), revision: 0, progress: initialProgress(course) });
    }

    function open(id) {
      const entry = read(id);
      let progress;
      if (entry) {
        try {
          progress = normalizeProgress(entry.progress, courses[entry.courseId]);
        } catch {
          // Leave a damaged entry intact unless its owner explicitly chooses to reset it.
        }
      }
      if (!progress) throw Error('이 저장을 읽을 수 없어요. 원래 기록은 변경하지 않았어요.');
      return write({ ...entry, revision: entry.revision + 1, lastPlayed: nextPlayed(list().profiles), progress });
    }

    function save(profile, progress) {
      const current = read(profile.id);
      if (!current || current.revision !== profile.revision || current.courseId !== profile.courseId) {
        throw Error('다른 탭에서 저장이 변경됐어요. 이 탭의 진행으로 덮어쓰지 않았어요.');
      }
      return write({ ...current, revision: current.revision + 1, lastPlayed: Math.max(Date.now(), current.lastPlayed), progress });
    }

    function reset(profile) {
      const current = read(profile.id);
      if (!current || current.revision !== profile.revision || current.courseId !== profile.courseId) {
        throw Error('저장이 변경됐어요. 옵션에서 다시 선택해 주세요.');
      }
      return write({ ...current, revision: current.revision + 1, progress: initialProgress(courses[current.courseId]) });
    }

    function effectsEnabled() {
      return storage().getItem(EFFECTS_KEY) !== '0';
    }

    function setEffectsEnabled(enabled) {
      storage().setItem(EFFECTS_KEY, enabled ? '1' : '0');
    }

    return { initialize, list, create, open, save, reset, effectsEnabled, setEffectsEnabled };
  }

  const api = { createLocalProfiles, NAME_LIMIT, EFFECTS_KEY };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.wordMinerLocalProfiles = api;
})(globalThis);
