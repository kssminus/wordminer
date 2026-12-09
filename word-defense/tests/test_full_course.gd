extends SceneTree
## The same exercise runs against each packaged language.

const Course = preload("res://game/course.gd")
const Battle = preload("res://game/battle_model.gd")
const Quiz = preload("res://game/quiz_bank.gd")

func _initialize() -> void:
	var bank := Quiz.new(97)
	var failures := 0
	var global_wave := 0
	for index in Battle.stage_count():
		var stage: Dictionary = Course.data.stages[index]
		var waves := Battle.waves_in_stage(index + 1)
		for local in range(1, waves + 1):
			global_wave += 1
			bank.apply_campaign_stage(stage, local, waves)
			if Battle.stage_for_wave(global_wave) != index + 1 or Battle.stage_wave_for_wave(global_wave) != local:
				push_error("Invalid wave boundary at %d" % global_wave)
				failures += 1
			if stage.has("unlockThrough"):
				var batch: int = stage.words.size()
				var expected := maxi(Quiz.INITIAL_WORDS, int(stage.unlockThrough) - batch + ceili(float(batch * local) / waves))
				if bank.unlocked_count != expected:
					push_error("Stage %d wave %d unlocked %d words, expected %d" % [index + 1, local, bank.unlocked_count, expected])
					failures += 1
	for mode in ["meaning", "reverse", "cloze", Course.crossbow_mode()]:
		var card := bank.make_question(mode)
		if card.get("mode") != mode or card.answer_index < 0 or not ResourceLoader.exists(card.word_audio):
			push_error("Missing playable card or recording for %s" % mode)
			failures += 1
	if bank.unlocked_count != Course.data.entries.size() or bank.entries.size() != bank.unlocked_count or global_wave != Battle.total_waves():
		push_error("Final review does not reach the full course")
		failures += 1
	print("Full course: %s, %d stages, %d waves, %d words, %d errors" % [Course.data.language, Battle.stage_count(), global_wave, bank.unlocked_count, failures])
	quit(1 if failures else 0)
