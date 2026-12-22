@tool
extends Actor
class_name Switch

@export var color := "red"

var is_on := false
var is_last := false

@onready var node_sprite : Sprite2D = $Sprite2D
@onready var node_audio : AudioStreamPlayer2D = $AudioStreamPlayer2D

signal press
signal release

func _enter_tree():
	super._enter_tree()
	if Engine.is_editor_hint() or Shared.is_level_select: return
	add_to_group("switch_" + color)

func _physics_process(delta):
	super._physics_process(delta)
	if Engine.is_editor_hint() or Shared.is_level_select: return
	
	is_last = is_on
	is_on = is_area_solid_actor(position.x, position.y)
	
	if is_on:
		if is_last:
			pass
		else:
			press_on()
	else:
		if is_last:
			release_off()
		else:
			pass

func noise():
	node_audio.pitch_scale = 1 + randf_range(-0.2, 0.2)
	node_audio.play()

func press_on():
	noise()
	node_sprite.position.y = 2
	press.emit()

func release_off():
	noise()
	node_sprite.position.y = 0
	release.emit()






