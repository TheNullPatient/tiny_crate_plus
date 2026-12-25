@tool
extends Node2D

@export var bounds := Rect2(0, 0, 0, 0): set = _set_bounds

var cam
var rect : Rect2
var screen = Vector2(228, 128)

func _ready():
	if Engine.is_editor_hint(): return
	rect = Rect2(-screen/2, screen)
	
	if (!Shared.is_level_select or get_parent().name == "Select") and is_instance_valid(Shared.cam):
		cam = Shared.cam
		cam.bounds_upper = position - bounds.position
		cam.bounds_lower = bounds.size + position
		
		cam.set_pos(global_position)
		# Godot 4 inverted Camera2D.zoom compared to Godot 3: values above 1
		# zoom in, while the scenes still express zoom as Node2D scale (< 1
		# meant zoomed in on Godot 3). Convert so Creator's 0.5 scale stays 2x.
		cam.zoom = Vector2(
			1.0 / scale.x if not is_zero_approx(scale.x) else 1.0,
			1.0 / scale.y if not is_zero_approx(scale.y) else 1.0
		)
		
		print("CamBounds upper: ", cam.bounds_upper, " lower: ", cam.bounds_lower)

func _set_bounds(arg):
	bounds.position.x = abs(arg.position.x)
	bounds.position.y = abs(arg.position.y)
	bounds.size.x = abs(arg.size.x)
	bounds.size.y = abs(arg.size.y)
	queue_redraw()

func _draw():
	if Engine.is_editor_hint():
		draw_rect(Rect2(-bounds.position.x - (screen.x/2), -bounds.position.y - (screen.y/2), screen.x + bounds.size.x + bounds.position.x, screen.y + bounds.size.y + bounds.position.y), Color.RED, false)
		draw_rect(rect, Color.YELLOW, false)
