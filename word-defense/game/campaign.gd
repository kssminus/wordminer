extends RefCounted
## Battle time is independent of the number of vocabulary units in each course.

const MINUTES_PER_STAGE := 10
const STAGES_PER_HOUR := 6
const STAGES := 23 * STAGES_PER_HOUR + 1
const WAVES := 5
const EARLY_WAVES := 14 * WAVES
const PERIOD_START := [1, 31, 67, 85, 121, 139]
const PERIOD_NAMES := ["아침", "점심", "저녁", "밤", "새벽", "최종전"]
const PERIOD_EN := ["Morning", "Day", "Evening", "Night", "Dawn", "Finale"]
const COUNTS := [[10, 18], [19, 30], [31, 45], [46, 70], [71, 100], [94, 110]]
const FIRST := [30, 60, 100, 150, 200, 300]
const CLEAR := [40, 80, 120, 180, 240, 360]
const BOSSES := [
	"farmer", "butcher", "captain", "giant", "bellringer", "redsmith", "jailer", "queen",
	"stone", "twins", "knight", "thorn", "burning", "antler", "stalker", "shadow", "monk",
	"king", "bone", "lord", "nightmare", "emperor", "apocalypse",
]
const SPECS := {
	"walker": {"name": "일반 좀비", "name_en": "Walker", "skin": "walker",
		"hp": 68, "speed": 0.029, "xp": 1, "loot": 3, "breach": 1,
		"ability": "느리게 성벽으로 접근한다.", "ability_en": "Shambles toward the wall."},
	"herbalist": {"name": "약초꾼", "name_en": "Herbalist", "skin": "herbalist",
		"hp": 132, "speed": 0.028, "xp": 1, "loot": 3, "breach": 1,
		"ability": "일반 좀비보다 체력이 높다.", "ability_en": "Hardier than a walker."},
	"dog": {"name": "개 좀비", "name_en": "Hound", "skin": "dog",
		"hp": 75, "speed": 0.055, "xp": 2, "loot": 3, "breach": 1,
		"ability": "가장 빠르지만 새총에 약하다.", "ability_en": "Fastest of the horde. Vulnerable to sling shots."},
	"runner": {"name": "질주 좀비", "name_en": "Runner", "skin": "runner",
		"hp": 150, "speed": 0.042, "xp": 2, "loot": 5, "breach": 1,
		"ability": "빠르게 달린다. 새총에 약하다.", "ability_en": "Sprints forward. Vulnerable to sling shots."},
	"courier": {"name": "전령", "name_en": "Courier", "skin": "courier",
		"hp": 180, "speed": 0.045, "xp": 2, "loot": 5, "breach": 1,
		"ability": "빠르고 튼튼하다. 새총에 약하다.", "ability_en": "Fast and hardy. Vulnerable to sling shots."},
	"pilgrim": {"name": "순례자", "name_en": "Pilgrim", "skin": "pilgrim",
		"hp": 350, "speed": 0.026, "xp": 2, "loot": 4, "breach": 1,
		"ability": "느리지만 체력이 높다.", "ability_en": "Slow, but sturdy."},
	"ferryman": {"name": "늪지 뱃사공", "name_en": "Ferryman", "skin": "ferryman",
		"hp": 415, "speed": 0.03, "xp": 2, "loot": 5, "breach": 2,
		"ability": "성벽과 바리케이드에 두 배 피해를 준다.", "ability_en": "Deals double damage to defenses."},
	"smith": {"name": "대장장이", "name_en": "Smith", "skin": "smith",
		"hp": 490, "speed": 0.024, "xp": 3, "loot": 7, "breach": 2,
		"ability": "화살과 새총의 피해를 일부 막는다.", "ability_en": "Resists arrows and sling shots."},
	"shield": {"name": "나무 방패병", "name_en": "Shield bearer", "skin": "shield",
		"hp": 710, "speed": 0.021, "xp": 4, "loot": 8, "breach": 2,
		"ability": "방패로 화살과 새총의 피해를 크게 줄인다.", "ability_en": "Blocks much of the damage from arrows and sling shots."},
	"armor": {"name": "철갑병", "name_en": "Armored guard", "skin": "armor",
		"hp": 900, "speed": 0.023, "xp": 3, "loot": 7, "breach": 2,
		"ability": "갑옷으로 화살과 새총의 피해를 줄인다.", "ability_en": "Armor reduces damage from arrows and sling shots."},
	"bear": {"name": "곰 좀비", "name_en": "Bear", "skin": "bear",
		"hp": 1900, "speed": 0.033, "xp": 5, "loot": 12, "breach": 4,
		"ability": "성벽과 바리케이드에 네 배 피해를 준다.", "ability_en": "Deals quadruple damage to defenses."},
	"farmer": {"name": "감염된 농부", "name_en": "Infected Farmer", "skin": "pilgrim",
		"hp": 520, "speed": 0.017, "xp": 5, "loot": 15, "breach": 2,
		"skills": ["health"], "light_damage": 1.0,
		"ability": "높은 체력으로 공격을 견딘다.", "ability_en": "High health soaks up damage."},
	"butcher": {"name": "거대한 도살자", "name_en": "Giant Butcher", "skin": "boss",
		"hp": 600, "speed": 0.018, "xp": 5, "loot": 15, "breach": 2,
		"skills": ["smash"], "light_damage": 1.0,
		"ability": "성벽을 두 배의 위력으로 내려친다.", "ability_en": "Deals double damage to the wall."},
	"captain": {"name": "무너진 경비대장", "name_en": "Fallen Captain", "skin": "warden",
		"hp": 1950, "speed": 0.019, "xp": 5, "loot": 15, "breach": 3,
		"skills": ["guard"], "light_damage": 1.0,
		"ability": "잠시 받는 피해를 절반으로 줄인다.", "ability_en": "Briefly halves incoming damage."},
	"giant": {"name": "늪지의 거인", "name_en": "Marsh Giant", "skin": "boss",
		"hp": 2500, "speed": 0.017, "xp": 5, "loot": 15, "breach": 3,
		"skills": ["regen"], "light_damage": 1.0,
		"ability": "자신의 체력을 최대 두 번 회복한다.", "ability_en": "Restores its health up to twice."},
	"bellringer": {"name": "종지기", "name_en": "Bell Ringer", "skin": "banshee",
		"hp": 2950, "speed": 0.020, "xp": 8, "loot": 24, "breach": 3,
		"skills": ["haste"], "light_damage": 1.0,
		"ability": "종을 울려 주변 좀비를 가속한다.", "ability_en": "Rings a bell to hasten nearby allies."},
	"redsmith": {"name": "붉은 대장장이", "name_en": "Crimson Smith", "skin": "smith",
		"hp": 3450, "speed": 0.018, "xp": 8, "loot": 24, "breach": 3,
		"skills": ["charge"], "light_damage": 1.0,
		"ability": "짧은 시간 두 배 속도로 돌진한다.", "ability_en": "Charges forward at double speed."},
	"jailer": {"name": "철갑 간수", "name_en": "Iron Jailer", "skin": "warden",
		"hp": 3600, "speed": 0.016, "xp": 8, "loot": 24, "breach": 4,
		"skills": ["armor"], "light_damage": 1.0,
		"ability": "주기적으로 갑옷을 강화한다.", "ability_en": "Periodically reinforces its armor."},
	"queen": {"name": "역병의 여왕", "name_en": "Plague Queen", "skin": "matriarch",
		"hp": 4250, "speed": 0.017, "xp": 8, "loot": 24, "breach": 4,
		"skills": ["summon"], "light_damage": 1.0,
		"ability": "질주 좀비 무리를 두 번까지 소환한다.", "ability_en": "Summons runners up to twice."},
	"stone": {"name": "돌가죽 괴물", "name_en": "Stonehide", "skin": "bear",
		"hp": 4650, "speed": 0.017, "xp": 8, "loot": 24, "breach": 4,
		"skills": ["shield"], "light_damage": 1.0,
		"ability": "보호막으로 피해를 흡수한다.", "ability_en": "Absorbs damage with a shield."},
	"twins": {"name": "쌍둥이 망자", "name_en": "Undead Twins", "skin": "banshee",
		"hp": 5100, "speed": 0.019, "xp": 8, "loot": 24, "breach": 4,
		"skills": ["split"], "light_damage": 1.0,
		"ability": "쓰러지면 순례자 둘로 갈라진다.", "ability_en": "Splits into two pilgrims upon death."},
	"knight": {"name": "황혼의 기사", "name_en": "Dusk Knight", "skin": "armor",
		"hp": 5450, "speed": 0.018, "xp": 12, "loot": 36, "breach": 5,
		"skills": ["charge", "guard"], "light_damage": 1.0,
		"ability": "돌진하는 동안 받는 피해가 반으로 줄어든다.", "ability_en": "Charges while taking half damage."},
	"thorn": {"name": "가시 군주", "name_en": "Lord of Thorns", "skin": "staglord",
		"hp": 6300, "speed": 0.018, "xp": 12, "loot": 36, "breach": 5,
		"skills": ["thorn"], "light_damage": 1.0,
		"ability": "바리케이드에 세 배 피해를 준다.", "ability_en": "Deals triple damage to barricades."},
	"burning": {"name": "불타는 망자", "name_en": "Burning Dead", "skin": "walker",
		"hp": 6900, "speed": 0.020, "xp": 12, "loot": 36, "breach": 5,
		"skills": ["burn"], "light_damage": 1.0,
		"ability": "성벽에 닿으면 매초 불꽃 피해를 준다.", "ability_en": "Scorches the wall every second on contact."},
	"antler": {"name": "사슴뿔 군주", "name_en": "Antler Lord", "skin": "staglord",
		"hp": 7500, "speed": 0.017, "xp": 15, "loot": 45, "breach": 6,
		"skills": ["charge", "haste"], "light_damage": 1.0,
		"ability": "돌진하며 주변 좀비를 가속한다.", "ability_en": "Charges and hastens nearby allies."},
	"stalker": {"name": "달빛 추적자", "name_en": "Moon Stalker", "skin": "runner",
		"hp": 8200, "speed": 0.019, "xp": 15, "loot": 45, "breach": 6,
		"skills": ["sprint"], "light_damage": 1.0,
		"ability": "순간적으로 세 배 속도로 달린다.", "ability_en": "Bursts forward at triple speed."},
	"shadow": {"name": "그림자 포식자", "name_en": "Shadow Eater", "skin": "matriarch",
		"hp": 8800, "speed": 0.018, "xp": 15, "loot": 45, "breach": 6,
		"skills": ["stealth"], "light_damage": 1.0,
		"ability": "잠시 은신해 조준을 피한다.", "ability_en": "Briefly vanishes from targeting."},
	"monk": {"name": "심연의 수도사", "name_en": "Abyss Monk", "skin": "pilgrim",
		"hp": 9500, "speed": 0.016, "xp": 15, "loot": 45, "breach": 6,
		"skills": ["heal"], "light_damage": 1.0,
		"ability": "주변 좀비를 최대 두 번 회복한다.", "ability_en": "Heals nearby allies up to twice."},
	"king": {"name": "자정의 군왕", "name_en": "Midnight King", "skin": "staglord",
		"hp": 10500, "speed": 0.017, "xp": 15, "loot": 45, "breach": 7,
		"skills": ["summon", "haste"], "light_damage": 1.0,
		"ability": "질주 좀비를 소환하고 주변 좀비를 가속한다.", "ability_en": "Summons runners and hastens nearby allies."},
	"bone": {"name": "백골 거인", "name_en": "Bone Giant", "skin": "armor",
		"hp": 11300, "speed": 0.017, "xp": 15, "loot": 45, "breach": 7,
		"skills": ["shield", "charge"], "light_damage": 1.0,
		"ability": "보호막을 두르고 돌진한다.", "ability_en": "Charges behind a shield."},
	"lord": {"name": "검은 성주", "name_en": "Black Castellan", "skin": "warden",
		"hp": 12300, "speed": 0.016, "xp": 20, "loot": 60, "breach": 7,
		"skills": ["armor", "summon"], "light_damage": 1.0,
		"ability": "갑옷을 강화하고 질주 좀비를 소환한다.", "ability_en": "Reinforces armor and summons runners."},
	"nightmare": {"name": "악몽의 지배자", "name_en": "Nightmare Master", "skin": "matriarch",
		"hp": 13400, "speed": 0.019, "xp": 20, "loot": 60, "breach": 8,
		"skills": ["stealth", "haste"], "light_damage": 1.0,
		"ability": "은신하며 주변 좀비를 가속한다.", "ability_en": "Vanishes and hastens nearby allies."},
	"emperor": {"name": "망자의 황제", "name_en": "Emperor of the Dead", "skin": "staglord",
		"hp": 14500, "speed": 0.016, "xp": 20, "loot": 60, "breach": 8,
		"skills": ["summon", "heal", "shield"], "light_damage": 1.0,
		"ability": "소환한 무리를 치유하고 보호막을 두른다.", "ability_en": "Summons and heals allies behind a shield."},
	"apocalypse": {"name": "종말의 군주", "name_en": "Lord of Ruin", "skin": "staglord",
		"hp": 17900, "speed": 0.016, "xp": 30, "loot": 90, "breach": 9,
		"skills": ["transform"], "light_damage": 1.0,
		"ability": "체력 70%에 소환과 가속을, 30%에 보호막과 돌진을 얻는다.", "ability_en": "At 70% summons and hastens allies. At 30% gains a shield and charges."},
}

# The selected formation is repeated with a deterministic change of starting slot.
# Introducing new types and changing their proportions keeps an individual foe
# identical in every wave, including replays and survival.
# A checkpoint stores a spawn cursor. Finish an in-progress pre-0.6.5 wave
# in the original order so regrouping cannot duplicate or skip an enemy.
const PREVIOUS_MORNING := {
	1: ["walker", "walker", "walker", "walker", "herbalist"],
	3: ["walker", "dog", "walker", "herbalist", "walker"],
	4: ["walker", "runner", "herbalist", "dog", "herbalist", "walker"],
	6: ["runner", "dog", "walker", "herbalist", "courier", "walker", "pilgrim"],
	8: ["pilgrim", "runner", "herbalist", "courier", "walker", "ferryman", "dog"],
	12: ["smith", "dog", "runner", "ferryman", "walker", "pilgrim", "courier"],
}
const FORMATIONS := {
	1: ["walker", "herbalist", "walker", "herbalist", "walker"],
	3: ["walker", "dog", "herbalist", "herbalist", "walker", "herbalist"],
	4: ["walker", "runner", "herbalist", "dog", "herbalist", "herbalist"],
	6: ["runner", "dog", "walker", "herbalist", "courier", "runner", "pilgrim"],
	8: ["pilgrim", "runner", "smith", "herbalist", "ferryman", "courier", "walker", "pilgrim", "dog", "ferryman"],
	12: ["smith", "dog", "runner", "ferryman", "walker", "pilgrim", "courier", "smith", "pilgrim", "ferryman"],
	16: ["courier", "shield", "runner", "herbalist", "ferryman", "dog", "pilgrim", "smith"],
	23: ["runner", "ferryman", "smith", "dog", "shield", "courier", "pilgrim", "armor", "walker"],
	29: ["pilgrim", "armor", "dog", "smith", "runner", "shield", "ferryman", "courier"],
	34: ["smith", "bear", "runner", "pilgrim", "ferryman", "shield", "courier", "armor", "dog", "smith"],
	43: ["armor", "runner", "shield", "bear", "ferryman", "smith", "courier", "pilgrim"],
	52: ["bear", "courier", "armor", "runner", "smith", "shield", "bear", "ferryman", "pilgrim"],
	61: ["shield", "armor", "bear", "runner", "smith", "bear", "courier", "ferryman"],
	70: ["armor", "bear", "runner", "shield", "bear", "courier", "smith"],
}


static func period_for(number: int) -> int:
	for index in range(PERIOD_START.size() - 1, 0, -1):
		if number >= PERIOD_START[index]:
			return index
	return 0


static func time_for(number: int) -> String:
	var minutes := (360 + MINUTES_PER_STAGE * (number - 1)) % 1440
	return "%02d:%02d" % [floori(minutes / 60.0), minutes % 60]


static func stage(number: int) -> Dictionary:
	number = clampi(number, 1, STAGES)
	var period := period_for(number)
	var time := time_for(number)
	var boss := boss_for_wave(number * WAVES)
	var kinds := _formation(_band(number)).duplicate()
	if not boss.is_empty():
		kinds.append(boss)
	var roster: Array[String] = []
	for kind: String in kinds:
		if kind not in roster:
			roster.append(kind)
	return {
		"time": time, "period": period, "name": time, "words": [], "boss": boss,
		"first": FIRST[period], "clear": CLEAR[period], "kinds": roster,
	}


static func boss_for_wave(wave: int, endless: bool = false) -> String:
	if wave < 1 or wave % WAVES != 0:
		return ""
	var number := ceili(wave / float(WAVES))
	if endless:
		return BOSSES[(number - 1) % BOSSES.size()]
	if number <= 1 or number > STAGES or (number - 1) % STAGES_PER_HOUR != 0:
		return ""
	return BOSSES[floori((number - 1) / float(STAGES_PER_HOUR)) - 1]


# Difficulty and roster changes still happen at the original 20-minute marks.
# Each pair of 10-minute slots shares its five wave sizes.
static func _band(slot: int) -> int:
	return ceili(slot / 2.0)


static func _band_wave(wave: int) -> int:
	return (_band(ceili(wave / float(WAVES))) - 1) * WAVES + (wave - 1) % WAVES + 1


static func _formation(number: int, previous := false) -> Array:
	var start := 1
	for threshold: int in FORMATIONS:
		if threshold > number:
			break
		start = threshold
	return PREVIOUS_MORNING[start] if previous and PREVIOUS_MORNING.has(start) else FORMATIONS[start]


static func enemy_count(wave: int, endless: bool = false) -> int:
	if wave <= 0 or (not endless and wave > STAGES * WAVES):
		return 0
	if endless:
		return 100 + wave
	var period := period_for(ceili(wave / float(WAVES)))
	var start := _band(PERIOD_START[period])
	var end := _band(PERIOD_START[period + 1]) - 1 if period + 1 < PERIOD_START.size() else _band(STAGES)
	var fraction := float(_band_wave(wave) - (start - 1) * WAVES - 1) / ((end - start + 1) * WAVES - 1)
	return roundi(lerpf(COUNTS[period][0], COUNTS[period][1], fraction))


# A missing rhythm seed identifies saves made through 0.6.5.
const OLD_TIMING := -1


static func schedule(wave: int, endless := false, legacy_order := false,
		previous_formation := false, rhythm_seed := 0) -> Array:
	var count := enemy_count(wave, endless)
	if count <= 0:
		return []
	var slot := STAGES if endless else ceili(wave / float(WAVES))
	var period := period_for(slot)
	var number := _band(slot)
	# Keep the original rotation and random seed for checkpoints. Give inserted
	# slots a distinct rotation and rhythm without changing their difficulty.
	var source_wave := wave if endless else _band_wave(wave)
	var inserted := not endless and slot % 2 == 0
	var rotation := source_wave + (2 if inserted else 0)
	var previous := legacy_order or previous_formation
	var formation := _formation(number, previous)
	var boss := boss_for_wave(wave, endless)
	var entries := []
	var spacing := clampf(3.2 - (number - 1) * 0.23, 1.5, 3.2) if number < 16 else 1.05
	# Leave time for the extra hits on herbalists before the first bow purchase.
	if number < 3 and not previous:
		spacing += 0.55
	if number >= 34:
		spacing = maxf(0.56, 1.10 - (number - 34) * 0.016)
	# Boss escorts group up as the day progresses.
	if period == 2:
		spacing *= 0.89
	if not boss.is_empty():
		spacing *= float({37: 0.46, 40: 0.65, 43: 0.8, 52: 0.75, 58: 0.82, 64: 0.88, 67: 0.90}.get(number, 1.0))
	if slot == STAGES:
		spacing = 0.52 if wave == STAGES * WAVES and not endless else 0.59
	for index in count:
		var kind: String = formation[(index + rotation - 1) % formation.size()]
		if index == 0 and not boss.is_empty():
			kind = boss
		# Keep the original time grid for saves whose spawn cursor refers to it.
		var delay := spacing * index
		if number > 7:
			delay -= (index % 4) * spacing * 0.4
		entries.append([delay, kind, SPECS[kind].hp])
	var early := not endless and wave <= EARLY_WAVES
	if not previous and rhythm_seed != OLD_TIMING:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([-wave if inserted else source_wave, endless, rhythm_seed])
		var duration := float(entries.back()[0])
		if early:
			duration = (count - 5) * spacing + 1.0
			if number < 3:
				duration += 2.0
		if early and rng.randf() < 0.6:
			_morning_rush(entries, duration, rng)
		else:
			_vary_intervals(entries, duration, rng, early and wave > 1)
	elif early and not legacy_order:
		_group_early_wave(entries, spacing)
	return entries


# Mix short runs with spread-out approaches. Scale the gaps together so a rush
# changes when the pressure lands without shortening the entire encounter.
static func _vary_intervals(entries: Array, duration: float, rng: RandomNumberGenerator, quick_start: bool) -> void:
	var elapsed := 0.0
	var tight := rng.randf() < 0.5 or quick_start
	var remaining := 0
	for i in range(1, entries.size()):
		if remaining == 0:
			remaining = rng.randi_range(1, 5) if tight else rng.randi_range(1, 4)
		if quick_start and tight:
			elapsed += rng.randf_range(0.10, 0.21)
		else:
			elapsed += rng.randf_range(0.19, 0.55) if tight else rng.randf_range(0.94, 1.95)
		entries[i][0] = elapsed
		remaining -= 1
		if remaining == 0:
			tight = not tight
			quick_start = false
	for i in range(1, entries.size()):
		entries[i][0] *= duration / elapsed


# In short waves, keep enough enemies together for both starting towers to
# engage. The group can arrive mid-wave, with up to three stragglers behind it.
static func _morning_rush(entries: Array, duration: float, rng: RandomNumberGenerator) -> void:
	var size := rng.randi_range(5, 7)
	var end := entries.size() - rng.randi_range(0, mini(3, entries.size() - size - 1))
	var first := end - size
	var travel := rng.randf_range(0.48, 0.62)
	var gap := rng.randf_range(0.18, 0.34)
	# Reserve the close group's time and spread the rest over the other gaps.
	var outside := (duration - gap * (size - 1)) / (entries.size() - size)
	var elapsed := 0.0
	for i in range(1, entries.size()):
		if i > first and i < end:
			elapsed += gap
		else:
			elapsed += outside
		entries[i][0] = elapsed
		if i >= first and i < end:
			var speed := float(SPECS[entries[i][1]].speed)
			entries[i][0] += travel / float(SPECS.herbalist.speed) - travel / speed
		elif i < entries.size() - 1:
			entries[i][0] += outside * rng.randf_range(-0.35, 0.35)
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


# Only for in-progress saves through 0.6.5.
# Let the last seven reach the middle of the road together. Faster enemies
# leave later, so they catch up to the walkers instead of running past alone.
static func _group_early_wave(entries: Array, spacing: float) -> void:
	const PACK := 7
	const TRAVEL := 0.56
	var first := entries.size() - PACK
	var arrival := (first + 1.5) * spacing + TRAVEL / float(SPECS.herbalist.speed)
	for index in range(first, entries.size()):
		var row: Array = entries[index]
		var speed := float(SPECS[row[1]].speed)
		row[0] = arrival + (index - first) * 0.30 - TRAVEL / speed
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
