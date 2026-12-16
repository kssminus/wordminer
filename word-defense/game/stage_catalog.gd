class_name DefenseStageCatalog
extends RefCounted

const Campaign = preload("res://game/campaign.gd")


static func get_stage(stage: int) -> Dictionary:
	return Campaign.stage(stage)
