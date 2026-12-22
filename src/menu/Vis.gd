extends VisibleOnScreenNotifier2D

var node_list = [self]

func _ready():
	connect("screen_entered", Callable(self, "enter"))
	connect("screen_exited", Callable(self, "enter"))

func enter():
	for i in node_list:
		i.visible = is_on_screen()
