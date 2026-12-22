extends Node2D

const CELL := 8
const UNDO_LIMIT := 64
const HELP_TIME := 8.0
const TOAST_TIME := 2.2

const BRUSHES := [
	{"name": "solid", "type": "solid"},
	{"name": "brick", "type": "detail", "kind": 0},
	{"name": "grass", "type": "detail", "kind": 1},
	{"name": "wood", "type": "detail", "kind": 2},
	{"name": "spike", "type": "spike"},
	{"name": "player", "type": "actor", "actor": "player"},
	{"name": "exit", "type": "actor", "actor": "exit"},
	{"name": "box", "type": "actor", "actor": "box"},
	{"name": "note", "type": "actor", "actor": "note"},
	{"name": "sw red", "type": "actor", "actor": "switch_red"},
	{"name": "sw blue", "type": "actor", "actor": "switch_blue"},
	{"name": "blk red", "type": "actor", "actor": "block_red"},
	{"name": "blk blue", "type": "actor", "actor": "block_blue"},
	{"name": "pass", "type": "actor", "actor": "passthrough"},
	{"name": "spawn", "type": "actor", "actor": "spawner_red"},
	{"name": "erase", "type": "erase"},
]

enum Modal { NONE, NAME, LOAD, NEW, EXPORT, IMPORT, EXIT }

@onready var stage: Node2D = $Stage
@onready var solid_map: TileMap = $Stage/SolidTileMap
@onready var detail_map: TileMap = $Stage/DetailTileMap
@onready var spike_map: TileMap = $Stage/SpikeTileMap
@onready var actors_node: Node2D = $Stage/Actors
@onready var overlay: Node2D = $Overlay

@onready var info_label: Label = $HUD/Info
@onready var toast_label: Label = $HUD/Toast
@onready var help_label: Label = $HUD/Help
@onready var help_back: ColorRect = $HUD/HelpBack
@onready var modal_root: Control = $HUD/Modal
@onready var modal_label: Label = $HUD/Modal/Title
@onready var modal_hint: Label = $HUD/Modal/Hint
@onready var modal_input: LineEdit = $HUD/Modal/Input

var data: Dictionary = {}
var dirty := false

var brush_index := 0
var undo_stack: Array = []
var redo_stack: Array = []

var camera_pos := Vector2.ZERO
var zoom := 1.0

var is_painting := false
var paint_button := 0
var last_cell := Vector2i.ZERO
var stroke_started := false
var panning := false

var help_visible := true
var help_timer := HELP_TIME
var toast_time := 0.0

var modal := Modal.NONE
var load_names: Array = []
var load_index := 0

func _ready() -> void:
	if Shared.editor_level_data is Dictionary and !(Shared.editor_level_data as Dictionary).is_empty():
		data = LevelData.duplicate_level(Shared.editor_level_data)
		dirty = Shared.editor_level_dirty
	else:
		data = LevelData.new_level(LevelData.next_name())
		dirty = false

	modal_input.text_submitted.connect(Callable(self, "_on_modal_submit"))
	# Keep painted detail visible even when the game background option is off.
	detail_map.visible = true
	detail_map.modulate = Color.WHITE
	refresh_full()
	reset_camera()
	update_hud()
	show_help(true, true)

func _exit_tree() -> void:
	if data is Dictionary and !data.is_empty():
		Shared.editor_level_data = LevelData.duplicate_level(data)
		Shared.editor_level_dirty = dirty

func _process(delta: float) -> void:
	if toast_time > 0.0:
		toast_time = maxf(0.0, toast_time - delta)
		if toast_time == 0.0:
			toast_label.visible = false

	if help_timer > 0.0:
		help_timer = maxf(0.0, help_timer - delta)
		if help_timer == 0.0 and help_visible:
			help_visible = false
			update_hud()

	if modal == Modal.NONE:
		_update_hover()
		_keyboard_pan(delta)

	_apply_camera()

func _input(event: InputEvent) -> void:
	if modal == Modal.NONE:
		return
	if !(event is InputEventKey) or !event.pressed or event.echo:
		return

	if _is_key(event, KEY_ESCAPE):
		close_modal()
		get_viewport().set_input_as_handled()
		return

	if modal == Modal.LOAD:
		if _is_key(event, KEY_UP):
			if !load_names.is_empty():
				load_index = wrapi(load_index - 1, 0, load_names.size())
				modal_label.text = load_modal_text()
			get_viewport().set_input_as_handled()
		elif _is_key(event, KEY_DOWN):
			if !load_names.is_empty():
				load_index = wrapi(load_index + 1, 0, load_names.size())
				modal_label.text = load_modal_text()
			get_viewport().set_input_as_handled()
		elif _is_key(event, KEY_ENTER) or _is_key(event, KEY_KP_ENTER):
			load_selected()
			get_viewport().set_input_as_handled()
	elif modal == Modal.NEW or modal == Modal.EXIT:
		if _is_key(event, KEY_ENTER) or _is_key(event, KEY_KP_ENTER):
			if modal == Modal.NEW:
				confirm_new()
			else:
				exit_to_menu()
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if modal != Modal.NONE or Wipe.is_wipe:
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			set_zoom(zoom + 1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			set_zoom(zoom - 1.0)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				if is_painting:
					return
				var cell := world_to_cell(get_global_mouse_position())
				if LevelData.cell_in_bounds(cell, data):
					begin_stroke()
					is_painting = true
					paint_button = event.button_index
					last_cell = cell
					paint_cell(cell, event.button_index == MOUSE_BUTTON_RIGHT)
			elif is_painting and event.button_index == paint_button:
				is_painting = false
				stroke_started = false

	elif event is InputEventMouseMotion:
		if panning:
			camera_pos -= event.relative / zoom
		elif is_painting:
			var cell := world_to_cell(get_global_mouse_position())
			if cell != last_cell:
				paint_line(last_cell, cell)
				last_cell = cell

	elif event is InputEventKey and event.pressed and !event.echo:
		handle_key(event)

func handle_key(event: InputEventKey) -> void:
	var cmd := event.ctrl_pressed or event.meta_pressed

	if cmd:
		if _is_key(event, KEY_Z):
			if event.shift_pressed:
				redo()
			else:
				undo()
		elif _is_key(event, KEY_Y):
			redo()
		elif _is_key(event, KEY_S):
			save_level()
		elif _is_key(event, KEY_O):
			open_load_modal()
		elif _is_key(event, KEY_N):
			open_new_modal()
		return

	if _is_key(event, KEY_Q):
		cycle_brush(-1)
	elif _is_key(event, KEY_E) or _is_key(event, KEY_TAB):
		cycle_brush(1)
	elif _is_key(event, KEY_1):
		select_brush(0)
	elif _is_key(event, KEY_2):
		select_brush(1)
	elif _is_key(event, KEY_3):
		select_brush(2)
	elif _is_key(event, KEY_4):
		select_brush(3)
	elif _is_key(event, KEY_5):
		select_brush(4)
	elif _is_key(event, KEY_6):
		select_brush(5)
	elif _is_key(event, KEY_7):
		select_brush(6)
	elif _is_key(event, KEY_8):
		select_brush(7)
	elif _is_key(event, KEY_9):
		select_brush(8)
	elif _is_key(event, KEY_F):
		fill_at_cursor()
	elif _is_key(event, KEY_Z):
		undo()
	elif _is_key(event, KEY_Y):
		redo()
	elif _is_key(event, KEY_S):
		save_level()
	elif _is_key(event, KEY_L):
		open_load_modal()
	elif _is_key(event, KEY_N):
		open_new_modal()
	elif _is_key(event, KEY_R):
		open_name_modal()
	elif _is_key(event, KEY_X):
		open_export_modal()
	elif _is_key(event, KEY_I):
		open_import_modal()
	elif _is_key(event, KEY_P):
		cycle_palette()
	elif _is_key(event, KEY_H):
		show_help(!help_visible)
	elif _is_key(event, KEY_SPACE):
		playtest()
	elif _is_key(event, KEY_ESCAPE):
		open_exit_modal()

func _is_key(event: InputEventKey, key) -> bool:
	return int(event.keycode) == int(key) or int(event.physical_keycode) == int(key)

### View

func world_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(int(floorf(pos.x / CELL)), int(floorf(pos.y / CELL)))

func reset_camera() -> void:
	camera_pos = Vector2(
		float(int(data.get("width", LevelData.DEFAULT_WIDTH)) * CELL),
		float(int(data.get("height", LevelData.DEFAULT_HEIGHT)) * CELL)
	) * 0.5
	zoom = 1.0
	_apply_camera()

func _apply_camera() -> void:
	var level := Vector2(
		float(int(data.get("width", LevelData.DEFAULT_WIDTH)) * CELL),
		float(int(data.get("height", LevelData.DEFAULT_HEIGHT)) * CELL)
	)
	var view := get_viewport_rect().size
	var half := view * 0.5 / zoom
	var center := level * 0.5
	var min_center := Vector2(minf(half.x, center.x), minf(half.y, center.y))
	var max_center := Vector2(maxf(level.x - half.x, center.x), maxf(level.y - half.y, center.y))

	camera_pos.x = clampf(camera_pos.x, min_center.x, max_center.x)
	camera_pos.y = clampf(camera_pos.y, min_center.y, max_center.y)

	Shared.cam.bounds_upper = Vector2(-100000, -100000)
	Shared.cam.bounds_lower = Vector2(100000, 100000)
	Shared.cam.zoom = Vector2(zoom, zoom)
	Shared.cam.set_pos(camera_pos.round())

func _keyboard_pan(delta: float) -> void:
	var pan := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT):
		pan.x -= 1
	if Input.is_key_pressed(KEY_RIGHT):
		pan.x += 1
	if Input.is_key_pressed(KEY_UP):
		pan.y -= 1
	if Input.is_key_pressed(KEY_DOWN):
		pan.y += 1
	if pan != Vector2.ZERO:
		camera_pos += pan.normalized() * (160.0 * delta / zoom)

func set_zoom(arg: float) -> void:
	var next := clampf(arg, 1.0, 3.0)
	if is_equal_approx(next, zoom):
		return
	var view := get_viewport_rect().size
	var mouse := get_viewport().get_mouse_position() - view * 0.5
	var world_before := camera_pos + mouse / zoom
	zoom = next
	camera_pos = world_before - mouse / zoom
	update_hud()

func _update_hover() -> void:
	var cell := world_to_cell(get_global_mouse_position())
	var inside := LevelData.cell_in_bounds(cell, data)
	var erasing := str(BRUSHES[brush_index].get("type", "")) == "erase"
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		erasing = true
	overlay.set_cursor(cell, inside, erasing)

### Refresh

func refresh_tiles() -> void:
	LevelData.apply_tiles(solid_map, detail_map, spike_map, data)

func refresh_actors() -> void:
	LevelData.apply_actors(actors_node, data, true)

func refresh_full() -> void:
	stage.set_palette(clampi(int(data.get("palette", 0)), 0, 4))
	refresh_tiles()
	refresh_actors()
	overlay.set_level_size(Vector2(
		float(int(data.get("width", LevelData.DEFAULT_WIDTH)) * CELL),
		float(int(data.get("height", LevelData.DEFAULT_HEIGHT)) * CELL)
	))
	update_hud()

func update_hud() -> void:
	info_label.text = "%s%s  %s  pal%d  %dx%d  x%d" % [
		str(data.get("name", "level")),
		"*" if dirty else "",
		brush_name(),
		int(data.get("palette", 0)),
		int(data.get("width", LevelData.DEFAULT_WIDTH)),
		int(data.get("height", LevelData.DEFAULT_HEIGHT)),
		int(zoom),
	]
	help_label.text = "lmb paint   rmb erase   f fill   q/e brush   wheel zoom\nspace play   s save   l load   n new   r name   p palette\nx export   i import   z undo   y redo   arrows pan   h hide"
	help_label.visible = help_visible
	help_back.visible = help_visible
	toast_label.visible = toast_time > 0.0

func brush_name() -> String:
	return str(BRUSHES[brush_index].get("name", "?"))

func toast(msg: String) -> void:
	toast_label.text = msg
	toast_time = TOAST_TIME
	toast_label.visible = true

func show_help(arg: bool, auto_hide := false) -> void:
	help_visible = arg
	help_timer = HELP_TIME if auto_hide else 0.0
	update_hud()

func mark_dirty() -> void:
	if !dirty:
		dirty = true
	update_hud()

### Brushes

func cycle_brush(step: int) -> void:
	brush_index = wrapi(brush_index + step, 0, BRUSHES.size())
	update_hud()
	Audio.play("menu_scroll", 0.8, 1.2)

func select_brush(index: int) -> void:
	if index < 0 or index >= BRUSHES.size():
		return
	brush_index = index
	update_hud()
	Audio.play("menu_scroll2", 0.8, 1.2)

func begin_stroke() -> void:
	if stroke_started:
		return
	undo_stack.append(LevelData.duplicate_level(data))
	if undo_stack.size() > UNDO_LIMIT:
		undo_stack.pop_front()
	redo_stack.clear()
	stroke_started = true

func paint_line(from: Vector2i, to: Vector2i) -> void:
	var erase := paint_button == MOUSE_BUTTON_RIGHT
	var dx := absi(to.x - from.x)
	var dy := -absi(to.y - from.y)
	var sx := 1 if from.x < to.x else -1
	var sy := 1 if from.y < to.y else -1
	var err := dx + dy
	var cell := from
	while true:
		paint_cell(cell, erase)
		if cell == to:
			break
		var e2 := err * 2
		if e2 >= dy:
			err += dy
			cell.x += sx
		if e2 <= dx:
			err += dx
			cell.y += sy

func paint_cell(cell: Vector2i, erase: bool) -> bool:
	if !LevelData.cell_in_bounds(cell, data):
		return false

	var brush: Dictionary = BRUSHES[brush_index]
	var kind := str(brush.get("type", ""))
	if erase or kind == "erase":
		return erase_cell(cell)

	var changed := false
	match kind:
		"solid":
			if !data["solid"].has(cell):
				data["solid"][cell] = 1
				LevelData.put_solid_cell(solid_map, cell)
				changed = true
		"detail":
			var detail_kind := int(brush.get("kind", 0))
			if int(data["detail"].get(cell, -1)) != detail_kind:
				data["detail"][cell] = detail_kind
				LevelData.put_detail_cell(detail_map, cell, detail_kind)
				changed = true
		"spike":
			if !data["spikes"].has(cell):
				data["spikes"][cell] = 1
				LevelData.put_spike_cell(spike_map, cell)
				changed = true
		"actor":
			changed = place_actor(cell, str(brush.get("actor", "")))

	if changed:
		mark_dirty()
	return changed

func place_actor(cell: Vector2i, actor_type: String) -> bool:
	if !LevelData.ACTOR_SCENES.has(actor_type):
		return false

	for a in data["actors"]:
		if a is Dictionary:
			if str(a.get("type", "")) == actor_type and a.get("cell", Vector2i.ZERO) == cell:
				return false

	var unique := actor_type == "player" or actor_type == "exit"
	for i in range(data["actors"].size() - 1, -1, -1):
		var a = data["actors"][i]
		if !(a is Dictionary):
			continue
		var same_cell: bool = a.get("cell", Vector2i.ZERO) == cell
		var same_type: bool = unique and str(a.get("type", "")) == actor_type
		if same_cell or same_type:
			data["actors"].remove_at(i)

	data["actors"].append({"type": actor_type, "cell": cell})
	refresh_actors()
	return true

func erase_cell(cell: Vector2i) -> bool:
	var changed := false

	if data["solid"].has(cell):
		data["solid"].erase(cell)
		solid_map.erase_cell(0, cell)
		changed = true
	if data["detail"].has(cell):
		data["detail"].erase(cell)
		detail_map.erase_cell(0, cell)
		changed = true
	if data["spikes"].has(cell):
		data["spikes"].erase(cell)
		spike_map.erase_cell(0, cell)
		changed = true

	var actors_changed := false
	for i in range(data["actors"].size() - 1, -1, -1):
		var a = data["actors"][i]
		if a is Dictionary and a.get("cell", Vector2i.ZERO) == cell:
			data["actors"].remove_at(i)
			actors_changed = true

	if actors_changed:
		refresh_actors()
		changed = true
	if changed:
		mark_dirty()
	return changed

### Fill

func fill_at_cursor() -> void:
	var cell := world_to_cell(get_global_mouse_position())
	if !LevelData.cell_in_bounds(cell, data):
		toast("fill: outside level")
		return

	var brush: Dictionary = BRUSHES[brush_index]
	var kind := str(brush.get("type", ""))
	if kind == "actor":
		toast("fill: tile brushes only")
		return

	var before := LevelData.duplicate_level(data)
	var changed := false
	match kind:
		"solid":
			changed = flood_solid(cell)
		"detail":
			changed = flood_detail(cell, int(brush.get("kind", 0)))
		"spike":
			changed = flood_spike(cell)
		"erase":
			changed = flood_erase(cell)
		_:
			return

	if !changed:
		toast("fill: nothing to do")
		return

	undo_stack.append(before)
	if undo_stack.size() > UNDO_LIMIT:
		undo_stack.pop_front()
	redo_stack.clear()
	refresh_tiles()
	mark_dirty()
	toast("fill")
	Audio.play("menu_yes", 0.8, 1.2)

func _neighbors(cell: Vector2i) -> Array:
	return [cell + Vector2i.LEFT, cell + Vector2i.RIGHT, cell + Vector2i.UP, cell + Vector2i.DOWN]

func flood_solid(start: Vector2i) -> bool:
	if data["solid"].has(start):
		return false
	var queue: Array = [start]
	var seen := {}
	var changed := false
	while !queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		if seen.has(cell):
			continue
		seen[cell] = true
		if !LevelData.cell_in_bounds(cell, data) or data["solid"].has(cell):
			continue
		data["solid"][cell] = 1
		changed = true
		for n in _neighbors(cell):
			if !seen.has(n) and LevelData.cell_in_bounds(n, data) and !data["solid"].has(n):
				queue.append(n)
	return changed

func flood_detail(start: Vector2i, detail_kind: int) -> bool:
	if data["solid"].has(start):
		return false
	var target := int(data["detail"].get(start, -1))
	if target == detail_kind:
		return false
	var queue: Array = [start]
	var seen := {}
	var changed := false
	while !queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		if seen.has(cell):
			continue
		seen[cell] = true
		if !LevelData.cell_in_bounds(cell, data) or data["solid"].has(cell):
			continue
		if int(data["detail"].get(cell, -1)) != target:
			continue
		data["detail"][cell] = detail_kind
		changed = true
		for n in _neighbors(cell):
			if !seen.has(n) and LevelData.cell_in_bounds(n, data) and !data["solid"].has(n):
				queue.append(n)
	return changed

func flood_spike(start: Vector2i) -> bool:
	if data["spikes"].has(start) or data["solid"].has(start):
		return false
	var queue: Array = [start]
	var seen := {}
	var changed := false
	while !queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		if seen.has(cell):
			continue
		seen[cell] = true
		if !LevelData.cell_in_bounds(cell, data) or data["solid"].has(cell) or data["spikes"].has(cell):
			continue
		data["spikes"][cell] = 1
		changed = true
		for n in _neighbors(cell):
			if !seen.has(n) and LevelData.cell_in_bounds(n, data) and !data["solid"].has(n):
				queue.append(n)
	return changed

func flood_erase(start: Vector2i) -> bool:
	if data["solid"].has(start):
		return _flood_remove(start, "solid")
	if data["detail"].has(start):
		return _flood_remove(start, "detail")
	if data["spikes"].has(start):
		return _flood_remove(start, "spikes")
	return false

func _flood_remove(start: Vector2i, layer: String) -> bool:
	var target = data[layer].get(start)
	var queue: Array = [start]
	var seen := {}
	var changed := false
	while !queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		if seen.has(cell):
			continue
		seen[cell] = true
		if !LevelData.cell_in_bounds(cell, data):
			continue
		if data[layer].get(cell) != target:
			continue
		data[layer].erase(cell)
		changed = true
		for n in _neighbors(cell):
			if !seen.has(n) and LevelData.cell_in_bounds(n, data) and data[layer].get(n) == target:
				queue.append(n)
	return changed

### Undo

func undo() -> void:
	if undo_stack.is_empty():
		toast("undo: empty")
		return
	redo_stack.append(LevelData.duplicate_level(data))
	data = undo_stack.pop_back()
	dirty = true
	refresh_full()
	toast("undo")
	Audio.play("menu_scroll3", 0.8, 1.2)

func redo() -> void:
	if redo_stack.is_empty():
		toast("redo: empty")
		return
	undo_stack.append(LevelData.duplicate_level(data))
	data = redo_stack.pop_back()
	dirty = true
	refresh_full()
	toast("redo")
	Audio.play("menu_scroll3", 0.8, 1.2)

### Palette

func cycle_palette() -> void:
	data["palette"] = wrapi(int(data.get("palette", 0)) + 1, 0, 5)
	stage.set_palette(int(data["palette"]))
	mark_dirty()
	toast("palette " + str(int(data["palette"])))
	Audio.play("menu_scroll", 0.8, 1.2)

### Save / load / code

func save_level() -> void:
	var err := LevelData.save_level(data)
	if err == OK:
		dirty = false
		Shared.editor_level_data = LevelData.duplicate_level(data)
		Shared.editor_level_dirty = false
		update_hud()
		toast("saved " + str(data.get("name", "level")))
		Audio.play("menu_yes", 0.8, 1.2)
	else:
		toast("save failed: " + str(err))
		Audio.play("menu_random", 0.8, 1.2)

func open_name_modal() -> void:
	modal = Modal.NAME
	modal_root.visible = true
	modal_label.text = "level name:"
	modal_hint.text = "enter = ok   esc = cancel"
	modal_input.visible = true
	modal_input.editable = true
	modal_input.text = str(data.get("name", "level"))
	modal_input.placeholder_text = "name"
	modal_input.grab_focus()
	modal_input.select_all()

func open_load_modal() -> void:
	if Wipe.is_wipe:
		return
	load_names = LevelData.list_levels()
	load_index = clampi(load_index, 0, maxi(0, load_names.size() - 1))
	modal = Modal.LOAD
	modal_root.visible = true
	modal_input.visible = false
	modal_input.release_focus()
	modal_label.text = load_modal_text()
	modal_hint.text = "up/down choose   enter load   esc cancel"

func load_modal_text() -> String:
	if load_names.is_empty():
		return "no saved levels\n\nsave one with s first"
	var lines := ["load level (%d/%d):" % [load_index + 1, load_names.size()]]
	var start := clampi(load_index - 2, 0, maxi(0, load_names.size() - 5))
	var end := mini(load_names.size(), start + 5)
	for i in range(start, end):
		lines.append(("> " if i == load_index else "  ") + str(load_names[i]))
	return "\n".join(lines)

func load_selected() -> void:
	if load_names.is_empty():
		close_modal()
		return
	var level := LevelData.load_level(str(load_names[load_index]))
	if level.is_empty():
		close_modal()
		toast("load failed")
		Audio.play("menu_random", 0.8, 1.2)
		return
	data = level
	undo_stack.clear()
	redo_stack.clear()
	dirty = false
	Shared.editor_level_data = LevelData.duplicate_level(data)
	Shared.editor_level_dirty = false
	close_modal()
	refresh_full()
	reset_camera()
	toast("loaded " + str(data.get("name", "level")))
	Audio.play("menu_yes", 0.8, 1.2)

func open_new_modal() -> void:
	modal = Modal.NEW
	modal_root.visible = true
	modal_input.visible = false
	modal_input.release_focus()
	modal_label.text = "new level?\nunsaved changes will be lost"
	modal_hint.text = "enter = new   esc = cancel"

func confirm_new() -> void:
	data = LevelData.new_level(LevelData.next_name())
	undo_stack.clear()
	redo_stack.clear()
	dirty = false
	brush_index = 0
	Shared.editor_level_data = LevelData.duplicate_level(data)
	Shared.editor_level_dirty = false
	close_modal()
	refresh_full()
	reset_camera()
	toast("new level: " + str(data.get("name", "level")))
	Audio.play("menu_yes", 0.8, 1.2)

func open_export_modal() -> void:
	var code := LevelData.export_code(data)
	DisplayServer.clipboard_set(code)
	modal = Modal.EXPORT
	modal_root.visible = true
	modal_label.text = "export code (copied):"
	modal_hint.text = "ctrl+c copy   enter/esc close"
	modal_input.visible = true
	modal_input.editable = true
	modal_input.text = code
	modal_input.grab_focus()
	modal_input.select_all()

func open_import_modal() -> void:
	modal = Modal.IMPORT
	modal_root.visible = true
	modal_label.text = "import code:"
	modal_hint.text = "paste code   enter import   esc cancel"
	modal_input.visible = true
	modal_input.editable = true
	modal_input.text = ""
	modal_input.placeholder_text = "TC1:... or JSON"
	modal_input.grab_focus()

func close_modal() -> void:
	modal = Modal.NONE
	modal_root.visible = false
	modal_input.release_focus()
	modal_input.text = ""

func _on_modal_submit(text: String) -> void:
	if modal == Modal.NAME:
		var new_name := LevelData.safe_file_name(text.strip_edges())
		if new_name != str(data.get("name", "")):
			data["name"] = new_name
			dirty = true
		close_modal()
		update_hud()
		toast("name: " + new_name)
		Audio.play("menu_yes", 0.8, 1.2)
	elif modal == Modal.IMPORT:
		var level := LevelData.import_code(text)
		if level.is_empty():
			close_modal()
			toast("invalid level code")
			Audio.play("menu_random", 0.8, 1.2)
			return
		data = level
		undo_stack.clear()
		redo_stack.clear()
		dirty = true
		Shared.editor_level_data = LevelData.duplicate_level(data)
		Shared.editor_level_dirty = true
		close_modal()
		refresh_full()
		reset_camera()
		toast("imported " + str(data.get("name", "level")))
		Audio.play("menu_yes", 0.8, 1.2)
	elif modal == Modal.EXPORT:
		close_modal()

### Play / exit

func has_player() -> bool:
	for a in data.get("actors", []):
		if a is Dictionary and str(a.get("type", "")) == "player":
			return true
	return false

func playtest() -> void:
	if Wipe.is_wipe:
		return
	if !has_player():
		toast("place a player first")
		Audio.play("menu_random", 0.8, 1.2)
		return
	Shared.editor_level_data = LevelData.duplicate_level(data)
	Shared.editor_level_dirty = dirty
	Audio.play("menu_play", 0.9, 1.1)
	Shared.wipe_scene(Shared.editor_play_path)

func open_exit_modal() -> void:
	modal = Modal.EXIT
	modal_root.visible = true
	modal_input.visible = false
	modal_input.release_focus()
	modal_label.text = "exit to main menu?"
	modal_hint.text = "enter = exit   esc = cancel"

func exit_to_menu() -> void:
	if Wipe.is_wipe:
		return
	Shared.editor_level_data = LevelData.duplicate_level(data)
	Shared.editor_level_dirty = dirty
	Audio.play("menu_exit", 0.9, 1.1)
	Shared.wipe_scene(Shared.main_menu_path)
