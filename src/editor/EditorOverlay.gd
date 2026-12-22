extends Node2D

const CELL := 8

var level_size := Vector2(224, 128)
var cell := Vector2i.ZERO
var in_bounds := true
var erase_mode := false

func set_level_size(arg: Vector2) -> void:
	level_size = arg
	queue_redraw()

func set_cursor(arg_cell: Vector2i, arg_in_bounds: bool, arg_erase: bool) -> void:
	if cell == arg_cell and in_bounds == arg_in_bounds and erase_mode == arg_erase:
		return
	cell = arg_cell
	in_bounds = arg_in_bounds
	erase_mode = arg_erase
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, level_size), Color(1, 1, 1, 0.35), false, 1.0)

	var rect := Rect2(Vector2(cell) * CELL, Vector2(CELL, CELL))
	if !in_bounds:
		draw_rect(rect, Color(1, 0.35, 0.35, 0.55), false, 1.0)
		return

	var col := Color(1, 0.35, 0.35, 0.95) if erase_mode else Color(1, 1, 1, 0.9)
	draw_rect(rect, Color(col.r, col.g, col.b, 0.12))
	draw_rect(rect, col, false, 1.0)
