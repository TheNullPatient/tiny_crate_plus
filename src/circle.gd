@tool
extends CanvasItem


@export var radius := 16.0: set = set_radius
@export var offset := Vector2.ZERO
@export var is_solid := false
@export var points := 15: set = set_points
@export var width := 1.0: set = set_width

func _draw():
	if is_solid:
		draw_circle(offset, radius, Color.WHITE)
	else:
		draw_arc(offset, radius, 0, TAU, points + 1, Color.WHITE, width, false)

func set_radius(arg := radius):
	radius = arg
	queue_redraw()

func set_points(arg := points):
	points = arg
	queue_redraw()

func set_width(arg := width):
	width = arg
	queue_redraw()
