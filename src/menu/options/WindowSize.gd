extends CanvasItem

@onready var label_scale := $Scale
@onready var label_res := $Resolution

var cursor = 0

func _ready():
	get_window().connect("size_changed", Callable(self, "size_changed"))
	await get_tree().process_frame
	
	size_changed()

func scroll(arg = 1):
	cursor = clamp(cursor + arg, 1, 32)
	get_window().size = Shared.view_size * cursor
	Shared.set_window_option()
	size_changed()
	Audio.play("menu_scroll2", 0.7, 1.4)

func size_changed():
	var view_size = get_window().size
	label_res.text = str(view_size.x) + " x " + str(view_size.y)
	
	cursor = int(floor(view_size.y / Shared.view_size.y))
	label_scale.text = str(cursor) + "x" if Vector2(get_window().size) == Shared.view_size * cursor else ""
