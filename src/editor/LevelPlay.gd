extends Node2D

func _ready() -> void:
	var data = Shared.editor_level_data
	if !(data is Dictionary) or data.is_empty():
		data = LevelData.new_level("level_1")
	LevelData.build_play_stage(self, data)
