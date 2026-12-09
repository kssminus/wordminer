extends SceneTree
## Validate both the actual stream bindings and the sound emitted by a combat event.

const BattleView = preload("res://game/battle_view.gd")
const AUDIO_DIR := "res://assets/sfx/"

class Recorder extends Node:
	var calls: Array[String] = []

	func play(key: String) -> void:
		calls.append(key)

var _count := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, description: String) -> void:
	_count += 1
	if not condition:
		_failed += 1
		push_error(description)


func _run() -> void:
	var field := BattleView.new()
	root.add_child(field)
	var audio: Node = field._audio
	var clips := {
		"bow": "bow-release.wav",
		"sling": "sling-release.wav",
		"crossbow": "crossbow-release.wav",
		"flesh_hit": "arrow-impact.wav",
		"wood_hit": "wood-shield-impact.wav",
		"trap": "trap-set.wav",
	}
	for key in clips:
		var stream: AudioStream = audio._players[key].stream
		_expect(stream is AudioStreamWAV and stream.resource_path == AUDIO_DIR + clips[key]
			and stream.get_length() > 0.15 and stream.get_length() < 0.4,
			"Expected short recording for %s" % key)
	var alt: AudioStream = audio._alternate_players["flesh_hit"].stream
	_expect(alt.resource_path == AUDIO_DIR + "arrow-impact-alt.wav"
		and alt != audio._players["flesh_hit"].stream, "Body impacts alternate two different cuts")
	_expect(audio._players["metal_hit"].stream.resource_path.is_empty(), "Metal hits keep the synthesized sound")
	_expect(audio._players["trap_slow"].stream.resource_path.is_empty()
		and absf(audio._players["trap_slow"].stream.get_length() - 0.355) < 1.0 / 22050.0,
		"The slow cue is a short, separate synthesized effect")
	var finale_player: AudioStreamPlayer = audio._players["level_up"]
	var finale := finale_player.stream as AudioStreamWAV
	_expect(finale != null and finale.resource_path == AUDIO_DIR + "level-up-grand-finale.wav"
		and finale.stereo and finale.mix_rate == 44100 and is_equal_approx(finale.get_length(), 2.24),
		"Level-ups use the full stereo Grand Finale recording")
	var normal_db := finale_player.volume_db
	audio.duck_for_voice(true)
	_expect(is_equal_approx(finale_player.volume_db, normal_db - 11.0),
		"Grand Finale ducks by 11 dB under the answer pronunciation")
	_expect(is_equal_approx(audio._players["crossbow"].volume_db, -23.5),
		"Recorded crossbow uses existing pronunciation ducking")
	audio.duck_for_voice(false)
	_expect(is_equal_approx(finale_player.volume_db, normal_db), "Grand Finale recovers its normal volume")

	var recorder := Recorder.new()
	field.add_child(recorder)
	field._audio = recorder
	var surfaces := {
		"armor": "metal_hit",
		"boss": "metal_hit",
		"shield": "wood_hit",
		"walker": "flesh_hit",
		"runner": "flesh_hit",
		"dog": "flesh_hit",
		"bear": "flesh_hit",
		"smith": "metal_hit",
		"warden": "metal_hit",
		"courier": "flesh_hit",
		"herbalist": "flesh_hit",
		"pilgrim": "flesh_hit",
		"ferryman": "flesh_hit",
		"banshee": "flesh_hit",
		"matriarch": "flesh_hit",
		"staglord": "flesh_hit",
	}
	for weapon in ["bow", "sling", "crossbow"]:
		field.consume_event({"type": "fire", "weapon": weapon, "x": 0.42})
		_expect(recorder.calls == [weapon], "%s keeps its own launch cue" % weapon)
		recorder.calls.clear()
		for enemy in surfaces:
			field.consume_event({"type": "hit", "weapon": weapon, "kind": enemy, "damage": 1.0, "x": 0.42})
			_expect(recorder.calls == [surfaces[enemy]], "%s hits %s by surface, not by weapon" % [weapon, enemy])
			recorder.calls.clear()
	field.consume_event({"type": "trap_set", "weapon": "trap", "x": 0.42})
	_expect(recorder.calls == ["trap"], "Installing the trap plays the mechanism clip only")
	recorder.calls.clear()
	field.consume_event({"type": "trap_trigger", "weapon": "trap", "x": 0.42})
	field.consume_event({"type": "hit", "weapon": "trap", "kind": "armor", "damage": 1.0, "x": 0.42})
	_expect(recorder.calls == ["trap_slow"], "Triggering the trap plays the slow cue once, without a projectile impact")
	field.queue_free()
	print("Word Defense impact audio: %d/%d checks." % [_count - _failed, _count])
	quit(0 if _failed == 0 else 1)
