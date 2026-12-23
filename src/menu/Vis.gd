extends VisibleOnScreenNotifier2D

var node_list := []

func _ready():
	connect("screen_entered", Callable(self, "enter"))
	connect("screen_exited", Callable(self, "enter"))

func enter():
	# Keep the notifier itself visible, otherwise Godot 4 stops tracking it
	# and it never emits screen_entered again.
	var on_screen := is_on_screen()
	for child in get_children():
		if child is CanvasItem:
			child.visible = on_screen
	for i in node_list:
		if is_instance_valid(i) and i is CanvasItem:
			i.visible = on_screen
