class_name DefenseBattle
extends RefCounted
## Deterministic single-lane simulation. Cadence and flight use the real-time clock.

const Course = preload("res://game/course.gd")
const INTRO_WAVES: Array[int] = [5, 5, 5, 7, 7, 7, 10, 10, 10, 10]
const INTRO_TOTAL := 76
const EXTENDED_STAGE_WAVES := 5
const MAX_TRAPS_PER_WAVE := 2
const REPAIR_BETWEEN_WAVES := 2
const SPAWN_REACH := 1.02
const FIRST_SPAWN_REACH := 0.695
const BARRICADE_X := 0.18
const BARRICADE_SLOW_END := 0.055
const BARRICADE_MAX_HP := 8
const BARRICADE_REPAIR_COST := 12
const BARRICADE_SLOW_MULTIPLIER := 0.50
const MAX_RATE_RANK := 5
const MAX_EXTRA_PROJECTILES := 3
const RATE_MULTIPLIER_PER_RANK := 0.91
const DAMAGE_EPSILON := 0.00001
const BRANCHES := ["power", "range", "rate", "projectiles", "capacity"]
const RANGED_WEAPONS := ["crossbow", "bow", "sling"]
const TRAP_RADIUS := 0.13
const TRAP_SPEED_MULTIPLIER := 0.50
const WEAPON_SPECS := {
	"bow": {"damage": 1.15, "power_step": 0.30, "reach": 0.52, "range_step": 0.025, "flight": 0.55, "cadence": 1.24, "reload": 4, "capacity_step": 4},
	"sling": {"damage": 0.68, "power_step": 0.25, "reach": 0.38, "range_step": 0.025, "flight": 0.48, "cadence": 1.11, "reload": 4, "capacity_step": 4},
	"crossbow": {"damage": 3.05, "power_step": 0.36, "reach": 0.68, "range_step": 0.028, "flight": 0.66, "cadence": 1.78, "reload": 2, "capacity_step": 2, "unlock_cost": 24},
	"trap": {"damage": 3.0, "power_step": 0.0, "reach": 0.35, "range_step": 0.0},
}
const BOSS_ROTATION := ["boss", "banshee", "matriarch", "warden", "staglord"]
const ENEMY_SPECS := {
	"walker": {"name": "일반 좀비", "speed": 0.029, "loot": 3, "breach": 1},
	"runner": {"name": "질주 좀비", "speed": 0.042, "loot": 5, "breach": 1},
	"armor": {"name": "철갑병", "speed": 0.023, "loot": 7, "breach": 2},
	"dog": {"name": "개 좀비", "speed": 0.055, "loot": 3, "breach": 1},
	"shield": {"name": "나무 방패병", "speed": 0.021, "loot": 8, "breach": 2},
	"bear": {"name": "곰 좀비", "speed": 0.033, "loot": 12, "breach": 4},
	"courier": {"name": "전령", "speed": 0.045, "loot": 5, "breach": 1},
	"herbalist": {"name": "약초꾼", "speed": 0.028, "loot": 3, "breach": 1},
	"smith": {"name": "대장장이", "speed": 0.024, "loot": 7, "breach": 2},
	"ferryman": {"name": "늪지 뱃사공", "speed": 0.030, "loot": 5, "breach": 2},
	"pilgrim": {"name": "순례자", "speed": 0.026, "loot": 4, "breach": 1},
	"boss": {"name": "보스 좀비", "speed": 0.017, "loot": 30, "breach": 6, "hp_scale": 1.0, "light_damage": 0.63},
	"banshee": {"name": "종지기", "speed": 0.022, "loot": 30, "breach": 7, "hp_scale": 1.08, "light_damage": 0.66},
	"matriarch": {"name": "포자 여왕", "speed": 0.016, "loot": 30, "breach": 8, "hp_scale": 1.18, "light_damage": 0.68},
	"warden": {"name": "철문 간수장", "speed": 0.014, "loot": 30, "breach": 9, "hp_scale": 1.25, "light_damage": 0.58},
	"staglord": {"name": "녹각 군주", "speed": 0.020, "loot": 30, "breach": 10, "hp_scale": 1.42, "light_damage": 0.64},
}
# Entries are [wave time, kind, HP]. Only the first enemy spawns closer to the wall.
const WAVE_SCHEDULES := [
	[
		[0.0, "walker", 2],
		[6.5, "walker", 2],
		[12.0, "herbalist", 2],
		[17.0, "runner", 2],
		[22.0, "walker", 2],
		[23.3, "walker", 2],
		[28.0, "walker", 2],
		[29.4, "walker", 2],
		[31.0, "courier", 2],
		[36.0, "walker", 2],
		[37.4, "walker", 2],
		[38.8, "walker", 2],
	],
	[
		[0.0, "walker", 3],
		[3.0, "armor", 5],
		[7.0, "runner", 2],
		[11.0, "walker", 3],
		[11.8, "walker", 3],
		[12.2, "walker", 3],
		[12.6, "walker", 3],
		[13.4, "walker", 3],
		[17.5, "smith", 5],
		[21.5, "runner", 2],
		[23.0, "dog", 1],
		[23.4, "dog", 1],
		[28.0, "walker", 3],
		[29.0, "pilgrim", 3],
		[30.0, "walker", 3],
		[33.5, "armor", 5],
		[37.0, "runner", 2],
		[38.2, "walker", 3],
		[39.4, "walker", 3],
		[44.0, "armor", 5],
	],
	[
		[0.0, "walker", 4],
		[2.5, "armor", 7],
		[5.0, "runner", 3],
		[8.0, "runner", 3],
		[12.0, "walker", 4],
		[12.6, "walker", 4],
		[13.2, "walker", 4],
		[13.8, "walker", 4],
		[14.4, "walker", 4],
		[14.8, "dog", 1],
		[20.0, "armor", 7],
		[21.3, "courier", 3],
		[24.0, "runner", 3],
		[25.0, "ferryman", 4],
		[29.0, "walker", 4],
		[29.5, "walker", 4],
		[29.75, "dog", 1],
		[30.0, "walker", 4],
		[30.5, "walker", 4],
		[31.0, "walker", 4],
		[31.4, "walker", 4],
		[37.0, "armor", 8],
		[38.4, "shield", 7],
		[43.0, "runner", 4],
		[44.0, "runner", 4],
		[50.0, "armor", 8],
		[51.0, "armor", 8],
	],
]
const LATE_BASE_COUNTS := [24, 24, 24, 24, 26, 26, 27, 28, 28, 28, 30, 30]
const HORDE_GROUP_SIZE := 6
const HORDE_SPACING := 0.72
const LATE_GROUPS := [
	["walker", "dog", "herbalist", "walker", "shield", "pilgrim"],
	["runner", "pilgrim", "bear", "walker", "smith", "dog"],
	["herbalist", "shield", "walker", "courier", "ferryman", "walker"],
	["armor", "dog", "runner", "herbalist", "bear", "walker"],
	["walker", "courier", "shield", "pilgrim", "dog", "ferryman"],
]
const WAVE_CLEAR_COINS := [26, 30, 36, 40, 50, 42, 44, 46, 48, 60, 52, 54, 56, 58, 72]

var phase: String = "ready"
var wave: int = 0
var coins: int = 0
var wall_hp: int = 16
var max_wall_hp: int = 16
var barricade_hp: int = BARRICADE_MAX_HP
var kills: int = 0
var study_level: int = 1
var xp: int = 0
var upgrade_points: int = 0
var enemies: Array[Dictionary] = []
var traps: Dictionary = {}
var trap_uses: Dictionary = {}
var weapons: Dictionary = {
	"bow": {"level": 1, "power": 0, "range": 0, "rate": 0, "projectiles": 0, "capacity": 0, "ammo": 6, "ammo_capacity": 12},
	"sling": {"level": 1, "power": 0, "range": 0, "rate": 0, "projectiles": 0, "capacity": 0, "ammo": 4, "ammo_capacity": 10},
	"crossbow": {"level": 0, "power": 0, "range": 0, "rate": 0, "projectiles": 0, "capacity": 0, "ammo": 0, "ammo_capacity": 6},
	"trap": {"level": 1, "power": 0, "range": 0, "rate": 0, "projectiles": 0, "capacity": 0, "ammo": 0, "ammo_capacity": 0},
}

var _elapsed: float = 0.0
var _spawn_index: int = 0
var _active_schedule: Array = []
var _next_id: int = 1
var _next_shot_id: int = 1
var _events: Array[Dictionary] = []
var _projectiles: Array[Dictionary] = []
var _cooldowns: Dictionary = {}
var _cooldown_lengths: Dictionary = {}


func begin_next_wave() -> bool:
	if phase not in ["ready", "intermission"] or wave >= total_waves():
		return false
	wave += 1
	phase = "wave"
	_active_schedule = WAVE_SCHEDULES[wave - 1] if wave <= WAVE_SCHEDULES.size() else _build_late_schedule(wave)
	_elapsed = 0.0
	_spawn_index = 0
	traps.clear()
	trap_uses.clear()
	_projectiles.clear()
	_cooldowns.clear()
	_cooldown_lengths.clear()
	_events.append({"type": "wave_start", "wave": wave, "stage": stage_number(), "stage_wave": stage_wave()})
	_spawn_due()
	return true


func begin_next_stage() -> bool:
	if phase != "stage_clear" or wave >= total_waves():
		return false
	phase = "intermission"
	return begin_next_wave()


static func stage_count() -> int:
	return Course.data["stages"].size()


static func waves_in_stage(stage: int) -> int:
	return INTRO_WAVES[stage - 1] if stage <= INTRO_WAVES.size() else EXTENDED_STAGE_WAVES


static func total_waves() -> int:
	if stage_count() >= INTRO_WAVES.size():
		return INTRO_TOTAL + (stage_count() - INTRO_WAVES.size()) * EXTENDED_STAGE_WAVES
	var total := 0
	for index in stage_count():
		total += INTRO_WAVES[index]
	return total


static func stage_for_wave(global_wave: int) -> int:
	var remaining := clampi(global_wave, 1, total_waves())
	if remaining > INTRO_TOTAL:
		return INTRO_WAVES.size() + ceili(float(remaining - INTRO_TOTAL) / EXTENDED_STAGE_WAVES)
	for index in INTRO_WAVES.size():
		if remaining <= INTRO_WAVES[index]:
			return index + 1
		remaining -= INTRO_WAVES[index]
	return stage_count()


static func stage_wave_for_wave(global_wave: int) -> int:
	var remaining := clampi(global_wave, 0, total_waves())
	if remaining > INTRO_TOTAL:
		return 1 + (remaining - INTRO_TOTAL - 1) % EXTENDED_STAGE_WAVES
	for count in INTRO_WAVES:
		if remaining <= count:
			return remaining
		remaining -= count
	return 0


static func is_boss_wave(global_wave: int) -> bool:
	var local := stage_wave_for_wave(global_wave)
	return local > 0 and local % 5 == 0


static func is_boss_kind(kind: String) -> bool:
	return boss_tier(kind) > 0


## The renderer uses the same tier as the campaign's encounter order.
static func boss_tier(kind: String) -> int:
	return BOSS_ROTATION.find(kind) + 1


static func enemy_name(kind: String) -> String:
	return str(ENEMY_SPECS[kind]["name"]) if ENEMY_SPECS.has(kind) else kind


## Use stage-local fifths so resuming a checkpoint yields the same boss.
static func boss_kind_for_wave(global_wave: int) -> String:
	if not is_boss_wave(global_wave) or global_wave > total_waves():
		return ""
	var encounter := floori(stage_wave_for_wave(global_wave) / 5.0)
	var previous := stage_for_wave(global_wave) - 1
	for stage_index in mini(previous, INTRO_WAVES.size()):
		encounter += floori(INTRO_WAVES[stage_index] / 5.0)
	encounter += maxi(0, previous - INTRO_WAVES.size())
	return BOSS_ROTATION[(encounter - 1) % BOSS_ROTATION.size()]


func stage_number() -> int:
	return stage_for_wave(wave)


func stage_wave() -> int:
	return stage_wave_for_wave(wave)


func stage_limit() -> int:
	return waves_in_stage(stage_number())


static func _difficulty_rank(global_wave: int) -> int:
	if global_wave <= 5:
		return maxi(1, global_wave)
	# Preserve the tutorial and stretch the difficulty ramp over the campaign.
	return 5 + floori(float(mini(global_wave, INTRO_TOTAL) - 5) * 10.0 / float(INTRO_TOTAL - 5))


func step(dt: float, projectile_dt: float = -1.0) -> void:
	if phase != "wave":
		return
	var simulation_time: float = maxf(0.0, dt)
	var flight_time: float = maxf(0.0, projectile_dt) if projectile_dt >= 0.0 else simulation_time
	var slices: int = maxi(1, ceili(maxf(simulation_time, flight_time) * 20.0))
	var movement_slice: float = simulation_time / slices
	var flight_slice: float = flight_time / slices
	for _slice in range(slices):
		_elapsed += movement_slice
		_advance_projectiles(flight_slice)
		_move_enemies(movement_slice)
		if wall_hp <= 0:
			phase = "lost"
			_projectiles.clear()
			traps.clear()
			_events.append({"type": "lost", "wave": wave, "wall_hp": wall_hp})
			return
		_spawn_due()
		if _spawn_index >= _schedule().size() and enemies.is_empty():
			_finish_wave()
			return
		_fire_ready_weapons(flight_slice)


func remaining_enemies() -> int:
	if phase != "wave":
		return 0
	return enemies.size() + (_schedule().size() - _spawn_index)


## All kinds scheduled in this wave, including later groups yet to spawn.
func wave_enemy_kinds() -> Array[String]:
	var kinds: Array[String] = []
	for entry: Array in _active_schedule:
		var kind: String = entry[1]
		if kind not in kinds:
			kinds.append(kind)
	return kinds


## The battlefield reads the timing of active shots. It does not modify these records.
func projectiles_in_flight() -> Array[Dictionary]:
	return _projectiles


func get_cost(weapon: String) -> int:
	if not weapons.has(weapon) or int(weapons[weapon]["level"]) != 0:
		return -1
	return int(WEAPON_SPECS[weapon].get("unlock_cost", -1))


func purchase(weapon: String, branch: String) -> bool:
	if phase not in ["ready", "intermission"] or branch != "unlock":
		return false
	var cost: int = get_cost(weapon)
	if cost < 0 or coins < cost:
		return false
	var current: Dictionary = weapons[weapon]
	coins -= cost
	current["level"] = 1
	current["ammo"] = 1
	_events.append({"type": "purchase", "weapon": weapon, "branch": branch, "level": 1, "cost": cost})
	return true


func xp_needed() -> int:
	return 3 + (study_level - 1) * 2


func award_study_xp(amount: int = 1) -> bool:
	if amount <= 0 or phase in ["won", "lost"]:
		return false
	xp += amount
	var leveled: bool = false
	while xp >= xp_needed():
		xp -= xp_needed()
		study_level += 1
		upgrade_points += 1
		leveled = true
		_events.append({
			"type": "level_up", "level": study_level, "study_level": study_level,
			"upgrade_points": upgrade_points, "xp": xp, "xp_needed": xp_needed(),
		})
	return leveled


func can_upgrade_weapon(weapon: String, branch: String = "") -> bool:
	if weapon not in RANGED_WEAPONS or phase in ["won", "lost"] or upgrade_points <= 0:
		return false
	var state: Dictionary = weapons[weapon]
	if int(state["level"]) <= 0:
		return false
	match branch:
		"range":
			return weapon_reach(weapon) < SPAWN_REACH
		"rate":
			return int(state["rate"]) < MAX_RATE_RANK
		"projectiles":
			return int(state["projectiles"]) < MAX_EXTRA_PROJECTILES
		"", "power", "capacity":
			# Power and capacity keep every acquired weapon eligible even after
			# the three bounded stats reach their useful limits.
			return true
		_:
			return false


func upgrade_weapon(weapon: String, branch: String) -> bool:
	if branch not in BRANCHES or not can_upgrade_weapon(weapon, branch):
		return false
	var state: Dictionary = weapons[weapon]
	var level: int = int(state["level"])
	upgrade_points -= 1
	state["level"] = level + 1
	state[branch] = int(state[branch]) + 1
	if branch == "capacity":
		state["ammo_capacity"] = int(state["ammo_capacity"]) + ammo_capacity_bonus(weapon)
	_events.append({"type": "upgrade", "weapon": weapon, "branch": branch, "level": level + 1})
	return true


## Effective normalized combat reach and the preview for spending one range rank.
func weapon_reach(weapon: String) -> float:
	if not weapons.has(weapon):
		return 0.0
	return _reach_at_rank(weapon, int(weapons[weapon]["range"]))


func next_weapon_reach(weapon: String) -> float:
	if not weapons.has(weapon):
		return 0.0
	return _reach_at_rank(weapon, int(weapons[weapon]["range"]) + 1)


## Unmitigated damage of a primary projectile. Foes may have armor of their own.
func weapon_damage(weapon: String) -> float:
	if not weapons.has(weapon):
		return 0.0
	return _damage_at_rank(weapon, int(weapons[weapon]["power"]))


func next_weapon_damage(weapon: String) -> float:
	if not weapons.has(weapon):
		return 0.0
	return _damage_at_rank(weapon, int(weapons[weapon]["power"]) + 1)


## Fill fraction for an acquired weapon's current firing interval, regardless of ammo.
func weapon_cooldown_progress(weapon: String) -> float:
	if weapon not in RANGED_WEAPONS or int(weapons[weapon]["level"]) <= 0:
		return 0.0
	var remaining := float(_cooldowns.get(weapon, 0.0))
	if phase != "wave" or remaining <= 0.00001:
		return 1.0
	var duration := float(_cooldown_lengths[weapon])
	return clampf(1.0 - remaining / duration, 0.0, 1.0)


## Magazine-size addition for the next successful capacity upgrade, not an ammo grant.
func ammo_capacity_bonus(weapon: String) -> int:
	if weapon not in RANGED_WEAPONS:
		return 0
	return int(WEAPON_SPECS[weapon]["capacity_step"])


func reload_preview(weapon: String) -> int:
	if weapon not in RANGED_WEAPONS or phase in ["won", "lost"]:
		return 0
	var state: Dictionary = weapons[weapon]
	if int(state["level"]) <= 0:
		return 0
	var missing: int = int(state["ammo_capacity"]) - int(state["ammo"])
	return clampi(missing, 0, int(WEAPON_SPECS[weapon]["reload"]))


func reload_weapon(weapon: String) -> int:
	var added: int = reload_preview(weapon)
	if added <= 0:
		return 0
	var state: Dictionary = weapons[weapon]
	var before: int = int(state["ammo"])
	state["ammo"] = before + added
	if before == 0:
		_cooldowns[weapon] = 0.0
	_events.append({"type": "ammo_reloaded", "weapon": weapon, "added": added, "ammo": state["ammo"]})
	return added


func barricade_repair_cost() -> int:
	var missing_hp: int = clampi(BARRICADE_MAX_HP - barricade_hp, 0, BARRICADE_MAX_HP)
	return ceili(float(missing_hp * BARRICADE_REPAIR_COST) / float(BARRICADE_MAX_HP))


func repair_barricade() -> bool:
	var cost: int = barricade_repair_cost()
	if phase not in ["wave", "intermission", "stage_clear"] or cost == 0 or coins < cost:
		return false
	coins -= cost
	barricade_hp = BARRICADE_MAX_HP
	_events.append({
		"type": "barricade_repaired", "x": BARRICADE_X, "hp": barricade_hp,
		"max_hp": BARRICADE_MAX_HP, "cost": cost,
	})
	return true


func has_target(weapon: String, lane: int) -> bool:
	if not _legal_fire(weapon, lane):
		return false
	if weapon == "trap":
		return _can_place_trap()
	return not _preferred_target(weapon).is_empty()


func strike(weapon: String, lane: int) -> bool:
	if weapon != "trap" or not _legal_fire(weapon, lane) or not _can_place_trap():
		return false
	var x: float = weapon_reach(weapon)
	trap_uses[lane] = int(trap_uses.get(lane, 0)) + 1
	traps[lane] = {"x": x}
	_events.append({"type": "trap_set", "weapon": weapon, "lane": lane, "x": x})
	return true


func trap_lanes() -> Array:
	return traps.keys()


func drain_events() -> Array[Dictionary]:
	var batch: Array[Dictionary] = _events
	_events = []
	return batch


func _legal_fire(weapon: String, lane: int) -> bool:
	return phase == "wave" and lane == 0 and weapons.has(weapon) and int(weapons[weapon]["level"]) > 0


func _can_place_trap() -> bool:
	return not traps.has(0) and int(trap_uses.get(0, 0)) < MAX_TRAPS_PER_WAVE


func _reach_at_rank(weapon: String, rank: int) -> float:
	var spec: Dictionary = WEAPON_SPECS[weapon]
	return minf(SPAWN_REACH, float(spec["reach"]) + rank * float(spec["range_step"]))


func _damage_at_rank(weapon: String, rank: int) -> float:
	var spec: Dictionary = WEAPON_SPECS[weapon]
	return float(spec["damage"]) + rank * float(spec["power_step"])


func _fire_ready_weapons(dt: float) -> void:
	for weapon: String in RANGED_WEAPONS:
		var state: Dictionary = weapons[weapon]
		var cooldown: float = maxf(0.0, float(_cooldowns.get(weapon, 0.0)) - dt)
		_cooldowns[weapon] = cooldown
		if cooldown > 0.00001 or int(state["level"]) <= 0 or int(state["ammo"]) <= 0:
			continue
		var primary: Dictionary = _preferred_target(weapon)
		if primary.is_empty():
			continue
		state["ammo"] = int(state["ammo"]) - 1
		var interval := float(WEAPON_SPECS[weapon]["cadence"]) * pow(RATE_MULTIPLIER_PER_RANK, float(state["rate"]))
		_cooldowns[weapon] = interval
		# Keep the interval that actually began if a rate upgrade occurs mid-cycle.
		_cooldown_lengths[weapon] = interval
		var salvo_size: int = 1 + int(state["projectiles"])
		var selected: Dictionary = {}
		for index in range(salvo_size):
			var target: Dictionary = primary if index == 0 else _preferred_target(weapon, selected)
			if target.is_empty():
				target = _preferred_target(weapon)
			if target.is_empty():
				# A volley still visibly launches its extra projectile, and may
				# retarget it at impact if the first projectile already killed.
				target = primary
			var enemy_id: int = int(target["id"])
			selected[enemy_id] = true
			var flight: float = float(WEAPON_SPECS[weapon]["flight"]) + index * 0.035
			var payload: Dictionary = {
				"type": "fire", "weapon": weapon, "lane": 0, "x": float(target["x"]),
				"enemy_id": enemy_id, "flight": flight, "shot_id": _next_shot_id,
				"salvo_index": index, "salvo_size": salvo_size,
			}
			_next_shot_id += 1
			_events.append(payload)
			var shot: Dictionary = payload.duplicate()
			shot["remaining"] = flight
			var extra_scale: float = 1.0 if index == 0 else 0.60 - (index - 1) * 0.10
			shot["raw_damage"] = weapon_damage(weapon) * extra_scale
			_projectiles.append(shot)


func _preferred_target(weapon: String, excluded: Dictionary = {}) -> Dictionary:
	var reach: float = weapon_reach(weapon)
	var closest: Dictionary = {}
	var best_armored: Dictionary = {}
	var best_boss: Dictionary = {}
	for enemy: Dictionary in enemies:
		var x: float = float(enemy["x"])
		if x > reach or excluded.has(int(enemy["id"])) or float(enemy["hp"]) <= _incoming_damage(enemy) + DAMAGE_EPSILON:
			continue
		if closest.is_empty() or x < float(closest["x"]):
			closest = enemy
		if weapon != "crossbow":
			continue
		if is_boss_kind(enemy["kind"]) and (best_boss.is_empty() or x < float(best_boss["x"])):
			best_boss = enemy
		if enemy["kind"] in ["armor", "shield", "smith"] and (best_armored.is_empty() or x < float(best_armored["x"])):
			best_armored = enemy
	if not best_boss.is_empty():
		return best_boss
	if not best_armored.is_empty():
		return best_armored
	return closest


func _incoming_damage(enemy: Dictionary) -> float:
	var amount: float = 0.0
	for shot: Dictionary in _projectiles:
		if int(enemy["id"]) != int(shot["enemy_id"]):
			continue
		amount += _damage_for(str(enemy["kind"]), str(shot["weapon"]), float(shot["raw_damage"]))
	return amount


func _schedule() -> Array:
	return _active_schedule


func _build_late_schedule(wave_number: int) -> Array:
	var rank := _difficulty_rank(wave_number)
	var count: int = LATE_BASE_COUNTS[rank - WAVE_SCHEDULES.size() - 1]
	var boss_kind := boss_kind_for_wave(wave_number)
	var schedule: Array = []
	var group_interval: float = 14.5 - (rank - 4) * 0.15
	for index in range(count):
		var group := floori(float(index) / HORDE_GROUP_SIZE)
		var slot := index % HORDE_GROUP_SIZE
		var pattern: Array = LATE_GROUPS[(group + wave_number - 4) % LATE_GROUPS.size()]
		var kind: String = "walker" if index == 0 else str(pattern[slot])
		var time: float = group * group_interval + slot * HORDE_SPACING
		if not boss_kind.is_empty() and index == count - 1:
			kind = boss_kind
			# Give a distinct beat between the escorts and the boss entering.
			time = maxf(time, float(schedule.back()[0]) + 4.5)
		var hp := _late_enemy_hp(kind, rank)
		if kind == boss_kind:
			var base_hp := 32 + (mini(stage_for_wave(wave_number), 15) - 1) * 5 + (10 if stage_wave_for_wave(wave_number) == 10 else 0)
			hp = roundi(base_hp * float(ENEMY_SPECS[kind]["hp_scale"]))
		schedule.append([time, kind, hp])
	# Fill gaps between existing escorts without delaying the last spawn or the boss beat.
	var extras := 3 if count == 24 else (5 if count >= 30 else 4)
	var groups := ceili(float(count) / HORDE_GROUP_SIZE)
	var escorts := count - (0 if boss_kind.is_empty() else 1)
	for group in range(groups - 1, -1, -1):
		var start := group * HORDE_GROUP_SIZE
		var slots := mini(escorts - start, HORDE_GROUP_SIZE)
		if slots < 2:
			continue
		var anchor := start + mini((wave_number + group) % 3, slots - 2)
		var next_kind: String = schedule[anchor + 1][1]
		var kind := "walker" if (group + wave_number) % 3 == 0 and next_kind in ["walker", "armor", "shield"] else "dog"
		var time: float = float(schedule[anchor][0]) + HORDE_SPACING * 0.5
		schedule.insert(anchor + 1, [time, kind, _late_enemy_hp(kind, rank)])
		extras -= 1
		if extras == 0:
			break
	return schedule


func _late_enemy_hp(kind: String, wave_number: int) -> int:
	match kind:
		"dog":
			return 1 if wave_number < 7 else 2
		"runner", "courier":
			return 3 + floori((wave_number - 4) / 3.0)
		"armor":
			return 8 + wave_number - 4
		"shield", "smith":
			return 6 + floori((wave_number - 4) / 2.0)
		"bear":
			return 11 + wave_number - 4
		_:
			return 4 + floori((wave_number - 3) / 2.0)


func _spawn_due() -> void:
	var schedule: Array = _schedule()
	while _spawn_index < schedule.size() and float(schedule[_spawn_index][0]) <= _elapsed + 0.00001:
		var entry: Array = schedule[_spawn_index]
		var hp: float = float(entry[2])
		var spawn_x: float = FIRST_SPAWN_REACH if _spawn_index == 0 else SPAWN_REACH
		var enemy: Dictionary = {
			"id": _next_id, "kind": str(entry[1]), "lane": 0, "x": spawn_x,
			"hp": hp, "max_hp": hp, "stun": 0.0, "trap_slow": 0.0,
		}
		enemies.append(enemy)
		_events.append({
			"type": "spawn", "kind": enemy["kind"], "lane": enemy["lane"], "x": spawn_x,
			"enemy_id": _next_id, "hp": hp, "max_hp": hp, "wave": wave, "stage": stage_number(), "stage_wave": stage_wave(),
		})
		_next_id += 1
		_spawn_index += 1


func _move_enemies(dt: float) -> void:
	var crossed: Array[int] = []
	var triggered: bool = false
	var trap_x: float = float(traps[0]["x"]) if traps.has(0) else -1.0
	var wave_speed_multiplier: float = 1.0 + maxi(0, _difficulty_rank(wave) - 10) * 0.02
	for enemy: Dictionary in enemies:
		var kind: String = str(enemy["kind"])
		var rest: float = float(enemy["stun"])
		var trap_slow := float(enemy.get("trap_slow", 0.0))
		var travel_time: float = maxf(0.0, dt - rest)
		var slowed_time := minf(travel_time, maxf(0.0, trap_slow - minf(dt, rest)))
		var speed: float = float(ENEMY_SPECS[kind]["speed"]) * wave_speed_multiplier
		var original: float = float(enemy["x"])
		enemy["stun"] = maxf(0.0, rest - dt)
		enemy["trap_slow"] = maxf(0.0, trap_slow - dt)
		var x: float = original - speed * ((travel_time - slowed_time) + slowed_time * TRAP_SPEED_MULTIPLIER)
		if trap_x >= 0.0 and original >= trap_x and x < trap_x:
			triggered = true
			x = trap_x
		else:
			var slow_end := _move_through_barricade(enemy, original, speed * TRAP_SPEED_MULTIPLIER, slowed_time)
			x = _move_through_barricade(enemy, slow_end, speed, travel_time - slowed_time)
		enemy["x"] = x
		if x <= 0.0:
			crossed.append(int(enemy["id"]))
	if triggered:
		_trigger_trap(0, trap_x)
	for id: int in crossed:
		var enemy: Dictionary = _enemy_with_id(id)
		if enemy.is_empty():
			continue
		var lane: int = int(enemy["lane"])
		var kind: String = str(enemy["kind"])
		var damage: int = int(ENEMY_SPECS[kind]["breach"])
		wall_hp = maxi(0, wall_hp - damage)
		enemies.erase(enemy)
		_events.append({"type": "breach", "lane": lane, "kind": kind, "damage": damage, "wall_hp": wall_hp})


func _move_through_barricade(enemy: Dictionary, x: float, speed: float, travel_time: float) -> float:
	if travel_time <= 0.0:
		return x
	if x >= BARRICADE_X and x - speed * travel_time <= BARRICADE_X:
		travel_time -= (x - BARRICADE_X) / speed
		x = BARRICADE_X
		# Crossing is consumed even when broken. Repair should not deal retroactive
		# damage behind the gate or let the same enemy damage it twice.
		if not bool(enemy.get("barricade_crossed", false)):
			enemy["barricade_crossed"] = true
			if barricade_hp > 0:
				_damage_barricade(int(ENEMY_SPECS[str(enemy["kind"])]["breach"]), int(enemy["id"]))
	if barricade_hp > 0 and x <= BARRICADE_X and x > BARRICADE_SLOW_END:
		var slow_speed: float = speed * BARRICADE_SLOW_MULTIPLIER
		var slowed_time: float = minf(travel_time, (x - BARRICADE_SLOW_END) / slow_speed)
		x -= slow_speed * slowed_time
		travel_time -= slowed_time
	return x - speed * travel_time


func _damage_barricade(damage: int, enemy_id: int = -1) -> void:
	var applied: int = mini(barricade_hp, damage)
	barricade_hp -= applied
	_events.append({
		"type": "barricade_hit", "x": BARRICADE_X, "hp": barricade_hp,
		"max_hp": BARRICADE_MAX_HP, "damage": applied, "enemy_id": enemy_id,
	})
	if barricade_hp <= 0:
		_events.append({"type": "barricade_broken", "x": BARRICADE_X, "hp": barricade_hp})


func _advance_projectiles(dt: float) -> void:
	var landed: Array[Dictionary] = []
	var flying: Array[Dictionary] = []
	for shot: Dictionary in _projectiles:
		shot["remaining"] = float(shot["remaining"]) - dt
		if float(shot["remaining"]) <= 0.00001:
			landed.append(shot)
		else:
			flying.append(shot)
	_projectiles = flying
	for shot: Dictionary in landed:
		_resolve_impact(shot)


func _resolve_impact(shot: Dictionary) -> void:
	var weapon: String = str(shot["weapon"])
	var primary: Dictionary = _enemy_with_id(int(shot["enemy_id"]))
	if primary.is_empty():
		primary = _nearby_enemy(float(shot["x"]))
	if not primary.is_empty():
		_apply_hit(primary, weapon, float(shot["raw_damage"]), shot)


func _trigger_trap(lane: int, x: float) -> void:
	traps.erase(lane)
	_events.append({"type": "trap_trigger", "weapon": "trap", "lane": lane, "x": x})
	var victims: Array[Dictionary] = []
	for enemy: Dictionary in enemies:
		var distance: float = absf(float(enemy["x"]) - x)
		if distance <= TRAP_RADIUS:
			victims.append(enemy)
	for victim: Dictionary in victims:
		_apply_hit(victim, "trap", weapon_damage("trap"))


func _damage_for(kind: String, weapon: String, raw_damage: float) -> float:
	var damage: float = raw_damage
	if kind in ["runner", "dog", "courier"] and weapon == "sling":
		damage *= 1.24
	if weapon in ["bow", "sling"]:
		if kind == "armor":
			damage *= 0.72 if wave < 3 else 0.62
		elif kind == "shield":
			damage *= 0.66 if wave < 7 else 0.56
		elif kind == "smith":
			damage *= 0.79
		elif is_boss_kind(kind):
			damage *= float(ENEMY_SPECS[kind]["light_damage"])
	return damage


func _apply_hit(enemy: Dictionary, weapon: String, raw_damage: float, shot: Dictionary = {}) -> void:
	var kind: String = str(enemy["kind"])
	var before: float = float(enemy["hp"])
	var damage: float = minf(before, _damage_for(kind, weapon, raw_damage))
	var after: float = maxf(0.0, before - damage)
	var lethal: bool = after <= DAMAGE_EPSILON
	enemy["hp"] = 0.0 if lethal else after
	if weapon == "sling":
		# A short impact flinch must not keep the target pinned through every shot.
		var linger: float = 0.12 if is_boss_kind(kind) else (0.24 if kind == "bear" else 0.48)
		enemy["stun"] = maxf(float(enemy["stun"]), linger)
	elif weapon == "trap":
		var linger: float = 0.85 if is_boss_kind(kind) else (1.65 if kind == "bear" else 3.6)
		enemy["trap_slow"] = maxf(float(enemy.get("trap_slow", 0.0)), linger)
	var hit: Dictionary = {
		"type": "hit", "weapon": weapon, "lane": int(enemy["lane"]), "x": float(enemy["x"]),
		"enemy_id": int(enemy["id"]), "kind": kind, "damage": damage, "lethal": lethal,
	}
	_attach_shot(hit, shot)
	_events.append(hit)
	if lethal:
		var loot: int = int(ENEMY_SPECS[kind]["loot"])
		coins += loot
		kills += 1
		enemies.erase(enemy)
		var death: Dictionary = hit.duplicate()
		death["type"] = "kill"
		death["coins"] = loot
		_events.append(death)


func _attach_shot(event: Dictionary, shot: Dictionary) -> void:
	if shot.has("shot_id"):
		event["shot_id"] = shot["shot_id"]
		event["salvo_index"] = shot["salvo_index"]
		event["salvo_size"] = shot["salvo_size"]


func _enemy_with_id(id: int) -> Dictionary:
	for enemy: Dictionary in enemies:
		if int(enemy["id"]) == id:
			return enemy
	return {}


func _nearby_enemy(x: float) -> Dictionary:
	var closest: Dictionary = {}
	var best_distance: float = 0.16
	for enemy: Dictionary in enemies:
		var distance: float = absf(float(enemy["x"]) - x)
		if distance < best_distance:
			closest = enemy
			best_distance = distance
	return closest


func _finish_wave() -> void:
	var payout: int = int(WAVE_CLEAR_COINS[_difficulty_rank(wave) - 1])
	coins += payout
	var cleared := stage_wave() == stage_limit()
	phase = "won" if wave == total_waves() else ("stage_clear" if cleared else "intermission")
	var repaired: int = 0
	if phase != "won":
		repaired = mini(max_wall_hp - wall_hp, REPAIR_BETWEEN_WAVES)
		wall_hp += repaired
	_projectiles.clear()
	traps.clear()
	_events.append({"type": "wave_end", "wave": wave, "stage": stage_number(), "stage_wave": stage_wave(),
		"stage_clear": cleared, "coins": payout, "repair": repaired, "won": phase == "won"})
