extends "res://game/quiz_bank.gd"
## Pin a prompt type for UI scenarios that need a particular audio or layout state.

var fixed_mode := ""


func make_supply_question() -> Dictionary:
	if fixed_mode.is_empty():
		return super.make_supply_question()
	return make_question(fixed_mode)
