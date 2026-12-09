class_name DefenseStageCatalog
extends RefCounted

const Course = preload("res://game/course.gd")


static func get_stage(stage: int) -> Dictionary:
	var stages: Array = Course.data["stages"]
	return stages[clampi(stage, 1, stages.size()) - 1]
