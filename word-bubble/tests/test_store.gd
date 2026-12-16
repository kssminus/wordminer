extends SceneTree
## Isolated state machine and touch tests. This file is excluded from all exports.
const Main = preload("res://game/main.gd")
class FakeStore:
	extends RefCounted
	signal store_result(status: String)
	var cached := false
	var calls := []
	func cachedFull(): return cached
	func queryOwned(): calls.append("query")
	func restoreFull(): calls.append("restore")
	func buyFull(): calls.append("buy")
	func respond(status: String):
		store_result.emit(status)

var g := Main.new()
var store := FakeStore.new()
var failures := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(reason)


func draw_frame() -> void:
	await process_frame
	await process_frame


func tap(key: String) -> void:
	await draw_frame()
	if not g.hud.buttons.has(key):
		check(false, "Missing %s in %s" % [key, g.screen])
		return
	g.tap(g.hud.buttons[key].get_center())


func approve() -> void:
	await tap("guardian")
	var question := g.guard_question.split(" ")
	if question.size() < 3:
		check(false, "missing guardian question")
		return
	for n in str(int(question[0]) + int(question[2])):
		await tap("digit" + n)
	await tap("check")
	check(g.screen == "confirm_purchase", "separate checkout confirmation")


func run() -> void:
	g.record.path = "user://word-bubble-shop-%d.cfg" % OS.get_process_id()
	g.record.muted = true
	g.access.limited = true
	g.access._store = store
	root.add_child(g)
	check(g.access.busy and store.calls == ["query"], "automatic lookup only")
	store.respond("empty")
	await tap("stages")
	await tap("stage6")
	check(g.screen == "shop" and not g.access.full, "paid preview opens shop")
	await tap("back")
	check(g.screen == "stages", "return to stage selection")
	await tap("back")
	for i in range(1, 6):
		g.start(i)
		check(g.screen == "play", "free stage %d" % i)
		g._finish(true)
	await draw_frame()
	check(not g.hud.buttons.has("next") and g.record.unlocked == 6, "end of trial")
	await tap("shop")
	await tap("guardian")
	await tap("digit1")
	await tap("erase")
	await tap("digit0")
	await tap("check")
	check(g.screen == "guardian" and not g.guard_message.is_empty(), "wrong arithmetic")
	await tap("back")
	await approve()
	await tap("back")
	check(store.calls == ["query"], "back never starts payment")
	await approve()
	g._approved_until = 0
	await tap("buy")
	check(store.calls == ["query"], "expired approval")
	for status in ["cancelled", "price_mismatch", "error", "pending", "owned"]:
		await approve()
		var count: int = store.calls.size()
		await tap("buy")
		g.access.purchase()
		g.access.restore()
		check(store.calls.size() == count+1 and store.calls.back()=="buy", "one request in flight")
		store.respond(status)
		check(g.access.full == (status == "owned") and not g.access.busy, "result " + status)
	await tap("back")
	check(g.screen == "win", "return after purchase")
	await tap("next")
	check(g.screen == "study" and g.study.lesson.stage == 6, "sixth lesson available")
	g.sound.stop_voice()
	# With --fixed-fps, simulation can finish before the real audio thread mixes.
	OS.delay_msec(150)
	g.start(6)
	g.access.refresh()
	store.respond("unavailable")
	check(g.access.full and g.screen == "play", "transient failure preserves ownership")
	g.access.refresh()
	store.respond("empty")
	check(g.screen == "home" and not g.access.full and g.record.resume.stage == 6, "refund preserves progress")
	g.start(6, true)
	check(g.screen == "shop", "direct resume locked")
	await tap("back")
	g.study.open(6,"home")
	check(g.screen == "shop", "paid study locked")
	await tap("back")
	var paid_id: String = g.Lesson.introduced_at(6)[0]
	g.record.reviewed[paid_id] = true
	g.record.missed[paid_id] = true
	for id in g.record.review_pool(5):
		g.record.reviewed[id] = true
	await tap("collection")
	check(g.study.words.size() == 5 and not g.study.words.has(paid_id) and g.study.lesson.stage == 5, "review is free only")
	check(g.record.reviewed.has(paid_id) and g.record.review_count(5) == 0, "paid review history retained")
	await tap("back")
	await tap("shop")
	await tap("restore")
	check(store.calls.back() == "restore", "restore never buys")
	store.respond("owned")
	await tap("home")
	await tap("resume")
	check(g.screen == "play" and g.lesson.stage == 6, "restore saved game")
	g.navigate("home")
	await tap("settings")
	await tap("shop")
	await tap("restore")
	store.respond("unavailable")
	check(g.access.full, "restore failure does not revoke")
	await tap("restore")
	store.respond("empty")
	check(not g.access.full, "confirmed empty revokes")
	g.access.refresh()
	store.respond("unconfigured")
	await draw_frame()
	check(not g.hud.buttons.has("guardian") and not g.hud.buttons.has("buy"), "no checkout in unconfigured build")
	await tap("back")
	check(g.screen == "settings", "upper back button works without a key")
	var offline = g.access.get_script().new()
	offline.limited = true
	offline._store = FakeStore.new()
	offline._store.cached = true
	offline.connect_store()
	offline._store.respond("unavailable")
	check(offline.full, "offline signed receipt retained")
	g.queue_free()
	await create_timer(.25).timeout
	DirAccess.remove_absolute("user://word-bubble-shop-%d.cfg" % OS.get_process_id())
	print("Store: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
