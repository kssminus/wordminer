extends SceneTree
## Check the actual transactions and award paths independently of tuning.
const Battle = preload("res://game/battle_model.gd")
const Campaign = preload("res://game/campaign.gd")
const Economy = preload("res://game/shop_economy.gd")
const Course = preload("res://game/course.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_purchase_all()
	_repair_quotes()
	_payouts()
	print("Shop %s: %d/%d checks passed, all permanent purchases cost %d" % [
		Course.data.language, _checks - _failures, _checks, Economy.total_cost()])
	quit(1 if _failures else 0)


func _purchase_all() -> void:
	var battle := Battle.new()
	battle.coins = Economy.total_cost()
	_check(not battle.purchase("bow") and not battle.improve_defense(0), "no purchases before the armory")
	battle.phase = "intermission"
	_check(not battle.purchase("fire_arrow") and not battle.purchase("piercing"), "attachments need owned weapons")
	for weapon: String in ["bow", "crossbow"]:
		var price := battle.get_cost(weapon)
		var before := battle.coins
		_check(price > 0 and battle.purchase(weapon) and not battle.purchase(weapon)
			and battle.coins == before - price, "pay once for %s" % weapon)
	for weapon: String in Battle.RANGED_WEAPONS:
		var ability: String = Battle.SPECIAL_ABILITIES[weapon]
		var branch: String = Battle.SPECIAL_BRANCHES[weapon]
		var price := battle.get_cost(ability)
		_check(price > 0 and price % 1000 == 0, "whole-thousand price for %s" % ability)
		_check(battle.extra_cost(ability) == -1 and not battle.purchase_extra(ability),
			"cannot extend a locked ability %s" % ability)
		var before := battle.coins
		_check(battle.purchase(ability) and not battle.purchase(ability) and battle.coins == before - price,
			"pay once for %s" % ability)
		var ranks := 10 if ability == "fire_arrow" else 3
		for rank in range(1, ranks + 1):
			price = battle.extra_cost(ability)
			before = battle.coins
			battle.coins = price - 1
			_check(not battle.purchase_extra(ability) and battle.coins == price - 1, "reject insufficient coins")
			battle.coins = before
			battle.phase = "wave"
			_check(not battle.purchase_extra(ability), "no paid enhancements during combat")
			battle.phase = "intermission"
			_check(price > 0 and battle.purchase_extra(ability) and battle.coins == before - price
				and battle.weapons[weapon].extra == rank and battle.weapons[weapon][branch] == 0,
				"paid %s rank %d is separate from free damage ranks" % [ability, rank])
		_check(not battle.purchase_extra(ability) and battle.extra_cost(ability) == -1, "stop at the paid cap")
	_check(is_equal_approx(Battle.burn_duration(battle.weapons.bow.extra), 9.2)
		and Battle.sling_projectile_count(battle.weapons.sling.extra) == 5
		and Battle.pierce_count(battle.weapons.crossbow.extra) == 5, "fully purchased special counts and duration")
	for index in [-1, 0, 1, 2]:
		var durability: Array = Battle.WALL_HP if index == -1 else Battle.BARRIER_HP
		for level in range(2 if index == -1 else 1, durability.size()):
			var before := battle.coins
			var price := battle.defense_cost(index)
			_check(price > 0 and battle.improve_defense(index) and battle.coins == before - price,
				"pay exact quote for defense %d level %d" % [index, level])
			if index == -1:
				_check(battle.wall_level == level and battle.max_wall_hp == durability[level]
					and battle.wall_hp == battle.max_wall_hp, "wall level %d" % level)
			else:
				_check(battle.barriers[index].level == level and battle.barriers[index].hp == durability[level],
					"row %d material %d" % [index, level])
		_check(battle.defense_cost(index) == -1 and not battle.improve_defense(index), "defense cap")
	_check(battle.coins == 0 and battle.upgrade_points == 0 and battle.study_level == 1,
		"the published total buys every permanent item with no level gate or free points")


func _repair_quotes() -> void:
	var battle := Battle.new()
	battle.phase = "intermission"
	battle.coins = Economy.total_cost()
	_check(battle.improve_defense(0), "install first row")
	for index in [-1, 0]:
		var previous := 0
		var levels := 6 if index == -1 else 5
		for level in range(1, levels + 1):
			if level > 1:
				_check(battle.improve_defense(index), "upgrade defense for quote test")
			_check(not battle.improve_defense(index, true) and battle.defense_cost(index, true) == -1,
				"no charge for intact defense")
			if index == -1:
				battle.wall_hp -= 2
			else:
				battle.barriers[index].hp -= 2
			var small := battle.defense_cost(index, true)
			if index == -1:
				battle.wall_hp -= 2
			else:
				battle.barriers[index].hp -= 2
			var price := battle.defense_cost(index, true)
			_check(price == small * 2 and price > previous, "repair proportional to missing HP and material")
			previous = price
			var before := battle.coins
			for phase in ["wave", "stage_clear", "lost", "won"]:
				battle.phase = phase
				_check(not battle.improve_defense(index, true) and battle.coins == before, "no repair during %s" % phase)
			battle.phase = "intermission"
			battle.coins = price - 1
			_check(not battle.improve_defense(index, true) and battle.defense_cost(index, true) == price,
				"insufficient coins preserve damage")
			battle.coins = before
			_check(battle.improve_defense(index, true) and battle.coins == before - price
				and battle.defense_cost(index, true) == -1, "pay for a full repair")


func _payouts() -> void:
	var battle := Battle.new()
	_check(not battle.start_stage(2) and not battle.start_stage(1, true), "no skipping locked stages")
	for stage in range(1, Campaign.STAGES + 1):
		var summary := Campaign.stage(stage)
		for pass_index in 2:
			_check(battle.start_stage(stage), "enter stage %d" % stage)
			for local in range(1, 6):
				if local > 1:
					_check(battle.begin_next_wave(), "enter wave %d" % local)
				var income := 0
				for entry: Array in battle._active_schedule:
					income += int(Campaign.SPECS[entry[1]].loot)
				var before := battle.coins
				_defeat_wave(battle)
				var payout := 0
				if local == 5:
					payout = int(summary.clear) + (int(summary.first) if pass_index == 0 else 0)
				_check(battle.coins == before + income + payout and battle.last_reward == payout,
					"full kill rewards and correct clear payout for stage %d wave %d pass %d" % [stage, local, pass_index])
			_check(battle.clears[str(stage)] == pass_index + 1, "each clear recorded once")
	_check(battle.phase == "won" and battle.start_stage(1, true), "final victory opens survival")
	var previous_clears := battle.clears.duplicate()
	for wave in range(1, 7):
		if wave > 1:
			_check(battle.begin_next_wave(), "next survival wave")
		var kills := battle.kills
		var survival_kills := battle.endless_kills
		var coins := battle.coins
		var expected := 0
		for entry: Array in battle._active_schedule:
			expected += int(Campaign.SPECS[entry[1]].loot)
		_defeat_wave(battle)
		_check(battle.coins == coins + expected and battle.last_reward == 0 and battle.clears == previous_clears,
			"survival pays kills only")
		_check(battle.phase == "intermission" and battle.best_wave == wave
			and battle.endless_kills - survival_kills == battle.kills - kills, "survival record and armory")


# Eliminate every scheduled foe without simulating a particular build or quiz
# strategy. Real kill, split, stage transition, and reward logic still runs.
func _defeat_wave(battle: Battle) -> void:
	battle._elapsed = float(battle._active_schedule.back()[0])
	battle._spawn_due()
	for round_index in 4:
		for enemy: Dictionary in battle.enemies.duplicate():
			battle._apply_hit(enemy, "crossbow", enemy.max_hp)
		if battle.enemies.is_empty():
			break
	var xp := battle.xp
	var level := battle.study_level
	battle.step(0.05)
	battle.drain_events()
	_check(battle.phase != "wave" and battle.xp == xp and battle.study_level == level,
		"a clear itself pays no XP")


func _check(test: bool, message: String) -> void:
	_checks += 1
	if not test:
		_failures += 1
		push_error(message)
