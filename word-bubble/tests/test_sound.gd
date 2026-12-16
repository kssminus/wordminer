extends SceneTree

const Edition = preload("res://game/edition.gd")
const Sound := preload("res://game/sound.gd")


func _initialize() -> void:
	_test.call_deferred()


func _test() -> void:
	var audio := Sound.new()
	root.add_child(audio)
	assert(audio._music.playing)
	audio.configure(false, false)
	assert(not audio._music.playing)
	assert(audio._music.stream.loop)
	assert(absf(audio._music.stream.get_length() - 40) < .1)
	assert(audio._effects.size() == 11)
	audio.play("pop")
	assert(not audio._effects["pop"].playing)
	audio.configure(true, true)
	assert(audio._music.playing)
	for key in audio._effects:
		var player := audio._effects[key]
		assert(player.stream.get_length() > .05)
		audio.play(key)
		assert(player.playing)
	var last_bounce := audio._last_play["bounce"]
	audio.play("bounce")
	assert(audio._last_play["bounce"] == last_bounce)
	var first := "res://content/audio/%s.mp3" % Edition.word_id(1)
	var second := "res://content/audio/%s.mp3" % Edition.word_id(2)
	audio.speak(first)
	assert(audio._voice.playing and audio._music.volume_db < Sound.MUSIC_DB)
	for player in audio._effects.values():
		assert(not player.playing)
	audio.configure(false, false)
	assert(not audio._music.playing and audio._voice.playing)
	audio.speak(second)
	assert(audio._voice.playing and audio._voice.stream.resource_path == second)
	await audio._voice.finished
	assert(audio._music.volume_db == Sound.MUSIC_DB)
	audio.speak(second)
	audio.stop_voice()
	assert(not audio._voice.playing and audio._music.volume_db == Sound.MUSIC_DB)
	audio.queue_free()
	await create_timer(.26).timeout
	print("Sound OK — 11 effects, loop, cooldown, toggles, voice replay and mix")
	quit()
