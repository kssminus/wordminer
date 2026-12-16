extends RefCounted
## Store the lesson cursor plus the physical board, including any reward in flight.
const Lesson = preload("res://game/lesson.gd")
var path := "user://word-bubble.cfg"
var unlocked := 1
var cleared := 0
var introduced := 0
var sfx := true
var music := true
var muted := false
var resume := {}
var missed := {}
var reviewed := {}


func read() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	cleared = clampi(int(cfg.get_value("game", "cleared", 0)), 0, Lesson.COUNT)
	unlocked = mini(Lesson.COUNT, cleared + 1)
	introduced = clampi(int(cfg.get_value("game", "introduced", cleared)), cleared, unlocked)
	sfx = cfg.get_value("sound", "effects", true)
	music = cfg.get_value("sound", "music", true)
	muted = cfg.get_value("sound", "muted", false)
	for key in ["missed", "reviewed"]:
		var stored = cfg.get_value("review", key, {})
		if stored is Dictionary:
			if key == "missed":
				missed = stored
			else:
				reviewed = stored
	var data = cfg.get_value("game", "resume", {})
	if data is Dictionary and data.has_all(["stage", "steps", "balls", "clock", "misses"]) \
			and data.stage is int and data.stage >= 1 and data.stage <= unlocked \
			and data.steps is int and data.steps >= 0 and data.steps <= 40 \
			and data.balls is Array and data.balls.size() <= 80:
		for b in data.balls:
			if not (b is Array and (b.size() == 5 or (b.size() == 6 and b[5] is float)) \
					and b[0] is String and b[1] is String \
					and b[2] is int and b[3] is Vector2 and b[4] is int):
				return
		# Earlier English builds saved the former "hit" labels on the board.
		if Lesson.Edition.english:
			for ball in data.balls:
				if ball[0] == "en-719":
					ball[1] = _updated_caption(ball[1])
			var reward = data.get("reward", {})
			if reward is Dictionary and reward.get("target") == "hit":
				reward.target = _updated_caption(reward.target)
				reward.text = _updated_caption(reward.text)
		resume = data
		introduced = maxi(introduced, data.stage)


static func _updated_caption(text: String) -> String:
	match text:
		"hit": return "table tennis"
		"치다": return "탁구"
		_: return text


func write() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("review", "missed", missed)
	cfg.set_value("review", "reviewed", reviewed)
	cfg.set_value("game", "cleared", cleared)
	cfg.set_value("game", "resume", resume)
	cfg.set_value("game", "introduced", introduced)
	cfg.set_value("sound", "effects", sfx)
	cfg.set_value("sound", "music", music)
	cfg.set_value("sound", "muted", muted)
	if cfg.save(path + ".tmp") != OK or DirAccess.rename_absolute(path + ".tmp", path) != OK:
		push_warning("게임 기록을 저장할 수 없어요.")

# A completed set is excluded until every introduced word has had a turn.
func review_pool(limit := Lesson.COUNT) -> Array[String]:
	var pool: Array[String] = []
	for level in range(mini(limit, introduced),0,-1):
		pool.append_array(Lesson.introduced_at(level))
	return pool


func review_count(limit: int) -> int:
	var count := 0
	for id in review_pool(limit):
		if reviewed.has(id):
			count += 1
	return count


func review_set(limit := Lesson.COUNT) -> Array[String]:
	var pool := review_pool(limit)
	var remaining := pool.filter(func(id): return not reviewed.has(id))
	if remaining.size() < Lesson.NEW_COUNT:
		for id in pool:
			reviewed.erase(id)
		remaining = pool
	var priority := remaining.filter(func(id): return missed.has(id))
	priority.append_array(remaining.filter(func(id): return not missed.has(id)))
	return priority.slice(0,Lesson.NEW_COUNT)
