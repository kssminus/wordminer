extends SceneTree
## Run: godot --headless --path word-defense --script res://tests/test_battle.gd

const Battle := preload("res://game/battle_model.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_launch_and_flight()
	_test_ammo_and_study_progress()
	_test_shared_ammo_fire()
	_test_kill_xp()
	_test_level_cost()
	_test_level_cap()
	_test_range_damage_rate_and_projectiles()
	_test_base_firing_intervals()
	_test_upgraded_cooldown_progress()
	_test_capacity_curve()
	_test_stat_caps_and_capacity()
	_test_fixed_damage()
	_test_approach_speed()
	_test_bestiary_movement_mitigation_and_breach()
	_test_roster_combat_traits()
	_test_fire_arrows()
	_test_barricade()
	_test_crossbow_penetration()
	_test_wall_attack_and_defense()
	_test_undefended_wall_loss()
	_test_first_stage_with_starter_sling()
	print("Defense battle: %d/%d assertions passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_launch_and_flight() -> void:
	var battle = Battle.new()
	_check(battle.phase == "ready" and battle.coins == 0, "fresh game starts ready")
	_check(battle.ammo == 10 and battle.ammo_capacity() == 20 and battle.weapons.sling.level == 1
		and ["bow", "crossbow"].all(func(id: String) -> bool: return battle.weapons[id].level == 0),
		"only the starter sling contributes to the initial ammo reserve")
	_check(battle.weapons.values().all(func(gear: Dictionary) -> bool: return not gear.has("ammo")),
		"individual weapons do not keep independent ammo counters")
	_check(battle.weapons.size() == 3 and battle.get_cost("trap") < 0, "only three ranged weapons remain")
	_check(battle.begin_next_wave() and battle.wave == 1, "start wave 1")
	_check(not battle.begin_next_wave(), "cannot skip a live wave")
	var spawn := _events_named(battle.drain_events(), "spawn")
	_check(spawn.size() == 1 and spawn[0].kind == "walker" and spawn[0].hp == Battle.ENEMY_SPECS.walker.hp,
		"opening spawns a walker with the same stats as every other walker")
	# A controlled three-hit target exercises the flight clock independently of campaign HP.
	battle.enemies[0].hp = 200.0
	battle.enemies[0].max_hp = 200.0
	battle.step(10.80, 0.0)
	_check(not _contains_event(battle.drain_events(), "fire"), "no shot while the zombie approaches out of range")
	battle.step(0.13, 0.0)
	var launches := _events_named(battle.drain_events(), "fire")
	_check(launches.size() == 1 and launches[0]["lane"] == 0 and launches[0]["salvo_index"] == 0 and launches[0]["salvo_size"] == 1,
		"a single shot launches automatically in lane 0 on reaching sling range")
	_check(battle.ammo == 9 and battle.kills == 0, "launch consumes a round but does not award coins early")
	battle.step(0.0, 0.47)
	_check(not _contains_event(battle.drain_events(), "hit"), "hit does not precede projectile travel")
	battle.step(0.0, 0.02)
	var hits := _events_named(battle.drain_events(), "hit")
	_check(hits.size() == 1 and not launches.is_empty() and hits[0]["shot_id"] == launches[0]["shot_id"]
		and not hits[0]["lethal"] and hits[0]["damage"] == 68.0 and battle.enemies[0]["hp"] == 132.0,
		"the base sling lands for 68 without one-shotting a 200 HP walker")
	for expected_hp in [64.0, 0.0]:
		battle.step(0.0, 0.66)
		var attacks := battle.drain_events()
		_check(_contains_event(attacks, "fire") and not _contains_event(attacks, "hit") and battle.coins == 0,
			"a follow-up goes airborne on cadence without awarding loot")
		battle.step(0.0, 0.48)
		hits = _events_named(battle.drain_events(), "hit")
		if expected_hp > 0.0:
			_check(hits.size() == 1 and hits[0]["damage"] == 68.0 and not hits[0]["lethal"]
				and battle.enemies[0]["hp"] == expected_hp, "the second hit is not lethal")
		else:
			_check(hits.size() == 1 and hits[0]["damage"] == 64.0 and hits[0]["lethal"],
				"the third hit is lethal and displays only HP actually removed")
	_check(battle.kills == 1 and battle.coins == 3 and battle.wall_hp == 16 and battle.xp == 1,
		"three shots for one kill award 3G and exactly one XP")
	battle.step(0.5)
	_check(_events_named(battle.drain_events(), "fire").is_empty(), "no target does not consume ammo")

	var reservation = Battle.new()
	_arm(reservation, "bow")
	reservation.begin_next_wave()
	reservation.enemies[0]["x"] = 0.30
	reservation.enemies[0]["hp"] = 100.0
	reservation.step(0.0, 0.01)
	var reserved_shots := _events_named(reservation.drain_events(), "fire")
	_check(reservation.ammo == 15 and reserved_shots.size() == 1 and reserved_shots[0].weapon == "bow",
		"sling does not waste a round on a target already reserved lethally by the bow")


func _test_ammo_and_study_progress() -> void:
	var battle = Battle.new()
	_check(battle.reload_preview() == 2 and battle.ammo == 10, "locked weapons do not contribute to shared supply")
	_check(Battle.reload_amount(24) == 2 and Battle.reload_amount(25) == 2 and Battle.reload_amount(26) == 3
		and Battle.reload_amount(45) == 4 and Battle.reload_amount(55) == 5 and Battle.reload_amount(56) == 6,
		"10% grants round to nearest with half rounds down")
	for capacity in range(20, 115):
		_check(Battle.starting_ammo(capacity) == ceili(capacity / 2.0),
			"starting rounds are half the capacity rounded up at %d" % capacity)
		var rounded := ceili(capacity / 10.0 - 0.5)
		_check(Battle.reload_amount(capacity) == rounded, "one correct answer gives 10%% at capacity %d" % capacity)
	var bow_cost: int = battle.get_cost("bow")
	var crossbow_cost: int = battle.get_cost("crossbow")
	var fire_cost: int = battle.get_cost("fire_arrow")
	battle.phase = "intermission"
	battle.coins = crossbow_cost + bow_cost
	_check(not battle.purchase("bow", "power") and not battle.purchase("fire_arrow") and not battle.purchase("piercing"),
		"coins cannot buy XP upgrades or attach an ability to an unowned weapon")
	_check(battle.purchase("crossbow") and battle.coins == bow_cost and battle.ammo == 11
		and battle.ammo_capacity() == 28 and battle.reload_preview() == 3 and battle.weapons.bow.level == 0,
		"buying a crossbow before a bow adds one starter round and eight slots")
	_check(battle.purchase("bow") and battle.coins == 0 and not battle.purchase("bow"), "bow purchase deducts its quote only once")
	_check(battle.ammo_capacity() == 36 and battle.reload_preview() == 4 and battle.ammo == 17,
		"the bow adds six rounds and eight slots, and preview does not change the reserve")
	var base_capacities := {"bow": 8, "sling": 20, "crossbow": 8}
	for id: String in base_capacities:
		_check(Battle.WEAPON_SPECS[id].capacity == base_capacities[id]
			and not battle.weapons[id].has("capacity") and not battle.weapons[id].has("ammo_capacity"),
			"%s contributes its base capacity without keeping a private reserve" % id)
	for i in 4:
		_check(battle.reload_ammo() == 4 and battle.ammo == 17 + 4 * (i + 1), "one supply adds four shared rounds")
	_check(battle.reload_preview() == 3, "partial supply previews only the available space")
	_check(battle.reload_ammo() == 3 and battle.ammo == 36 and battle.reload_ammo() == 0 and battle.reload_preview() == 0,
		"the shared reserve fills its last three slots and stops at 36")
	_check(battle.xp == 0, "reload itself is not XP")
	var reloads := _events_named(battle.drain_events(), "ammo_reloaded")
	_check(reloads.size() == 5 and reloads[0].added == 4 and reloads[0].ammo == 21
		and reloads.back().added == 3 and reloads.back().ammo == 36,
		"only real replenishments emit exact shared ammo feedback")

	battle.begin_next_wave()
	battle.coins = fire_cost - 1
	_check(not battle.purchase("fire_arrow") and not battle.weapons.bow.fire_arrow and battle.coins == fire_cost - 1,
		"an unaffordable in-wave fire arrow leaves the bow and balance alone")
	battle.coins = fire_cost
	_check(not battle.purchase("fire_arrow") and battle.coins == fire_cost, "purchases wait for the armory")
	battle.phase = "intermission"
	_check(battle.purchase("fire_arrow") and battle.weapons.bow.fire_arrow and battle.coins == 0
		and battle.upgrade_branches("bow").has("burn"), "buying fire arrows unlocks the burn branch")
	battle.coins = fire_cost
	_check(not battle.purchase("fire_arrow") and battle.coins == fire_cost, "an installed fire arrow cannot be charged twice")
	_check(battle.ammo == 36 and battle.ammo_capacity() == 36, "abilities do not change the reserve")
	battle.phase = "wave"
	var threshold := Battle.level_cost(1)
	_check(not battle.award_study_xp(threshold - 1) and battle.xp == threshold - 1 and battle.upgrade_points == 0,
		"partial XP stays below the first threshold")
	_check(battle.award_study_xp() and battle.study_level == 2 and battle.xp == 0 and battle.upgrade_points == 1,
		"first level grants one upgrade point")
	var level_ups := _events_named(battle.drain_events(), "level_up")
	_check(level_ups.size() == 1 and level_ups[0]["study_level"] == 2 and level_ups[0]["upgrade_points"] == 1,
		"level up emits UI feedback")
	_check(battle.upgrade_weapon("bow", "range") and battle.weapons["bow"]["level"] == 2 and battle.weapons["bow"]["range"] == 1,
		"an acquired weapon can take an XP upgrade in an active wave")
	_check(battle.upgrade_points == 0 and battle.coins == fire_cost and not battle.upgrade_weapon("bow", "power"),
		"exactly one point is consumed; weapon XP upgrades never charge coins")
	var award := Battle.level_cost(2) + Battle.level_cost(3) + 2
	_check(battle.award_study_xp(award) and battle.study_level == 4 and battle.xp == 2 and battle.upgrade_points == 2,
		"larger XP awards carry surplus across multiple thresholds")

	var empty = Battle.new()
	_empty_ranged(empty)
	empty.begin_next_wave()
	empty.enemies[0]["x"] = 0.34
	empty.step(0.0, 0.01)
	_check(not _contains_event(empty.drain_events(), "fire"), "no ammo means no auto-fire")
	_check(empty.reload_ammo() == 2 and empty.xp == 0, "refilling an empty magazine does not alter study XP")
	empty.step(0.0, 0.01)
	_check(_contains_event(empty.drain_events(), "fire") and empty.ammo == 1,
		"an empty weapon fires on the step immediately after a valid reload")


func _test_shared_ammo_fire() -> void:
	for rounds in [0, 1, 2, 3, 4]:
		var battle := Battle.new()
		_arm(battle, "bow")
		_arm(battle, "crossbow")
		battle.begin_next_wave()
		battle.enemies.assign([_enemy(100, 0.25, 100)])
		battle.ammo = rounds
		battle.step(0.0, 0.01)
		var shots := _events_named(battle.drain_events(), "fire")
		var fired := shots.map(func(shot: Dictionary) -> String: return shot.weapon)
		_check(fired == Battle.RANGED_WEAPONS.slice(0, rounds) and battle.ammo == maxi(0, rounds - 3),
			"each eligible weapon spends one shared round without overdrawing %d available" % rounds)
		if rounds == 3:
			_check(battle.reload_ammo() == 4, "empty shared reserve takes one full grant")
			battle.step(0.0, 0.1)
			_check(_events_named(battle.drain_events(), "fire").is_empty() and battle.ammo == 4,
				"refilling after the last round does not bypass any weapon cooldown")


func _test_kill_xp() -> void:
	var battle := Battle.new()
	battle.begin_next_wave()
	battle.xp = battle.xp_needed() - 2
	for i in 4:
		var victim := battle._spawn_enemy("walker", 0.25)
		battle._apply_hit(victim, "crossbow", victim.max_hp)
	var events := battle.drain_events()
	var kills := _events_named(events, "kill")
	var levels := _events_named(events, "level_up")
	_check(kills.size() == 4 and battle.kills == 4 and battle.study_level == 2 and battle.xp == 2
		and battle.upgrade_points == 1, "four kills grant four XP and cross a threshold")
	_check(kills.size() == 4 and levels.size() == 1 and events.find(kills[1]) < events.find(levels[0])
		and events.find(levels[0]) < events.find(kills[2]), "level-up follows the threshold kill before the next kill")
	_check(Battle.ENEMY_SPECS.walker.xp == 1 and Battle.ENEMY_SPECS.dog.xp == 2 and Battle.ENEMY_SPECS.runner.xp == 2
		and Battle.ENEMY_SPECS.armor.xp >= 3, "enemy XP differentiates ordinary, fast and armored zombies")
	for kind: String in Battle.ENEMY_SPECS:
		var target := Battle.new()
		target.begin_next_wave()
		var victim := target._spawn_enemy(kind, 0.3)
		target._apply_hit(victim, "sling", 1.0)
		_check(target.xp == 0 and target.kills == 0, "nonlethal damage grants no XP for %s" % kind)
		for hit in 4:
			target._apply_hit(victim, "crossbow", victim.max_hp)
		var expected := Battle.new()
		var reward := int(Battle.ENEMY_SPECS[kind].xp)
		expected.award_study_xp(reward)
		var deaths := _events_named(target.drain_events(), "kill")
		_check(deaths.size() == 1 and deaths[0].xp == reward and reward > 0
			and target.kills == 1 and target.study_level == expected.study_level
			and target.xp == expected.xp and target.upgrade_points == expected.upgrade_points,
			"defeating %s awards its XP exactly once" % kind)


func _test_level_cost() -> void:
	var previous := 0
	for level in range(1, Battle.max_level() + 1):
		var growth := maxf(0.0, level - 45.0)
		var old_cost := 6 + roundi(0.125 * (level - 1) + 0.085 * growth * growth / (growth + 15.0))
		var cost := Battle.level_cost(level)
		_check(cost >= previous and cost == 2 * old_cost,
			"Lv.%d doubles the previous rounded XP requirement" % level)
		previous = cost
	_check(Battle.level_cost(1) == 12 and Battle.level_cost(139) == 60
		and Battle.level_cost(300) == 128 and Battle.level_cost(929) == 392,
		"Progressive XP costs at the morning transition, midgame and final upgrade")
	var battle := Battle.new()
	battle.study_level = 139
	battle.xp = 2
	battle.award_study_xp(219)
	_check(battle.study_level == 142 and battle.upgrade_points == 3 and battle.xp == 39,
		"11:00's 219 XP yields three upgrades from Lv.139 with two XP")


func _test_level_cap() -> void:
	var battle := Battle.new()
	_check(Battle.max_level() == 930, "each language uses the same cap")
	var required_xp := 0
	for level in range(1, Battle.max_level()):
		required_xp += Battle.level_cost(level)
	_check(battle.award_study_xp(required_xp - 1) and battle.study_level == Battle.max_level() - 1
		and battle.xp == battle.xp_needed() - 1, "the final level needs its last XP")
	battle.drain_events()
	_check(battle.award_study_xp(10) and battle.study_level == Battle.max_level()
		and battle.xp == 0 and battle.upgrade_points == Battle.max_level() - 1,
		"reaching the course cap discards surplus XP and grants the final upgrade point")
	_check(_events_named(battle.drain_events(), "level_up").size() == 1 and not battle.award_study_xp(1),
		"the final level-up happens only once")
	battle.begin_next_wave()
	battle._apply_hit(battle.enemies[0], "sling", 1000.0)
	var events := battle.drain_events()
	var deaths := _events_named(events, "kill")
	_check(deaths.size() == 1 and deaths[0].xp == 0 and not _contains_event(events, "level_up")
		and battle.xp == 0 and battle.study_level == Battle.max_level(), "kills at the cap award no further XP")


func _test_range_damage_rate_and_projectiles() -> void:
	var base = _solo_bow(0.529, 3)
	base.step(0.0, 0.01)
	_check(not _contains_event(base.drain_events(), "fire"), "unupgraded bow waits beyond 0.52 range")
	var reach = _solo_bow(0.529, 3, "range")
	reach.step(0.0, 0.01)
	_check(_contains_event(reach.drain_events(), "fire"), "eight range ranks reach the target beyond base range")

	var strong = _solo_bow(0.42, 3, "power")
	strong.step(0.0, 0.65)
	var hits := _events_named(strong.drain_events(), "hit")
	_check(hits.size() == 1 and is_equal_approx(float(hits[0]["damage"]), 123.3375) and not hits[0]["lethal"]
		and is_equal_approx(strong.weapon_damage("bow"), 123.3375) and is_equal_approx(strong.next_weapon_damage("bow"), 124.17125),
		"ten bow power ranks add 7.25% of base damage and the preview adds another 0.725%")

	var normal = _solo_bow(0.42, 12)
	var quick = _solo_bow(0.42, 12, "rate")
	for attempt: Variant in [normal, quick]:
		attempt.step(0.0, 0.01)
		attempt.drain_events()
		attempt.step(0.0, 1.225)
	_check(not _contains_event(normal.drain_events(), "fire"), "normal cadence has not recovered by 1.225 seconds")
	_check(_contains_event(quick.drain_events(), "fire"), "nine rate ranks recover sooner")

	var volley = Battle.new()
	volley.phase = "intermission"
	volley.upgrade_points = 3
	volley.coins = volley.get_cost("multishot") - 1
	_check(not volley.upgrade_weapon("sling", "projectiles") and not volley.purchase("multishot")
		and volley.upgrade_points == 3 and not volley.weapons.sling.multishot,
		"multishot requires its full coin price before spending any rank points")
	volley.coins += 1
	_check(volley.purchase("multishot") and volley.coins == 0 and not volley.purchase("multishot")
		and volley.upgrade_points == 3 and volley.ammo == 10,
		"buying multishot equips it immediately, costs coins once and preserves ammo and upgrade points")
	volley.begin_next_wave()
	volley.enemies.assign([_enemy(100, 0.25, 3), _enemy(101, 0.30, 3)])
	volley.drain_events()
	volley.step(0.0, 0.01)
	var launches := _events_named(volley.drain_events(), "fire")
	_check(launches.size() == 2 and launches[0]["salvo_index"] == 0 and launches[1]["salvo_index"] == 1 and launches[1]["salvo_size"] == 2,
		"purchasing multishot immediately launches a two-shot volley at rank zero")
	_check(launches.size() == 2 and volley.ammo == 9 and launches[0]["enemy_id"] != launches[1]["enemy_id"],
		"two stones use one ammo and prefer distinct targets")
	volley.step(0.0, 0.48)
	hits = _events_named(volley.drain_events(), "hit")
	_check(hits.size() == 1, "primary and follow-up projectile land separately")
	volley.step(0.0, 0.04)
	hits.append_array(_events_named(volley.drain_events(), "hit"))
	_check(hits.size() == 2 and is_equal_approx(float(volley.enemies[0]["hp"]), 232.0)
		and is_equal_approx(float(volley.enemies[1]["hp"]), 300.0 - 68.0 * 0.25)
		and hits[0]["shot_id"] == launches[0]["shot_id"] and hits[1]["shot_id"] == launches[1]["shot_id"],
		"the newly purchased extra stone deals 25% of base damage")
	_check(Battle.sling_projectile_count(0) == 2 and Battle.sling_projectile_count(3) == 5
		and is_equal_approx(Battle.sling_extra_damage_ratio(60), 0.529),
		"maxed multishot fires five stones with 52.9% follow-up damage")
	for rank in range(61):
		_check(is_equal_approx(Battle.sling_extra_damage_ratio(rank), lerpf(0.25, 0.529, rank / 60.0))
			and is_equal_approx(Battle.pierce_damage_ratio(rank), lerpf(0.60, 0.851, rank / 60.0)),
			"extra projectile and penetration ratios increase linearly through rank %d" % rank)
	for extra in 4:
		var count := 2 + extra
		_check(Battle.sling_projectile_count(extra) == count and Battle.pierce_count(extra) == count,
			"each paid rank adds one target (extra %d)" % extra)
		for ammo in [0, 1, 2, 3]:
			var sling := Battle.new()
			_arm(sling, "multishot")
			sling.begin_next_wave()
			sling.weapons.sling.projectiles = 60
			sling.weapons.sling.extra = extra
			sling.ammo = ammo
			sling.enemies.assign([_enemy(100, 0.25, 10)])
			sling.step(0.0, 0.01)
			var fired := _events_named(sling.drain_events(), "fire")
			var expected_shots: int = Battle.sling_projectile_count(extra) if ammo > 0 else 0
			var expected_cost := 1 if ammo > 0 else 0
			_check(fired.size() == expected_shots and sling.ammo == ammo - expected_cost,
				"sling rank %d with %d ammo launches %d shots for %d ammo" % [extra, ammo, expected_shots, expected_cost])
			if extra == 3 and ammo == 1:
				sling.step(0.0, 0.65)
				var impacts := _events_named(sling.drain_events(), "hit")
				_check(impacts.size() == 5 and is_equal_approx(impacts[0].damage, 68.0)
					and impacts.slice(1).all(func(hit: Dictionary) -> bool: return is_equal_approx(hit.damage, 68.0 * 0.529)),
					"all four max-rank extra stones retain 52.9% of the primary damage")


func _test_capacity_curve() -> void:
	var legacy := {"sling": 20, "bow": 24, "crossbow": 12}
	for id: String in legacy:
		_check(Battle.magazine_capacity(id, 0) == legacy[id]
			and Battle.magazine_capacity(id, 20) == roundi((legacy[id] + 20) * 1.15),
			"v6 %s checkpoints retain the old capacity curve" % id)
	var best := PackedInt32Array()
	best.resize(61)
	for sling in 21:
		for bow in 21:
			for crossbow in 21:
				var rank := sling + bow + crossbow
				var old := Battle.magazine_capacity("sling", sling) + Battle.magazine_capacity("bow", bow) \
					+ Battle.magazine_capacity("crossbow", crossbow)
				best[rank] = maxi(best[rank], old - 56)
	var battle := Battle.new()
	_check(battle.capacity_rank == 0 and battle.ammo_capacity() == 20, "empty shared capacity track")
	_check(best[1] == 1 and best[2] == 3 and best[60] == 78, "legacy rounding and maximum retained")
	for rank in 61:
		_check(Battle.shared_capacity(battle.weapons, rank) == 20 + best[rank],
			"rank %d keeps the largest possible v6 bonus over all 9,261 allocations" % rank)
	battle.upgrade_points = 2
	_check(battle.upgrade_weapon("sling", "capacity") and battle.ammo_capacity() == 21
		and battle.upgrade_rank("bow", "capacity") == 1 and battle.ammo == 10,
		"the first upgrade is shared even before purchasing another weapon")
	_arm(battle, "bow")
	_check(battle.ammo_capacity() == 29 and battle.ammo == 16, "buying a bow adds only its base and starter rounds")
	_check(battle.upgrade_weapon("bow", "capacity") and battle.ammo_capacity() == 31
		and battle.upgrade_rank("sling", "capacity") == 2 and battle.upgrade_points == 0,
		"changing weapon continues the same rank progression")
	_arm(battle, "crossbow")
	_check(battle.ammo_capacity() == 39 and battle.ammo == 17 and not battle.upgrade_weapon("crossbow", "capacity"),
		"extra equipment cannot multiply the bonus or bypass the point cost")


func _test_stat_caps_and_capacity() -> void:
	var battle := Battle.new()
	var caps := {"power": 100, "range": 80, "rate": 90, "capacity": 60, "projectiles": 60, "pierce": 60, "burn": 10}
	_check(Battle.RANK_CAPS == caps, "each branch has its own upgrade limit")
	battle.upgrade_points = 1001
	_check(not battle.can_upgrade_weapon("crossbow", "capacity"),
		"unowned weapons cannot take capacity")
	_check(not battle.can_upgrade_weapon("sling", "not_a_branch"), "unknown branches are unavailable")
	_arm(battle, "crossbow")
	_arm(battle, "bow")
	_check(not battle.can_upgrade_weapon("bow", "burn") and not battle.can_upgrade_weapon("bow", "projectiles")
		and not battle.can_upgrade_weapon("crossbow", "projectiles") and not battle.can_upgrade_weapon("sling", "pierce")
		and not battle.can_upgrade_weapon("sling", "projectiles") and not battle.can_upgrade_weapon("crossbow", "pierce"),
		"all three special branches require the matching coin attachment")
	for ability in Battle.SPECIAL_ABILITIES.values():
		_arm(battle, ability)
	var original := battle.weapons.duplicate(true)
	var rounds := battle.ammo
	for rank in range(1, caps.capacity + 1):
		var owner: String = Battle.RANGED_WEAPONS[rank % Battle.RANGED_WEAPONS.size()]
		var preview := Battle.shared_capacity(battle.weapons, rank)
		_check(battle.upgrade_weapon(owner, "capacity") and battle.capacity_rank == rank
			and battle.ammo_capacity() == preview and battle.upgrade_points == 1001 - rank,
			"shared rank %d consumes exactly one point and matches the preview" % rank)
		_check(battle.ammo == rounds and battle.weapons == original and battle.reload_preview() == Battle.reload_amount(preview),
			"shared rank %d affects only the pool, never individual weapon levels or ammunition" % rank)
		for weapon: String in Battle.RANGED_WEAPONS:
			_check(battle.upgrade_rank(weapon, "capacity") == rank, "%s exposes shared rank %d" % [weapon, rank])
	for weapon: String in Battle.RANGED_WEAPONS:
		_check(not battle.can_upgrade_weapon(weapon, "capacity") and not battle.upgrade_weapon(weapon, "capacity"),
			"the shared cap applies through %s" % weapon)
	_check(battle.upgrade_points == 941 and battle.ammo_capacity() == 114 and battle.reload_ammo() == 11,
		"the fully upgraded shared pool refills 11 rounds")
	battle.ammo = 113
	_check(battle.reload_preview() == 1 and battle.reload_ammo() == 1 and battle.reload_preview() == 0,
		"reload clips to the final shared slot")
	for id: String in Battle.RANGED_WEAPONS:
		var weapon: Dictionary = battle.weapons[id]
		var initial_ammo: int = battle.ammo
		var base_reach: float = battle.weapon_reach(id)
		var base_damage: float = battle.weapon_damage(id)
		var max_reach := (base_reach + Battle.SPAWN_REACH * 0.10) * 1.15
		var before_points: int = battle.upgrade_points
		var cost := 280 if id == "bow" else 330
		for branch: String in battle.upgrade_branches(id):
			if branch == "capacity":
				continue
			for rank in range(1, caps[branch] + 1):
				var preview: float = battle.next_weapon_reach(id)
				var damage_preview: float = battle.next_weapon_damage(id)
				_check(battle.upgrade_weapon(id, branch) and weapon[branch] == rank and battle.upgrade_rank(id, branch) == rank,
					"%s %s accepts rank %d" % [id, branch, rank])
				if branch == "range":
					_check(is_equal_approx(battle.weapon_reach(id), preview)
						and is_equal_approx(preview, lerpf(base_reach, max_reach, rank / 80.0)),
						"range preview agrees at rank %d" % rank)
				elif branch == "power":
					_check(is_equal_approx(battle.weapon_damage(id), damage_preview)
						and is_equal_approx(damage_preview, base_damage * (1.0 + 0.725 * rank / 100.0)),
						"damage preview agrees at rank %d" % rank)
			_check(not battle.can_upgrade_weapon(id, branch) and not battle.upgrade_weapon(id, branch),
				"%s %s stops at %d" % [id, branch, caps[branch]])
		_check(not battle.can_upgrade_weapon(id) and battle.upgrade_points == before_points - cost,
			"a fully upgraded %s is ineligible and preserves unspent tickets" % id)
		_check(battle.ammo_capacity() == 114 and battle.ammo == initial_ammo
			and weapon["level"] == cost + 1 and is_equal_approx(battle.weapon_reach(id), max_reach)
			and is_equal_approx(battle.weapon_damage(id), base_damage * 1.50 * 1.15)
			and is_equal_approx(battle.next_weapon_damage(id), battle.weapon_damage(id))
			and is_equal_approx(battle.next_weapon_reach(id), battle.weapon_reach(id)),
			"maxed %s retains its range and damage caps independently of the shared pool" % id)
	_check(battle.upgrade_points == 1, "all upgrades cost exactly 1,000 points")
	_check(battle.ammo_capacity() == 114 and Battle.reload_amount(114) == 11,
		"three maxed weapons share 114 slots and an 11-round grant")


func _test_fixed_damage() -> void:
	var battle := Battle.new()
	for weapon: String in Battle.RANGED_WEAPONS:
		var damage := battle.weapon_damage(weapon)
		for kind: String in Battle.ENEMY_SPECS:
			battle.wave = 1
			battle.study_level = 1
			var opening := battle._damage_for(kind, weapon, damage)
			battle.wave = Battle.total_waves()
			battle.study_level = Battle.max_level()
			_check(is_equal_approx(opening, battle._damage_for(kind, weapon, damage)),
				"%s vs %s independent of wave and player level" % [weapon, kind])


func _test_base_firing_intervals() -> void:
	var expected: Dictionary = {"bow": [1.24, 0.55], "sling": [1.11, 0.48], "crossbow": [1.78, 0.66]}
	var unopened = Battle.new()
	_check(unopened.weapon_cooldown_progress("bow") == 0.0 and unopened.weapon_cooldown_progress("sling") == 1.0
		and unopened.weapon_cooldown_progress("crossbow") == 0.0
		and unopened.weapon_cooldown_progress("invalid") == 0.0, "only acquired ranged weapons have a countdown")
	for weapon: String in expected.keys():
		var cadence: float = expected[weapon][0]
		var flight: float = expected[weapon][1]
		var battle = Battle.new()
		if weapon != "sling":
			_arm(battle, weapon)
			battle.weapons.sling.level = 0
		# The isolated weapon must have enough for two cadence measurements.
		battle.ammo = 2
		battle.begin_next_wave()
		battle.enemies.assign([_enemy(100, 0.30, 100)])
		battle.drain_events()
		var initial: int = int(battle.ammo)
		battle.step(0.0, 0.01)
		var launches := _events_named(battle.drain_events(), "fire")
		_check(launches.size() == 1 and is_equal_approx(float(launches[0]["flight"]), flight)
			and is_zero_approx(battle.weapon_cooldown_progress(weapon)), "%s starts its visible flight and an empty cooldown gauge" % weapon)
		battle.step(0.0, flight - 0.010)
		_check(not _contains_event(battle.drain_events(), "hit")
			and is_equal_approx(battle.weapon_cooldown_progress(weapon), (flight - 0.010) / cadence),
			"%s has visible travel before impact while its cooldown fills on the same clock" % weapon)
		battle.step(0.0, 0.020)
		var hits := _events_named(battle.drain_events(), "hit")
		_check(hits.size() == 1 and hits[0]["shot_id"] == launches[0]["shot_id"], "%s lands just after its declared flight time" % weapon)
		battle.step(0.0, cadence - flight - 0.025)
		_check(battle.ammo == initial - 1 and not _contains_event(battle.drain_events(), "fire"),
			"%s still spends only one round before its unchanged base firing interval ends" % weapon)
		battle.step(0.0, 0.03)
		_check(battle.ammo == initial - 2 and _contains_event(battle.drain_events(), "fire"),
			"%s spends its second round as the base firing interval elapses" % weapon)


func _test_upgraded_cooldown_progress() -> void:
	var battle = _solo_bow(0.42, 25)
	battle.step(0.0, 0.01)
	battle.drain_events()
	battle.step(0.0, 0.62)
	_check(is_equal_approx(battle.weapon_cooldown_progress("bow"), 0.5), "bow gauge fills linearly over its base interval")
	battle.upgrade_points = 90
	for rank in 90:
		_check(battle.upgrade_weapon("bow", "rate") and is_equal_approx(battle.weapon_cooldown_progress("bow"), 0.5),
			"upgrading rate mid-cooldown does not move the gauge backwards")
	battle.step(0.0, 0.62)
	_check(_contains_event(battle.drain_events(), "fire") and is_zero_approx(battle.weapon_cooldown_progress("bow")),
		"the previous shot keeps its existing interval and launches on time")
	battle.step(0.50, 0.0)
	_check(is_zero_approx(battle.weapon_cooldown_progress("bow")), "enemy movement alone does not advance the shot gauge")
	battle.step(0.0, 1.24 * pow(0.98, 10) / 1.15 * 0.5)
	_check(is_equal_approx(battle.weapon_cooldown_progress("bow"), 0.5), "the next countdown uses the upgraded firing interval")
	battle.enemies.clear()
	battle.step(0.0, 1.24 * pow(0.98, 10) / 1.15 * 0.5)
	_check(is_equal_approx(battle.weapon_cooldown_progress("bow"), 1.0), "the gauge stays full when ready with no eligible target")


func _test_fire_arrows() -> void:
	var battle := Battle.new()
	_arm(battle, "bow")
	var bow_ammo: int = battle.ammo
	_arm(battle, "fire_arrow")
	battle.upgrade_points = 10
	for rank in 10:
		_check(battle.upgrade_weapon("bow", "burn") and Battle.burn_dps(rank + 1) > Battle.burn_dps(rank),
			"each free burn rank improves damage")
	_check(battle.weapons.bow.extra == 0, "free burn upgrades leave duration unchanged")
	_check(battle.weapons["bow"]["fire_arrow"] and battle.ammo == bow_ammo
		and battle.get_cost("fire_arrow") == -1 and not battle.purchase("fire_arrow"), "fire arrows modify the bow without supplying ammo")
	battle.ammo = 1
	battle.begin_next_wave()
	battle.enemies.assign([_enemy(500, 0.0, 2)])
	battle.step(0.0, 0.01)
	var launches := _events_named(battle.drain_events(), "fire")
	_check(launches.size() == 1 and launches[0].get("fire_arrow", false), "fire arrows remain a single ranged projectile")
	battle.step(0.0, 0.55)
	var hits := _events_named(battle.drain_events(), "hit")
	_check(hits.size() == 1 and hits[0]["damage"] == 115.0 and not hits[0].get("burn", false)
		and battle.enemies[0]["burn_left"] == 3.0 and battle.enemies[0]["hp"] == 85.0,
		"an arrow deals scaled direct damage and applies the full three-second burn")
	battle.step(0.0, 0.49)
	_check(battle.drain_events().is_empty(), "burn does not tick before the first half-second")
	battle.step(0.0, 0.01)
	hits = _events_named(battle.drain_events(), "hit")
	_check(hits.size() == 1 and hits[0].get("burn", false) and not hits[0].has("shot_id") and hits[0]["damage"] == 14.375,
		"first tick deals half of 25% DPS without pretending to be a projectile")
	battle.step(0.0, 2.49)
	var events: Array[Dictionary] = battle.drain_events()
	_check(_events_named(events, "hit").size() == 4 and battle.enemies[0]["hp"] > 0.0 and battle.coins == 0,
		"the target at the wall is still alive immediately before the last half-second boundary")
	battle.step(0.0, 0.01)
	var deaths := _events_named(battle.drain_events(), "kill")
	_check(deaths.size() == 1 and deaths[0].get("burn", false) and deaths[0]["coins"] == 3
		and battle.kills == 1 and battle.coins == 3 and battle.xp == 1 and battle.enemies.is_empty(),
		"the final burn tick grants one kill reward and one XP")
	battle.step(0.0, 1.0)
	_check(battle.drain_events().is_empty() and battle.kills == 1 and battle.coins == 3 and battle.xp == 1,
		"expired burn never pays loot or XP twice")

	var refreshed := Battle.new()
	refreshed.begin_next_wave()
	_empty_ranged(refreshed)
	var target := _enemy(501, 0.15, 100)
	refreshed.enemies.assign([target])
	refreshed.drain_events()
	var shot := {"weapon": "bow", "enemy_id": 501, "raw_damage": 115.0, "fire_arrow": true,
		"burn_duration": Battle.burn_duration(10), "burn_damage": 14.375}
	refreshed._resolve_impact(shot)
	refreshed.step(0.0, 0.3)
	refreshed._resolve_impact(shot)
	_check(is_equal_approx(target["burn_left"], 9.2), "a repeated hit refreshes the full max-rank 9.2 seconds")
	refreshed.drain_events()
	refreshed.step(0.0, 0.2)
	_check(_events_named(refreshed.drain_events(), "hit").size() == 1, "refresh preserves the existing periodic tick cadence")
	refreshed.step(0.0, 9.0)
	_check(_events_named(refreshed.drain_events(), "hit").size() == 18 and is_zero_approx(target["burn_left"]),
		"max-rank burn expires 9.2 seconds after the latest arrow without stacking")
	refreshed.step(0.0, 1.0)
	_check(refreshed.drain_events().is_empty(), "expired max-rank burn stops ticking")


func _test_barricade() -> void:
	var battle := Battle.new()
	_check(battle.barriers.is_empty() and battle.defense_cost(1) == -1, "start with no rows and install in order")
	battle.phase = "intermission"
	battle.coins = 1000000
	for index in 3:
		_check(battle.improve_defense(index) and battle.barriers[index] == {"level": 1, "hp": 8},
			"install wooden barricade %d" % index)
	_check(not battle.improve_defense(3), "at most three rows")
	battle.begin_next_wave()
	battle.ammo = 0
	battle.enemies.clear()
	var walker := battle._spawn_enemy("walker", 0.47)
	battle._spawn_index = battle._active_schedule.size()
	for index in [2, 1, 0]:
		walker.x = Battle.BARRIER_X[index] + 0.01
		battle.step(1.0)
		var speed := float(Battle.ENEMY_SPECS.walker.speed)
		_check(is_equal_approx(walker.x, Battle.BARRIER_X[index] - (speed - 0.01) * 0.5),
			"half speed applies only inside the crossed row")
		_check(battle.barriers[index].hp == 7, "each row takes one hit")
		battle.step(0.5)
		_check(battle.barriers[index].hp == 7 and is_equal_approx(walker.x, Battle.BARRIER_X[index] - (1.5 * speed - 0.01) * 0.5),
			"row applies a single non-stacking slowdown")
	var hits := _events_named(battle.drain_events(), "barricade_hit")
	_check(hits.size() == 3 and hits[0].index == 2 and hits[1].index == 1 and hits[2].index == 0,
		"the outermost barricade is crossed first")
	battle.barriers[1].hp = 1
	walker.x = Battle.BARRIER_X[1] + 0.001
	battle.step(0.2)
	_check(battle.barriers[1].hp == 0 and _contains_event(battle.drain_events(), "barricade_broken"),
		"a row can break independently")
	_check(not battle.improve_defense(1, true), "cannot repair during combat")
	battle._apply_hit(walker, "crossbow", walker.hp)
	battle.step(0.01)
	_check(battle.phase == "intermission" and battle.barriers[1].hp == 0, "no automatic repair")
	var price := battle.defense_cost(1, true)
	var before := battle.coins
	_check(battle.improve_defense(1, true) and battle.coins == before - price and battle.barriers[1].hp == 8
		and battle.barriers[0].hp == 7 and battle.barriers[2].hp == 7, "repair only the selected row")
	_check(_contains_event(battle.drain_events(), "barricade_repaired"), "repair has feedback")
	battle.barriers[0].hp = 0
	battle.wall_hp = 1
	_check(battle.start_stage(1) and battle.wall_hp == 16 and battle.barriers.all(func(row): return row.hp == 8),
		"starting a new stage restores every defense")


func _test_approach_speed() -> void:
	var speeds = Battle.new()
	_empty_ranged(speeds)
	speeds.begin_next_wave()
	speeds.enemies.clear()
	speeds.enemies.append(_enemy(100, 0.90, 5))
	speeds.enemies.append(_enemy(101, 0.90, 5, "runner"))
	speeds.enemies.append(_enemy(102, 0.90, 5, "armor"))
	speeds.step(2.0)
	_check(is_equal_approx(float(speeds.enemies[0]["x"]), 0.842), "walker advances at 0.029 field units per second")
	_check(is_equal_approx(float(speeds.enemies[1]["x"]), 0.816), "runner advances at 0.042 field units per second")
	_check(is_equal_approx(float(speeds.enemies[2]["x"]), 0.854), "armor advances at 0.023 field units per second")

	var opening := Battle.new()
	opening.begin_next_wave()
	_check(opening.remaining_enemies() == opening._active_schedule.size(), "scheduled enemies are counted before spawning")
	_check(not "runner" in opening.wave_enemy_kinds(), "opening gives slower villagers a head start")


func _test_crossbow_penetration() -> void:
	var battle = Battle.new()
	_arm(battle, "crossbow")
	battle.begin_next_wave()
	battle.ammo = 1
	battle.enemies.assign([_enemy(100, 0.20, 5), _enemy(101, 0.30, 5)])
	battle.step(0.0, 0.01)
	_check(not battle.purchase("piercing"), "no mid-wave purchase")
	battle.step(0.0, 0.67)
	_check(_events_named(battle.drain_events(), "hit").size() == 1 and battle.enemies[1].hp == 500,
		"a regular bolt only hits one target")
	battle = Battle.new()
	_arm(battle, "crossbow")
	_arm(battle, "piercing")
	battle.ammo = 1
	battle.begin_next_wave()
	battle.enemies.assign([_enemy(100, 0.20, 5), _enemy(101, 0.45, 7, "shield"),
		_enemy(102, 0.62, 5), _enemy(103, 0.67, 5, "armor")])
	battle.drain_events()
	battle.step(0.0, 0.01)
	var launches := _events_named(battle.drain_events(), "fire")
	_check(launches.size() == 1 and launches[0]["weapon"] == "crossbow" and launches[0]["enemy_id"] == 101 and battle.kills == 0,
		"crossbow still selects the nearest armored target and launches exactly one bolt")
	battle.step(0.0, 0.67)
	_check(battle.enemies[0]["hp"] == 500 and is_equal_approx(float(battle.enemies[1]["hp"]), 395.0)
		and is_equal_approx(float(battle.enemies[2]["hp"]), 317.0) and battle.enemies[3]["hp"] == 500,
		"a base bolt ignores shielding and continues at 60% through exactly one target beyond its primary")
	var hits := _events_named(battle.drain_events(), "hit")
	_check(hits.size() == 2 and hits[0]["shot_id"] == hits[1]["shot_id"] and not launches.is_empty()
		and hits[0]["shot_id"] == launches[0]["shot_id"] and hits[0]["pierce_index"] == 0 and hits[1]["pierce_index"] == 1,
		"penetration contacts keep a single projectile ID with distinct hit indices")

	var stronger = Battle.new()
	_arm(stronger, "crossbow")
	_arm(stronger, "piercing")
	stronger.phase = "intermission"
	for rank in 3:
		stronger.coins = stronger.extra_cost("piercing")
		_check(stronger.purchase_extra("piercing"), "buy an extra target")
	stronger.upgrade_points = 60
	for _rank in 60:
		stronger.upgrade_weapon("crossbow", "pierce")
	stronger.ammo = 1
	stronger.begin_next_wave()
	for index in range(6):
		stronger.enemies.append(_enemy(200 + index, index * 0.08, 5))
	stronger.enemies.pop_front()
	# Multiple enemies pinned at the same position must each register just once.
	stronger.enemies[1]["x"] = 0.0
	stronger.drain_events()
	stronger.step(0.0, 0.01)
	stronger.step(0.0, 0.66)
	hits = _events_named(stronger.drain_events(), "hit")
	var ids: Array[int] = []
	_check(hits.size() == 5 and is_equal_approx(Battle.pierce_damage_ratio(60), 0.851), "three extra targets and sixty damage ranks reach five targets at 85.1% retention")
	for index in hits.size():
		var hit := hits[index]
		_check(hit["pierce_index"] == index and hit["enemy_id"] not in ids
			and is_equal_approx(float(hit["damage"]), 305.0 * pow(0.851, float(index))),
			"successive attenuation uses the previous hit's raw damage and unique target %d" % index)
		ids.append(int(hit["enemy_id"]))
	_check(Battle.pierce_count(0) == 2 and Battle.pierce_count(3) == 5,
		"penetration starts at two hits and caps at five")


func _test_bestiary_movement_mitigation_and_breach() -> void:
	var world = Battle.new()
	_empty_ranged(world)
	world.begin_next_wave()
	world.enemies.assign([
		_enemy(200, 0.9, 1, "dog"),
		_enemy(201, 0.9, 6, "shield"),
		_enemy(202, 0.9, 12, "bear"),
		_enemy(203, 0.9, 32, "farmer"),
	])
	world.step(2.0)
	_check(is_equal_approx(float(world.enemies[0]["x"]), 0.790) and is_equal_approx(float(world.enemies[1]["x"]), 0.858)
		and is_equal_approx(float(world.enemies[2]["x"]), 0.834) and is_equal_approx(float(world.enemies[3]["x"]), 0.866),
		"dog rushes, the shield is slow, bear advances mid-speed, and the boss is slower still")
	world.enemies[2]["x"] = 0.0001
	world.enemies[3]["x"] = 0.0001
	world.step(0.02)
	var breaches: Array[Dictionary] = _events_named(world.drain_events(), "breach")
	_check(breaches.size() == 2 and breaches[0]["kind"] == "bear" and breaches[0]["damage"] == 4
		and breaches[1]["kind"] == "farmer" and breaches[1]["damage"] == Battle.ENEMY_SPECS.farmer.breach and world.wall_hp == 12 - Battle.ENEMY_SPECS.farmer.breach,
		"bear and farmer apply the listed damage")

	var bow = _solo_bow(0.42, 10, "power")
	bow.enemies[0]["kind"] = "shield"
	bow.step(0.0, 0.65)
	_check(is_equal_approx(float(bow.enemies[0]["hp"]), 1000.0 - 123.3375 * 0.56), "shield reduces upgraded fractional bow damage")

	var crossbow = Battle.new()
	_arm(crossbow, "crossbow")
	crossbow.begin_next_wave()
	crossbow.enemies.assign([_enemy(250, 0.60, 7, "armor"), _enemy(251, 0.65, 32, "farmer")])
	crossbow.step(0.0, 0.75)
	_check(crossbow.enemies[0]["hp"] == 700 and is_equal_approx(float(crossbow.enemies[1]["hp"]), 2895.0),
		"crossbow prioritizes the boss over other armor and still deals full damage")


func _test_roster_combat_traits() -> void:
	var battle = Battle.new()
	_check(Battle.ENEMY_SPECS.size() == 34 and Battle.BOSS_ROTATION.size() == 23,
		"the bestiary contains eleven regular enemies and 23 bosses")
	_check(battle.wave_enemy_kinds().is_empty(), "no atlas is needed before the first wave")
	battle.begin_next_wave()
	_check(battle.wave_enemy_kinds() == ["walker", "herbalist"], "each scheduled kind is preloaded once")
	var names: Array[String] = []
	for kind: String in Battle.ENEMY_SPECS:
		var name_ko: String = Battle.enemy_name(kind)
		_check(not name_ko.is_empty() and name_ko != kind and name_ko not in names, "%s has a unique display name" % kind)
		names.append(name_ko)
	_check(Battle.boss_tier("courier") == 0 and Battle.boss_tier("unknown") == 0,
		"ordinary and unknown enemies have no boss tier")
	for kind: String in Battle.BOSS_ROTATION:
		var stats: Dictionary = Battle.ENEMY_SPECS[kind]
		_check(Battle.boss_tier(kind) == Battle.BOSS_ROTATION.find(kind) + 1 and stats.hp > 0 and stats.breach > 0,
			"%s tier corresponds to its time of appearance" % kind)
		battle.enemies.assign([_enemy(1200, 0.25, 10, "smith"), _enemy(1201, 0.5, 30, kind)])
		_check(battle._preferred_target("crossbow")["id"] == 1201, "crossbow recognizes the %s boss over nearby armor" % kind)
		var target: Dictionary = battle.enemies[1]
		battle._apply_hit(target, "sling", 1.0)
		_check(is_equal_approx(target["stun"], 0.12), "%s inherits boss flinch resistance" % kind)
	battle.enemies.assign([_enemy(1202, 0.2, 10, "herbalist"), _enemy(1203, 0.3, 10, "smith")])
	_check(battle._preferred_target("crossbow")["id"] == 1203 and battle._damage_for("smith", "bow", 1.0) < 1.0,
		"the smith's apron reduces light hits and attracts crossbow fire")
	_check(battle._damage_for("courier", "sling", 1.0) > battle._damage_for("pilgrim", "sling", 1.0),
		"sling is a counter to the fast courier")


func _test_wall_attack_and_defense() -> void:
	var battle := Battle.new()
	_empty_ranged(battle)
	battle.begin_next_wave()
	battle._spawn_index = battle._active_schedule.size()
	var walker := _enemy(240, 0.0001, 1)
	walker["hp"] = 64.0
	battle.enemies.assign([walker])
	battle.step(0.01)
	var events := battle.drain_events()
	var blows := _events_named(events, "breach")
	_check(blows.size() == 1 and blows[0].get("enemy_id") == 240 and battle.wall_hp == 15,
		"the attacker deals one identifiable blow on reaching the wall")
	_check(battle.phase == "wave" and battle.remaining_enemies() == 1 and is_zero_approx(walker.x)
		and battle.coins == 0 and battle.kills == 0 and not _contains_event(events, "wave_end"),
		"the last attacker remains at the wall and counts as a live enemy")
	battle.step(0.0, 6.0)
	_check(battle.wall_hp == 15 and battle.drain_events().is_empty(),
		"the real-time projectile clock alone cannot advance a wall attack")

	# Returning to contact before the next swing must not grant a second impact.
	walker.x = 0.003
	battle.step(0.20)
	_check(is_zero_approx(walker.x) and not _contains_event(battle.drain_events(), "breach"),
		"reaching the wall again during attack recovery does not deal extra damage")
	battle.step(Battle.WALL_ATTACK_INTERVAL - 0.25)
	_check(battle.wall_hp == 15, "an attacker at the wall waits for the next swing")
	battle.step(0.10)
	blows = _events_named(battle.drain_events(), "breach")
	_check(blows.size() == 1 and blows[0].get("enemy_id") == 240 and battle.wall_hp == 14,
		"the same surviving attacker damages the wall again on its next swing")

	battle.reload_ammo()
	battle.step(0.01)
	var shots := _events_named(battle.drain_events(), "fire")
	_check(shots.size() == 1 and shots[0].enemy_id == 240,
		"automatic fire targets the zombie attacking the wall")
	battle.step(0.60)
	events = battle.drain_events()
	var clears := _events_named(events, "wave_end")
	_check(_contains_event(events, "kill") and battle.kills == 1 and battle.enemies.is_empty()
		and clears.size() == 1 and clears[0].coins == 0 and battle.phase == "intermission",
		"killing the final attacker releases the wave without stage coins")
	_check(battle.coins == int(Battle.ENEMY_SPECS.walker.loot), "the defeated attacker pays its loot once")
	battle.step(10.0)
	_check(battle.drain_events().is_empty() and battle.wall_hp == 14, "no strikes or free repairs between waves")
	_check(battle.begin_next_wave() and battle.wall_hp == 14, "the next wave inherits the previous wall damage")


func _test_undefended_wall_loss() -> void:
	var battle := Battle.new()
	_empty_ranged(battle)
	battle.begin_next_wave()
	battle.step(75.0)
	var events := battle.drain_events()
	_check(battle.phase == "lost" and battle.wall_hp == 0 and battle.kills == 0 and battle.coins == 0,
		"leaving the opening horde unopposed eventually destroys the wall without a wave reward")
	_check(_events_named(events, "lost").size() == 1 and not _contains_event(events, "wave_end"),
		"wall destruction ends the wave exactly once as a loss")
	_check(events.all(func(event: Dictionary) -> bool: return event.get("lane", 0) == 0),
		"all scheduled combat events use lane 0")
	battle.step(8.0)
	_check(battle.drain_events().is_empty() and not battle.begin_next_wave()
		and battle.reload_ammo() == 0,
		"defeated game stops wall attack events and accepts no more supplies")


func _test_first_stage_with_starter_sling() -> void:
	var battle := Battle.new()
	for wave in range(1, 6):
		_check(battle.begin_next_wave(), "starter sling advances into wave %d" % wave)
		var answer_in := 0.0
		var elapsed := 0.0
		while battle.phase == "wave" and elapsed < 300.0:
			if answer_in <= 0.0 and battle.ammo <= 2:
				answer_in = 5.0
			battle.step(0.05)
			battle.drain_events()
			elapsed += 0.05
			if answer_in > 0.0:
				answer_in -= 0.05
				if answer_in <= 0.0:
					battle.reload_ammo()
					if battle.can_upgrade_weapon("sling", "capacity"):
						battle.upgrade_weapon("sling", "capacity")
					if battle.reload_preview() > 0:
						answer_in = 5.0
		_check(battle.phase in ["intermission", "stage_clear"] and battle.wall_hp > 0,
			"five-second answers and magazine upgrades can defend tutorial wave %d without shop gear" % wave)
		if battle.phase not in ["intermission", "stage_clear"]:
			break
	_check(battle.phase == "stage_clear", "a starter sling can finish the first stage")


func _solo_bow(x: float, hp: int, upgrade: String = ""):
	var battle = Battle.new()
	_arm(battle, "bow")
	battle.weapons.sling.level = 0
	battle.begin_next_wave()
	battle.enemies.clear()
	battle.enemies.append(_enemy(100, x, hp))
	if not upgrade.is_empty():
		# One tenth of the current branch limit.
		var ranks := roundi(Battle.RANK_CAPS[upgrade] / 10.0)
		battle.upgrade_points = ranks
		for rank in ranks:
			_check(battle.upgrade_weapon("bow", upgrade), "upgrade bow fixture: %s" % upgrade)
	battle.drain_events()
	return battle


func _arm(battle: Battle, weapon: String) -> void:
	var previous := battle.phase
	battle.phase = "intermission"
	battle.coins += battle.get_cost(weapon)
	_check(battle.purchase(weapon), "fixture equips %s" % weapon)
	battle.phase = previous


func _empty_ranged(battle: Battle) -> void:
	battle.ammo = 0


func _enemy(id: int, x: float, hp: int, kind: String = "walker") -> Dictionary:
	return {"id": id, "kind": kind, "lane": 0, "x": x, "hp": hp * 100.0, "max_hp": hp * 100.0, "stun": 0.0}


func _events_named(events: Array[Dictionary], kind: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for event: Dictionary in events:
		if event["type"] == kind:
			found.append(event)
	return found


func _contains_event(events: Array[Dictionary], kind: String) -> bool:
	return not _events_named(events, kind).is_empty()


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(description)
