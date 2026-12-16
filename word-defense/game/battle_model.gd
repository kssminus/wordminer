class_name DefenseBattle
extends RefCounted
## Deterministic single-lane simulation. Cadence and flight use the real-time clock.

const Course = preload("res://game/course.gd")
const Economy = preload("res://game/shop_economy.gd")
const Campaign = preload("res://game/campaign.gd")
const Horde = preload("res://game/horde.gd")
const BARRIER_X := [0.18, 0.32, 0.46]
const BARRIER_HP := [0, 8, 16, 24, 36, 50]
const WALL_HP := [0, 16, 24, 36, 50, 68, 90]
const SPAWN_REACH := 1.02
const FIRST_SPAWN_REACH := 0.695
const WALL_ATTACK_INTERVAL := 2.5
const RANK_CAPS := {"power": 100, "range": 80, "rate": 90, "capacity": 60, "projectiles": 60, "pierce": 60, "burn": 10}
const LEGACY_CAPACITY_RANKS := 20
const LEGACY_CAPACITY := {"sling": 20, "bow": 24, "crossbow": 12}
# For each total rank, take the largest bonus from any v6 distribution of
# sling, bow and crossbow ranks. test_battle verifies all 21³ combinations.
const CAPACITY_BONUS := [
	0, 1, 3, 4, 6, 7, 9, 10, 11, 13, 14, 15, 17, 18, 20, 21, 22, 24, 25, 26,
	28, 29, 30, 32, 33, 34, 36, 37, 38, 39, 41, 42, 43, 45, 46, 47, 49, 50, 51, 52,
	54, 55, 56, 57, 59, 60, 61, 62, 64, 65, 66, 67, 69, 70, 71, 72, 74, 75, 76, 77, 78,
]
const MAX_STAT_MULTIPLIER := 1.15
const RATE_MULTIPLIER_PER_RANK := pow(pow(0.98, 10.0) / MAX_STAT_MULTIPLIER, 1.0 / 90.0)
const BURN_TICK_SECONDS := 0.5
const BURN_DAMAGE_PER_SECOND := 0.25
const DAMAGE_EPSILON := 0.001
const TIME_EPSILON := 0.00001
const COMMON_BRANCHES := ["power", "range", "rate", "capacity"]
const SPECIAL_ABILITIES := {"sling": "multishot", "bow": "fire_arrow", "crossbow": "piercing"}
const SPECIAL_BRANCHES := {"sling": "projectiles", "bow": "burn", "crossbow": "pierce"}
const RANGED_WEAPONS := ["crossbow", "bow", "sling"]
const WEAPON_SPECS := {
	"bow": {"damage": 115.0, "reach": 0.52, "flight": 0.55, "cadence": 1.24, "starter_ammo": 6, "capacity": 8},
	"sling": {"damage": 68.0, "reach": 0.38, "flight": 0.48, "cadence": 1.11, "capacity": 20},
	"crossbow": {"damage": 305.0, "reach": 0.68, "flight": 0.66, "cadence": 1.78, "starter_ammo": 1, "capacity": 8},
}
const BOSS_ROTATION := Campaign.BOSSES
const ENEMY_SPECS := Campaign.SPECS

var clears: Dictionary = {}
var kill_counts: Dictionary = {}
var endless := false
var best_wave := 0
var endless_kills := 0
var play_seconds := 0.0
var wall_level := 1
var barriers: Array[Dictionary] = []
var last_reward := 0
var last_clear := 0
var phase: String = "ready"
var wave: int = 0
var coins: int = 0
var wall_hp: int = 16
var max_wall_hp: int = 16
var kills: int = 0
var ammo: int = starting_ammo(WEAPON_SPECS.sling.capacity)
var capacity_rank: int = 0
var study_level: int = 1
var xp: int = 0
var upgrade_points: int = 0
var enemies: Array[Dictionary] = []
var weapons: Dictionary = {
	"bow": {"extra": 0, "level": 0, "power": 0, "range": 0, "rate": 0, "burn": 0, "fire_arrow": false},
	"sling": {"extra": 0, "level": 1, "power": 0, "range": 0, "rate": 0, "projectiles": 0, "multishot": false},
	"crossbow": {"extra": 0, "level": 0, "power": 0, "range": 0, "rate": 0, "pierce": 0, "piercing": false},
}

var _elapsed: float = 0.0
var _spawn_index: int = 0
var unlocked_floor := 1
var _legacy_schedule := false
var _previous_formation := false
var _rhythm_seed := 0
var _active_schedule: Array = []
var _next_id: int = 1
var _next_shot_id: int = 1
var _events: Array[Dictionary] = []
var _projectiles: Array[Dictionary] = []
var _cooldowns: Dictionary = {}
var _cooldown_lengths: Dictionary = {}


# Migrated histories can have unplayed ten-minute slots between clears.
static func frontier_for(history: Dictionary) -> int:
	var frontier := 1
	for key in history:
		frontier = maxi(frontier, int(key) + 1)
	return mini(frontier, stage_count())


func unlocked_stage() -> int:
	return maxi(unlocked_floor, frontier_for(clears))


func discovered(kind: String) -> bool:
	if is_boss_kind(kind):
		return clears.has(str(1 + boss_tier(kind) * Campaign.STAGES_PER_HOUR))
	return int(kill_counts.get(kind, 0)) > 0


func start_stage(number: int, survival := false) -> bool:
	if number < 1 or number > unlocked_stage() or (survival and not clears.has(str(stage_count()))):
		return false
	endless = survival
	wave = 0 if endless else (number - 1) * Campaign.WAVES
	phase = "ready"
	enemies.clear()
	_events.clear()
	wall_hp = max_wall_hp
	for row in barriers:
		row.hp = BARRIER_HP[int(row.level)]
	ammo = starting_ammo(ammo_capacity())
	return begin_next_wave()


func begin_next_wave() -> bool:
	if phase not in ["ready", "intermission"] or (not endless and wave >= total_waves()):
		return false
	wave += 1
	phase = "wave"
	last_reward = 0
	_legacy_schedule = false
	_previous_formation = false
	# Retry timing changes with progress. Freeze it before the first kill so
	# reloading mid-wave reproduces the exact same remaining enemies.
	_rhythm_seed = kills
	_active_schedule = Campaign.schedule(wave, endless, false, false, _rhythm_seed)
	_elapsed = 0.0
	_spawn_index = 0
	_projectiles.clear()
	_cooldowns.clear()
	_cooldown_lengths.clear()
	_events.append({"type": "wave_start", "wave": wave, "stage": stage_number(), "stage_wave": stage_wave()})
	_spawn_due()
	return true


func begin_next_stage() -> bool:
	if phase != "stage_clear" or wave >= total_waves():
		return false
	return start_stage(stage_number() + 1)


static func stage_count() -> int:
	return Campaign.STAGES


static func waves_in_stage(_stage: int) -> int:
	return Campaign.WAVES


static func total_waves() -> int:
	return Campaign.STAGES * Campaign.WAVES


static func stage_for_wave(global_wave: int) -> int:
	return clampi(ceili(global_wave / float(Campaign.WAVES)), 1, stage_count())


static func stage_wave_for_wave(global_wave: int) -> int:
	return 0 if global_wave < 1 else 1 + (global_wave - 1) % Campaign.WAVES


static func is_boss_wave(global_wave: int) -> bool:
	return not boss_kind_for_wave(global_wave).is_empty()


static func is_boss_kind(kind: String) -> bool:
	return boss_tier(kind) > 0


## The renderer uses the same tier as the campaign's encounter order.
static func boss_tier(kind: String) -> int:
	return BOSS_ROTATION.find(kind) + 1


static func enemy_name(kind: String) -> String:
	return str(ENEMY_SPECS[kind]["name_en" if Course.english_interface() else "name"]) if ENEMY_SPECS.has(kind) else kind


static func boss_kind_for_wave(global_wave: int) -> String:
	return Campaign.boss_for_wave(global_wave) if global_wave > 0 and global_wave <= total_waves() else ""


func stage_number() -> int:
	return stage_count() if endless else stage_for_wave(wave)


func stage_wave() -> int:
	return stage_wave_for_wave(wave)


func stage_limit() -> int:
	return waves_in_stage(stage_number())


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
		_advance_burns(flight_slice)
		_advance_projectiles(flight_slice)
		Horde.tick(self, movement_slice)
		_move_enemies(movement_slice)
		if wall_hp <= 0:
			phase = "lost"
			_projectiles.clear()
			_events.append({"type": "lost", "wave": wave, "wall_hp": wall_hp})
			return
		_spawn_due()
		if _spawn_index >= _active_schedule.size() and enemies.is_empty():
			_finish_wave()
			return
		_fire_ready_weapons(flight_slice)


func remaining_enemies() -> int:
	if phase != "wave":
		return 0
	return enemies.size() + (_active_schedule.size() - _spawn_index)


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
	var owner: Variant = SPECIAL_ABILITIES.find_key(weapon)
	if owner != null:
		if weapons[owner][weapon]:
			return -1
	elif not weapons.has(weapon) or int(weapons[weapon]["level"]) != 0:
		return -1
	return int(Economy.PRICE.get(weapon, -1))


func extra_cost(id: String) -> int:
	var owner: Variant = SPECIAL_ABILITIES.find_key(id)
	if owner == null or not weapons[owner][id]:
		return -1
	var rank := int(weapons[owner].extra)
	return int(Economy.EXTRA[id][rank]) if rank < Economy.EXTRA[id].size() else -1


func purchase_extra(id: String) -> bool:
	var cost := extra_cost(id)
	if phase not in ["intermission", "stage_clear"] or cost < 0 or coins < cost:
		return false
	coins -= cost
	weapons[SPECIAL_ABILITIES.find_key(id)].extra += 1
	return true


func purchase(weapon: String, branch: String = "unlock") -> bool:
	if phase not in ["intermission", "stage_clear"]:
		return false
	var owner: Variant = SPECIAL_ABILITIES.find_key(weapon)
	if branch != "unlock" and not (owner != null and branch.is_empty()):
		return false
	if owner != null and int(weapons[owner]["level"]) <= 0:
		return false
	var cost: int = get_cost(weapon)
	if cost < 0 or coins < cost:
		return false
	coins -= cost
	if owner != null:
		weapons[owner][weapon] = true
	else:
		var current: Dictionary = weapons[weapon]
		current["level"] = 1
		ammo += int(WEAPON_SPECS[weapon].get("starter_ammo", 0))
	_events.append({"type": "purchase", "weapon": weapon, "branch": branch, "level": 1, "cost": cost})
	return true


static func max_level() -> int:
	return 930


static func level_cost(level: int) -> int:
	# Multiply after rounding so every threshold is exactly twice its old cost.
	var growth := maxf(0.0, level - 45.0)
	return 2 * (6 + roundi(0.125 * (level - 1) + 0.085 * growth * growth / (growth + 15.0)))


func xp_needed() -> int:
	return level_cost(study_level)


func award_study_xp(amount: int = 1) -> bool:
	if amount <= 0 or phase in ["won", "lost"] or study_level >= max_level():
		return false
	xp += amount
	var leveled := false
	while study_level < max_level() and xp >= xp_needed():
		xp -= xp_needed()
		study_level += 1
		if study_level == max_level():
			xp = 0
		upgrade_points += 1
		leveled = true
		_events.append({
			"type": "level_up", "level": study_level, "study_level": study_level,
			"upgrade_points": upgrade_points, "xp": xp, "xp_needed": xp_needed(),
		})
	return leveled


func upgrade_branches(weapon: String) -> Array[String]:
	var branches: Array[String] = []
	if weapon not in RANGED_WEAPONS:
		return branches
	branches.assign(COMMON_BRANCHES)
	if weapons[weapon][SPECIAL_ABILITIES[weapon]]:
		branches.append(str(SPECIAL_BRANCHES[weapon]))
	return branches


func upgrade_rank(weapon: String, branch: String) -> int:
	if branch == "capacity":
		return capacity_rank
	return int(weapons[weapon].get(branch, 0)) if weapons.has(weapon) else 0


func can_upgrade_weapon(weapon: String, branch: String = "") -> bool:
	if weapon not in RANGED_WEAPONS or phase == "lost" or upgrade_points <= 0:
		return false
	var state: Dictionary = weapons[weapon]
	if int(state["level"]) <= 0:
		return false
	for candidate: String in upgrade_branches(weapon):
		if (branch.is_empty() or branch == candidate) and upgrade_rank(weapon, candidate) < int(RANK_CAPS[candidate]):
			return true
	return false


func upgrade_weapon(weapon: String, branch: String) -> bool:
	if branch.is_empty() or not can_upgrade_weapon(weapon, branch):
		return false
	var state: Dictionary = weapons[weapon]
	upgrade_points -= 1
	if branch == "capacity":
		capacity_rank += 1
	else:
		state.level += 1
		state[branch] += 1
	_events.append({"type": "upgrade", "weapon": weapon, "branch": branch, "level": state.level,
		"rank": upgrade_rank(weapon, branch)})
	return true


## Effective normalized combat reach and the preview for spending one range rank.
func weapon_reach(weapon: String) -> float:
	if not weapons.has(weapon):
		return 0.0
	return _reach_at_rank(weapon, int(weapons[weapon].get("range", 0)))


func next_weapon_reach(weapon: String) -> float:
	if not weapons.has(weapon):
		return 0.0
	return _reach_at_rank(weapon, int(weapons[weapon].get("range", 0)) + 1)


## Unmitigated damage of a primary projectile. Foes may have armor of their own.
func weapon_damage(weapon: String) -> float:
	if not weapons.has(weapon):
		return 0.0
	return _damage_at_rank(weapon, int(weapons[weapon].get("power", 0)))


func next_weapon_damage(weapon: String) -> float:
	if not weapons.has(weapon):
		return 0.0
	return _damage_at_rank(weapon, int(weapons[weapon].get("power", 0)) + 1)


## Fill fraction for an acquired weapon's current firing interval, regardless of ammo.
func weapon_cooldown_progress(weapon: String) -> float:
	if weapon not in RANGED_WEAPONS or int(weapons[weapon]["level"]) <= 0:
		return 0.0
	var remaining := float(_cooldowns.get(weapon, 0.0))
	if phase != "wave" or remaining <= 0.00001:
		return 1.0
	var duration := float(_cooldown_lengths[weapon])
	return clampf(1.0 - remaining / duration, 0.0, 1.0)


## Reproduce v6 weapon values solely to validate older checkpoints.
static func magazine_capacity(weapon: String, rank: int) -> int:
	if weapon not in RANGED_WEAPONS:
		return 0
	var base := int(LEGACY_CAPACITY[weapon])
	var maximum := roundi((base + LEGACY_CAPACITY_RANKS) * MAX_STAT_MULTIPLIER)
	return base + roundi((maximum - base) * clampf(float(rank) / LEGACY_CAPACITY_RANKS, 0.0, 1.0))


static func shared_capacity(equipment: Dictionary, rank: int) -> int:
	var total: int = CAPACITY_BONUS[clampi(rank, 0, RANK_CAPS.capacity)]
	for id: String in RANGED_WEAPONS:
		if int(equipment[id]["level"]) > 0:
			total += int(WEAPON_SPECS[id].capacity)
	return total


func ammo_capacity() -> int:
	return shared_capacity(weapons, capacity_rank)


## A new time slot starts half full. Keep the extra round for odd capacities.
static func starting_ammo(capacity: int) -> int:
	return ceili(capacity * 0.5)


## 10% of the shared capacity, rounded to nearest with ties down.
static func reload_amount(capacity: int) -> int:
	@warning_ignore("integer_division")
	return (capacity * 10 + 49) / 100


func reload_preview() -> int:
	if phase in ["won", "lost"]:
		return 0
	var capacity := ammo_capacity()
	return clampi(capacity - ammo, 0, reload_amount(capacity))


func reload_ammo() -> int:
	var added := reload_preview()
	if added > 0:
		ammo += added
		_events.append({"type": "ammo_reloaded", "added": added, "ammo": ammo})
	return added


## Index -1 denotes the wall. Rows are numbered from the gate outwards.
func defense_cost(index: int, repair := false) -> int:
	if index < -1 or index > barriers.size() or index >= BARRIER_X.size():
		return -1
	if index == barriers.size():
		return -1 if repair else int(Economy.INSTALL[index])
	var level := wall_level if index == -1 else int(barriers[index].level)
	if repair:
		var missing := max_wall_hp - wall_hp if index == -1 else int(BARRIER_HP[level]) - int(barriers[index].hp)
		return ceili(missing * (1.0 + 0.5 * level)) if missing > 0 else -1
	var prices: Array = Economy.WALL if index == -1 else Economy.ROW
	return int(prices[level]) if level < prices.size() else -1


func improve_defense(index: int, repair := false) -> bool:
	if phase != "intermission" and (repair or phase != "stage_clear"):
		return false
	var cost := defense_cost(index, repair)
	if cost < 0 or coins < cost:
		return false
	coins -= cost
	if index == -1:
		if not repair:
			wall_level += 1
			max_wall_hp = WALL_HP[wall_level]
		wall_hp = max_wall_hp
	else:
		if index == barriers.size():
			barriers.append({"level": 0, "hp": 0})
		var row := barriers[index]
		if not repair:
			row.level += 1
		row.hp = BARRIER_HP[int(row.level)]
		if repair:
			_events.append({"type": "barricade_repaired", "index": index, "x": BARRIER_X[index], "hp": row.hp, "max_hp": row.hp, "cost": cost})
	return true


func drain_events() -> Array[Dictionary]:
	var batch: Array[Dictionary] = _events
	_events = []
	return batch


static func _rank_fraction(branch: String, rank: int) -> float:
	return clampf(float(rank) / int(RANK_CAPS[branch]), 0.0, 1.0)


func _reach_at_rank(weapon: String, rank: int) -> float:
	var base: float = WEAPON_SPECS[weapon]["reach"]
	var maximum := (base + SPAWN_REACH * 0.10) * MAX_STAT_MULTIPLIER
	return lerpf(base, maximum, _rank_fraction("range", rank))


func _damage_at_rank(weapon: String, rank: int) -> float:
	var base: float = WEAPON_SPECS[weapon]["damage"]
	return base * lerpf(1.0, 1.5 * MAX_STAT_MULTIPLIER, _rank_fraction("power", rank))


static func sling_projectile_count(extra: int) -> int:
	return 2 + clampi(extra, 0, 3)


static func sling_extra_damage_ratio(rank: int) -> float:
	return lerpf(0.25, 0.46 * MAX_STAT_MULTIPLIER, _rank_fraction("projectiles", rank))


static func burn_duration(extra: int) -> float:
	return lerpf(3.0, 8.0 * MAX_STAT_MULTIPLIER, clampf(extra / 10.0, 0.0, 1.0))


static func burn_dps(rank: int) -> float:
	return BURN_DAMAGE_PER_SECOND * lerpf(3.0 / 9.2, 1.0, _rank_fraction("burn", rank))


static func pierce_count(extra: int) -> int:
	return 2 + clampi(extra, 0, 3)


static func pierce_damage_ratio(rank: int) -> float:
	return lerpf(0.60, 0.74 * MAX_STAT_MULTIPLIER, _rank_fraction("pierce", rank))


func _fire_ready_weapons(dt: float) -> void:
	for weapon: String in RANGED_WEAPONS:
		var state: Dictionary = weapons[weapon]
		var cooldown: float = maxf(0.0, float(_cooldowns.get(weapon, 0.0)) - dt)
		_cooldowns[weapon] = cooldown
		if cooldown > 0.00001 or int(state["level"]) <= 0 or ammo <= 0:
			continue
		var primary: Dictionary = _preferred_target(weapon)
		if primary.is_empty():
			continue
		var salvo_size := sling_projectile_count(int(state.extra)) if weapon == "sling" and state["multishot"] else 1
		ammo -= 1
		var interval := float(WEAPON_SPECS[weapon]["cadence"]) * pow(RATE_MULTIPLIER_PER_RANK, float(state["rate"]))
		_cooldowns[weapon] = interval
		# Keep the interval that actually began if a rate upgrade occurs mid-cycle.
		_cooldown_lengths[weapon] = interval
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
			if weapon == "bow" and bool(state["fire_arrow"]):
				payload["fire_arrow"] = true
			_next_shot_id += 1
			_events.append(payload)
			var shot: Dictionary = payload.duplicate()
			shot["remaining"] = flight
			var extra_scale: float = 1.0 if index == 0 else sling_extra_damage_ratio(int(state["projectiles"]))
			shot["raw_damage"] = weapon_damage(weapon) * extra_scale
			if weapon == "crossbow" and state["piercing"]:
				shot["pierce_count"] = pierce_count(int(state.extra))
				shot["pierce_ratio"] = pierce_damage_ratio(int(state["pierce"]))
				shot["pierce_reach"] = weapon_reach(weapon)
			elif bool(shot.get("fire_arrow", false)):
				shot["burn_duration"] = burn_duration(int(state.extra))
				shot["burn_damage"] = weapon_damage("bow") * burn_dps(int(state.burn)) * BURN_TICK_SECONDS
			_projectiles.append(shot)


func _preferred_target(weapon: String, excluded: Dictionary = {}) -> Dictionary:
	var reach: float = weapon_reach(weapon)
	var closest: Dictionary = {}
	var best_armored: Dictionary = {}
	var best_boss: Dictionary = {}
	for enemy: Dictionary in enemies:
		var x: float = float(enemy["x"])
		if x > reach or not Horde.can_target(enemy) or excluded.has(int(enemy["id"])) or float(enemy["hp"]) <= _incoming_damage(enemy) + DAMAGE_EPSILON:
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


func _spawn_due() -> void:
	while _spawn_index < _active_schedule.size() and float(_active_schedule[_spawn_index][0]) <= _elapsed + TIME_EPSILON:
		var kind := str(_active_schedule[_spawn_index][1])
		var lead := _spawn_index == 0 and not is_boss_kind(kind)
		# Keep the first member of a close group with its companions.
		if lead and wave > 1 and _rhythm_seed != Campaign.OLD_TIMING and _active_schedule.size() > 1:
			lead = _active_schedule[1][0] >= 0.85
		_spawn_enemy(kind, FIRST_SPAWN_REACH if lead else SPAWN_REACH)
		_spawn_index += 1


func _spawn_enemy(kind: String, x: float, summoned := false) -> Dictionary:
	var hp := float(ENEMY_SPECS[kind].hp)
	var enemy := {"id": _next_id, "kind": kind, "lane": 0, "x": x, "hp": hp, "max_hp": hp,
		"stun": 0.0, "summoned": summoned}
	Horde.on_spawn(enemy)
	enemies.append(enemy)
	_events.append({"type": "spawn", "kind": kind, "lane": 0, "x": x, "enemy_id": _next_id,
		"hp": hp, "max_hp": hp, "wave": wave, "stage": stage_number(), "stage_wave": stage_wave()})
	_next_id += 1
	return enemy


func _move_enemies(dt: float) -> void:
	for enemy in enemies:
		var rest := float(enemy.stun)
		enemy.stun = maxf(0.0, rest - dt)
		if rest >= dt:
			continue
		var travel := Horde.speed(enemy) * (dt - rest)
		var x := float(enemy.x)
		for index in range(barriers.size() - 1, -1, -1):
			var row := barriers[index]
			var edge := float(BARRIER_X[index])
			if row.hp <= 0 or x - travel > edge or x <= edge - 0.125:
				continue
			if x >= edge and x - travel < edge:
				var damage := mini(int(row.hp), Horde.breach(enemy, true))
				row.hp -= damage
				_events.append({"type": "barricade_hit", "index": index, "x": edge, "hp": row.hp,
					"max_hp": BARRIER_HP[int(row.level)], "damage": damage, "enemy_id": enemy.id})
				if row.hp == 0:
					_events.append({"type": "barricade_broken", "index": index, "x": edge, "hp": 0})
					break
			# Only the part of the step inside a surviving row is slowed.
			travel -= minf(maxf(0.0, travel - maxf(0.0, x - edge)) * 0.5, minf(x, edge) - edge + 0.125)
			break
		enemy.x = maxf(0.0, x - travel)
		if enemy.x > 0.0 or _elapsed + TIME_EPSILON < float(enemy.get("next_wall_attack", 0.0)):
			continue
		var damage := Horde.breach(enemy, false)
		enemy.next_wall_attack = _elapsed + WALL_ATTACK_INTERVAL
		wall_hp = maxi(0, wall_hp - damage)
		_events.append({"type": "breach", "enemy_id": enemy.id, "x": enemy.x, "lane": 0,
			"kind": enemy.kind, "damage": damage, "wall_hp": wall_hp})
		if wall_hp == 0:
			return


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


func _advance_burns(dt: float) -> void:
	if dt <= 0.0:
		return
	# Lethal ticks remove enemies, so walk backwards through the live list.
	for index in range(enemies.size() - 1, -1, -1):
		var enemy: Dictionary = enemies[index]
		var left: float = float(enemy.get("burn_left", 0.0))
		if left <= 0.0:
			continue
		var tick: float = float(enemy["burn_until_tick"]) - minf(left, dt)
		enemy["burn_left"] = maxf(0.0, left - dt)
		while tick <= TIME_EPSILON and float(enemy["hp"]) > 0.0:
			_apply_hit(enemy, "bow", float(enemy["burn_damage"]), {}, true)
			tick += BURN_TICK_SECONDS
		enemy["burn_until_tick"] = tick


func _resolve_impact(shot: Dictionary) -> void:
	var weapon: String = str(shot["weapon"])
	var primary: Dictionary = _enemy_with_id(int(shot["enemy_id"]))
	if primary.is_empty():
		primary = _nearby_enemy(float(shot["x"]))
	if primary.is_empty():
		return
	if shot.has("pierce_count"):
		_resolve_pierce(primary, shot)
		return
	_apply_hit(primary, weapon, float(shot["raw_damage"]), shot)
	if bool(shot.get("fire_arrow", false)) and float(primary["hp"]) > 0.0:
		if float(primary.get("burn_left", 0.0)) <= TIME_EPSILON:
			primary["burn_until_tick"] = BURN_TICK_SECONDS
		# Refresh duration and damage without restarting the tick clock. Continuous
		# firing must not postpone the next tick indefinitely.
		primary["burn_left"] = float(shot["burn_duration"])
		primary["burn_damage"] = float(shot["burn_damage"])


func _resolve_pierce(primary: Dictionary, shot: Dictionary) -> void:
	var targets: Array[Dictionary] = []
	var impact_x: float = float(primary["x"])
	for enemy: Dictionary in enemies:
		var x: float = float(enemy["x"])
		if enemy["id"] != primary["id"] and x >= impact_x and x <= float(shot["pierce_reach"]):
			targets.append(enemy)
	targets.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["id"]) < int(b["id"]) if a["x"] == b["x"] else float(a["x"]) < float(b["x"]))
	targets.push_front(primary)
	var raw: float = float(shot["raw_damage"])
	for index in mini(int(shot["pierce_count"]), targets.size()):
		shot["pierce_index"] = index
		_apply_hit(targets[index], "crossbow", raw, shot)
		raw *= float(shot["pierce_ratio"])


func _damage_for(kind: String, weapon: String, raw_damage: float) -> float:
	var damage: float = raw_damage
	if kind in ["runner", "dog", "courier"] and weapon == "sling":
		damage *= 1.24
	if weapon in ["bow", "sling"]:
		if kind == "armor":
			damage *= 0.62
		elif kind == "shield":
			damage *= 0.56
		elif kind == "smith":
			damage *= 0.79
		elif is_boss_kind(kind):
			damage *= float(ENEMY_SPECS[kind]["light_damage"])
	return damage


func _apply_hit(enemy: Dictionary, weapon: String, raw_damage: float, shot: Dictionary = {}, burn: bool = false) -> void:
	var kind: String = str(enemy["kind"])
	var before: float = float(enemy["hp"])
	if before <= 0.0:
		return
	# Flame damage is a separate status, not another physical arrow against armor.
	var damage: float = minf(before, Horde.damage(enemy, raw_damage if burn else _damage_for(kind, weapon, raw_damage)))
	var after: float = maxf(0.0, before - damage)
	var lethal: bool = after <= DAMAGE_EPSILON
	enemy["hp"] = 0.0 if lethal else after
	if weapon == "sling":
		# A short impact flinch must not keep the target pinned through every shot.
		var linger: float = 0.12 if is_boss_kind(kind) else (0.24 if kind == "bear" else 0.48)
		enemy["stun"] = maxf(float(enemy["stun"]), linger)
	var hit: Dictionary = {
		"type": "hit", "weapon": weapon, "lane": int(enemy["lane"]), "x": float(enemy["x"]),
		"enemy_id": int(enemy["id"]), "kind": kind, "damage": damage, "lethal": lethal,
	}
	if burn:
		hit["burn"] = true
	_attach_shot(hit, shot)
	_events.append(hit)
	if lethal:
		Horde.killed(self, enemy)
		kill_counts[kind] = int(kill_counts.get(kind, 0)) + 1
		if endless:
			endless_kills += 1
		var loot := 0 if enemy.get("summoned", false) else int(ENEMY_SPECS[kind]["loot"])
		coins += loot
		kills += 1
		enemies.erase(enemy)
		var death: Dictionary = hit.duplicate()
		death["type"] = "kill"
		death["coins"] = loot
		death["xp"] = int(ENEMY_SPECS[kind].xp) if loot > 0 and study_level < max_level() else 0
		_events.append(death)
		award_study_xp(death["xp"])


func _attach_shot(event: Dictionary, shot: Dictionary) -> void:
	if shot.has("shot_id"):
		event["shot_id"] = shot["shot_id"]
		event["salvo_index"] = shot["salvo_index"]
		event["salvo_size"] = shot["salvo_size"]
		if shot.has("pierce_index"):
			event["pierce_index"] = shot["pierce_index"]
		if bool(shot.get("fire_arrow", false)):
			event["fire_arrow"] = true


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
		if distance < best_distance and Horde.can_target(enemy):
			closest = enemy
			best_distance = distance
	return closest


func _finish_wave() -> void:
	var cleared := not endless and stage_wave() == stage_limit()
	if endless:
		best_wave = maxi(best_wave, wave)
	elif cleared:
		var stage := Campaign.stage(stage_number())
		var key := str(stage_number())
		last_reward = int(stage.clear) + (0 if clears.has(key) else int(stage.first))
		coins += last_reward
		clears[key] = int(clears.get(key, 0)) + 1
		last_clear = stage_number()
	phase = "won" if cleared and wave == total_waves() else ("stage_clear" if cleared else "intermission")
	_projectiles.clear()
	_events.append({"type": "wave_end", "wave": wave, "stage": stage_number(), "stage_wave": stage_wave(),
		"stage_clear": cleared, "coins": last_reward, "won": phase == "won"})
