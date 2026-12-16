extends SceneTree
## godot --headless --path word-defense --script res://tests/test_horde.gd
const Campaign = preload("res://game/campaign.gd")
const Horde = preload("res://game/horde.gd")
const Battle = preload("res://game/battle_model.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_campaign()
	_spawn_rhythm()
	_starting_reserve()
	_opening_rush()
	_morning_balance(15, 45)
	_morning_balance(19, 50)
	_casts()
	_limits()
	_finale()
	_rewards()
	print("Campaign and horde: %d/%d assertions passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)


func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)


func _campaign() -> void:
	var periods := [0, 0, 0, 0, 0, 0]
	var bosses: Array[String] = []
	var roster := {}
	_check(Campaign.STAGES == 139 and Campaign.WAVES == 5, "139 ten-minute slots of five waves")
	for number in range(1, Campaign.STAGES + 1):
		var stage := Campaign.stage(number)
		var minutes := (360 + (number - 1) * 10) % 1440
		_check(stage.time == "%02d:%02d" % [floori(minutes / 60.0), minutes % 60], "clock %d" % number)
		periods[stage.period] += 1
		var featured := {}
		var stage_xp := 0
		for local in range(1, 6):
			var wave := (number - 1) * 5 + local
			var entries := Campaign.schedule(wave)
			if number % 2 == 0:
				_check(entries.size() == Campaign.enemy_count(wave - 5),
					"%s follows the preceding wave counts" % stage.time)
			var expected := local == 5 and number > 1 and minutes % 60 == 0
			var count := 0
			var ordered := true
			var last := -1.0
			for entry: Array in entries:
				var spec: Dictionary = Campaign.SPECS[entry[1]]
				stage_xp += int(spec.xp)
				roster[entry[1]] = true
				featured[entry[1]] = true
				ordered = ordered and last <= entry[0] and entry[2] == spec.hp
				last = entry[0]
				if entry[1] in Campaign.BOSSES:
					var xp: int = [5, 8, 12, 15, 20, 30][stage.period]
					count += 1
					bosses.append(entry[1])
					_check(entry[0] == 0.0 and entry[1] == stage.boss, "boss opening %d" % wave)
					_check(spec.xp == xp and spec.loot == 3 * xp, "boss payout %d" % wave)
			_check(not entries.is_empty() and ordered, "ordered, fixed HP schedule %d" % wave)
			_check(count == int(expected), "boss time %d" % wave)
		_check(featured.size() == stage.kinds.size() and featured.has_all(stage.kinds), "roster %d" % number)
		if stage.time == "11:00":
			_check(stage_xp == 219, "11:00 retains the original 219 XP payout")
	_check(roster.size() == 34 and roster.has_all(Campaign.SPECS.keys()), "11 ordinary foes + 23 bosses")
	_check(periods == [30, 36, 18, 36, 18, 1], "day periods")
	_check(bosses == Campaign.BOSSES and bosses.size() == 23, "boss rotation")
	var last_count := 0
	for wave in range(1, 151):
		var entries := Campaign.schedule(wave, true)
		_check(entries.size() > last_count, "survival grows %d" % wave)
		_check((entries[0][1] in bosses) == (wave % 5 == 0), "survival boss %d" % wave)
		last_count = entries.size()


func _spawn_rhythm() -> void:
	var kills := 0
	var opening_groups := {}
	for wave in range(1, Campaign.STAGES * Campaign.WAVES + 1):
		var entries := Campaign.schedule(wave, false, false, false, kills)
		var old := Campaign.schedule(wave, false, false, false, Campaign.OLD_TIMING)
		var kinds := []
		var old_kinds := []
		var gaps := {}
		var opening := 0
		for i in entries.size():
			kinds.append(entries[i][1])
			old_kinds.append(old[i][1])
			if entries[i][0] <= 2.0:
				opening += 1
			if i > 0:
				gaps[roundi((entries[i][0] - entries[i - 1][0]) * 10)] = true
		kinds.sort()
		old_kinds.sort()
		_check(entries[0][0] == 0.0 and old_kinds == kinds, "preserve the roster and opening of wave %d" % wave)
		_check(gaps.size() >= 3, "vary gaps beyond the two fixed intervals in wave %d" % wave)
		if wave > Campaign.EARLY_WAVES:
			_check(is_equal_approx(entries.back()[0], old.back()[0]), "preserve overall spawn time %d" % wave)
		if wave <= Campaign.EARLY_WAVES or wave in range(81, 86):
			opening_groups[opening] = true
		if wave in [Campaign.EARLY_WAVES, 85]:
			_check(opening_groups.has(1) and opening_groups.size() >= 3, "mix solo and grouped openings through wave %d" % wave)
			opening_groups.clear()
		kills += entries.size()
	for endless in [false, true]:
		var first := Campaign.schedule(42, endless, false, false, 100)
		_check(first == Campaign.schedule(42, endless, false, false, 100)
			and first != Campaign.schedule(42, endless, false, false, 101),
			"changing progress varies retries, while resume is deterministic")


func _finish_wave(battle: Battle) -> void:
	battle._spawn_index = battle._active_schedule.size()
	battle.enemies.clear()
	battle.step(0.05)


func _starting_reserve() -> void:
	var battle := Battle.new()
	_check(battle.start_stage(1) and battle.ammo == 10, "06:00 starts with ten of twenty rounds")
	_finish_wave(battle)
	battle.coins = battle.get_cost("bow") + battle.get_cost("crossbow")
	battle.ammo = 1
	_check(battle.purchase("bow") and battle.begin_next_wave() and battle.ammo == 7,
		"buying a bow between waves carries the last round and six purchase rounds")
	for remaining in [0, 3, 28]:
		battle.ammo = remaining
		_finish_wave(battle)
		_check(battle.begin_next_wave() and battle.ammo == remaining,
			"an ordinary wave carries all %d remaining rounds" % remaining)
	_finish_wave(battle)
	_check(battle.begin_next_stage() and battle.wave == 6 and battle.ammo_capacity() == 28 and battle.ammo == 14,
		"06:10 replaces the full reserve with half the current capacity")
	battle.upgrade_points = 1
	_check(battle.upgrade_weapon("sling", "capacity") and battle.ammo_capacity() == 29 and battle.ammo == 14,
		"a mid-wave upgrade changes capacity without giving free rounds")
	battle.ammo = 0
	battle.wall_hp = 1
	battle.enemies[0].x = 0.0
	battle.step(0.05)
	_check(battle.phase == "lost" and battle.start_stage(2) and battle.ammo == 15,
		"retrying 06:10 rounds half of the upgraded 29 slots up to 15")
	_finish_wave(battle)
	_check(battle.purchase("crossbow") and battle.ammo == 16 and battle.ammo_capacity() == 37,
		"a crossbow adds one purchase round and eight slots")
	for number in range(1, Campaign.STAGES + 1):
		battle.clears[str(number)] = 1
	_check(battle.start_stage(Campaign.STAGES, true) and battle.endless and battle.wave == 1 and battle.ammo == 19,
		"survival starts with half of all 37 slots rounded up")
	battle.ammo = 2
	_finish_wave(battle)
	_check(battle.begin_next_wave() and battle.wave == 2 and battle.ammo == 2,
		"survival waves also carry the remaining rounds")


func _opening_rush() -> void:
	var late_rushes := 0
	var kills := 0
	for wave in range(1, Campaign.EARLY_WAVES + 1):
		var battle := Battle.new()
		battle.phase = "intermission"
		battle.wave = wave - 1
		# Keep the fixed loadout but seed each wave like a first campaign playthrough.
		battle.kills = kills
		battle.coins = battle.get_cost("bow")
		_check(battle.purchase("bow") and battle.begin_next_wave(), "base sling and bow wave %d" % wave)
		# Fresh battles number enemies from one. Count shots targeting the second half of the wave.
		var first_target := floori(battle._active_schedule.size() * 0.5) + 1
		var last_weapon := ""
		var last_tick := 0
		var paired := false
		for tick in range(2400):
			battle.ammo = battle.ammo_capacity()
			battle.step(0.05)
			for event in battle.drain_events():
				if event.type != "fire" or event.enemy_id < first_target:
					continue
				if last_weapon != "" and last_weapon != event.weapon and tick - last_tick < 12:
					paired = true
				last_weapon = event.weapon
				last_tick = tick
			if battle.phase != "wave":
				break
		# Some waves now peak early. Each time slot should still have several
		# late pushes that bring both weapons into action within 0.6 seconds.
		late_rushes += int(paired)
		if wave % Campaign.WAVES == 0:
			_check(late_rushes >= 2, "late pressure in %d/5 waves ending at wave %d" % [late_rushes, wave])
			late_rushes = 0
		_check(battle.phase in ["intermission", "stage_clear"] and battle.wall_hp > 0, "clear opening wave %d" % wave)
		kills = battle.kills


func _morning_balance(number: int, max_single_percent: int) -> void:
	# The observed 08:20 loadout, with individual ranks split evenly and no new spending.
	var battle := Battle.new()
	battle.study_level = 68
	battle.capacity_rank = 17
	battle.weapons.bow.merge({"level": 30, "power": 10, "range": 9, "rate": 10}, true)
	battle.weapons.sling.merge({"level": 22, "power": 7, "range": 7, "rate": 7}, true)
	battle.weapons.crossbow.level = 1
	for cleared in range(1, number):
		battle.clears[str(cleared)] = 1
	var time := Campaign.time_for(number)
	_check(battle.start_stage(number) and battle.ammo_capacity() == 60 and battle.ammo == 30,
		"%s starts with the level 68 loadout and half its shared reserve" % time)
	var hit := {}
	var singles := 0
	var shots := {"bow": 0, "sling": 0, "crossbow": 0}
	var refills := 0
	for wave in Campaign.WAVES:
		if wave > 0 and not battle.begin_next_wave():
			break
		while battle.phase == "wave" and battle._elapsed < 180.0:
			if battle.ammo == 0 and battle.reload_ammo() > 0:
				refills += 1
			battle.step(0.05)
			for event in battle.drain_events():
				if event.type == "fire":
					shots[event.weapon] += 1
				elif event.type == "hit":
					if event.lethal and not hit.has(event.enemy_id):
						singles += 1
					hit[event.enemy_id] = true
	_check(battle.phase == "stage_clear" and battle.wall_hp > 0 and battle.kills > 0 and hit.size() == battle.kills,
		"%s completes all five waves" % time)
	_check(singles * 100 <= battle.kills * max_single_percent,
		"%s exceeds the %d%% single-hit limit with %d/%d" % [time, max_single_percent, singles, battle.kills])
	if time == "08:20":
		# A reload while the last projectile is in flight may be entirely unused.
		var used := refills - int(battle.ammo == Battle.reload_amount(battle.ammo_capacity()))
		_check(battle.kills == 70, "08:20 defeats all 70 enemies")
		_check(used > 10, "08:20 needs more than ten correct answers, used %d" % used)
		_check(shots.bow > 0 and shots.crossbow > 0, "08:20 uses both bow and crossbow: %s" % shots)


func _casts() -> void:
	for kind: String in Campaign.BOSSES:
		if kind == "apocalypse":
			continue
		var battle := Battle.new()
		var boss := battle._spawn_enemy(kind, 0.6)
		var ally := battle._spawn_enemy("walker", 0.7)
		var far := battle._spawn_enemy("runner", 0.1)
		ally.hp = 1.0
		far.hp = 1.0
		boss.hp = boss.max_hp * 0.5
		var hp: float = boss.hp
		var base: float = Campaign.SPECS[kind].speed
		Horde.tick(battle, 4.0)
		_check(boss.warning > 0.0 and boss.active == 0.0, "warning %s" % kind)
		Horde.tick(battle, 1.0)
		_check(boss.active > 0.0 and boss.warning == 0.0, "cast %s" % kind)
		for skill: String in Campaign.SPECS[kind].skills:
			match skill:
				"health":
					_check(boss.max_hp > Campaign.SPECS.walker.hp, "farmer health")
				"guard", "armor":
					_check(Horde.damage(boss, 100.0) < 100.0, "reduction %s" % kind)
				"regen":
					_check(boss.hp > hp, "self heal")
				"heal":
					_check(ally.hp > 1.0 and far.hp == 1.0, "heal radius %s" % kind)
				"charge", "sprint":
					_check(Horde.speed(boss) > base, "rush %s" % kind)
				"haste":
					_check(Horde.speed(ally) > Campaign.SPECS.walker.speed and not far.has("haste"), "haste radius %s" % kind)
				"summon":
					_check(battle.enemies.size() == 6 and battle.enemies.back().summoned, "summon %s" % kind)
				"stealth":
					_check(not Horde.can_target(boss), "stealth %s" % kind)
				"shield":
					var shield: float = boss.shield
					_check(shield > 0 and is_equal_approx(Horde.damage(boss, shield + 1.0), 1.0) and boss.shield == 0.0, "shield %s" % kind)
				"burn":
					boss.x = 0.0
					Horde.tick(battle, 1.0)
					_check(battle.wall_hp == battle.max_wall_hp - 1, "wall burns")
				"thorn":
					_check(Horde.breach(boss, true) == 3 * Horde.breach(boss, false), "thorn")
				"smash":
					_check(Horde.breach(boss, false) == 2 * Horde.breach(boss, true), "smash")
				"split":
					Horde.killed(battle, boss)
					_check(battle.enemies.size() == 5 and battle.enemies.back().summoned, "twins")
				_:
					_check(false, "unknown skill: %s" % skill)
		Horde.tick(battle, 3.1)
		_check(Horde.can_target(boss) and Horde.speed(boss) == base and boss.active == 0.0, "cast ends %s" % kind)


func _limits() -> void:
	for kind in ["giant", "queen", "monk", "emperor"]:
		var battle := Battle.new()
		var boss := battle._spawn_enemy(kind, 0.3)
		var ally := battle._spawn_enemy("walker", 0.35)
		boss.hp = 1.0
		ally.hp = 1.0
		for second in 120:
			Horde.tick(battle, 1.0)
		_check(battle.enemies.size() <= 8 and boss.heals <= 2 and boss.shields <= 2, "bounded %s" % kind)


func _finale() -> void:
	var battle := Battle.new()
	var boss := battle._spawn_enemy("apocalypse", 0.4)
	var full: float = boss.hp
	for form in [2, 3]:
		battle._apply_hit(boss, "crossbow", full * 3.0)
		_check(boss.form == form and boss.warning > 0.0, "final form %d" % form)
		_check(is_equal_approx(boss.hp, full * (0.7 if form == 2 else 0.3)), "threshold %d" % form)
		Horde.tick(battle, 2.0)
		if form == 2:
			_check(battle.enemies.size() == 4 and battle.enemies.back().haste > 0, "second form")
		else:
			_check(boss.shield > 0.0 and Horde.speed(boss) > Campaign.SPECS.apocalypse.speed, "third form")


func _rewards() -> void:
	for kind in ["twins", "queen"]:
		var battle := Battle.new()
		battle.phase = "wave"
		battle.wave = (1 + Campaign.STAGES_PER_HOUR * Battle.boss_tier(kind)) * Campaign.WAVES
		var boss := battle._spawn_enemy(kind, 0.5)
		if kind == "queen":
			Horde.tick(battle, 5.0)
		battle._apply_hit(boss, "crossbow", boss.max_hp)
		var spawned := battle.enemies.size()
		var coins := battle.coins
		var xp := battle.xp
		var level := battle.study_level
		battle.step(0.05)
		_check(spawned > 0 and battle.phase == "wave" and not battle.discovered(kind), "must finish summons %s" % kind)
		while not battle.enemies.is_empty():
			var target := battle.enemies.front() as Dictionary
			battle._apply_hit(target, "crossbow", target.max_hp)
		_check(battle.kills == spawned + 1 and battle.coins == coins and battle.xp == xp and battle.study_level == level, "no extra payout %s" % kind)
		battle.step(0.05)
		_check(battle.phase == "stage_clear" and battle.discovered(kind), "boss registered on clear %s" % kind)
