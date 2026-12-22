class_name LevelData
extends RefCounted

const CELL := 8
const VERSION := 1
const DEFAULT_WIDTH := 28
const DEFAULT_HEIGHT := 16
const MAX_SIZE := 64

const SOLID_SCENE := preload("res://src/stage/SolidTileMap.tscn")
const DETAIL_SCENE := preload("res://src/stage/DetailTileMap.tscn")
const SPIKE_SCENE := preload("res://src/stage/SpikeTileMap.tscn")

const DETAIL_SOURCES := [4, 5, 6]
const DETAIL_ATLAS := [
	[Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)],
	[Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)],
	[Vector2i(0, 3)],
]

const ACTOR_SCENES := {
	"player": "res://src/actor/Player.tscn",
	"exit": "res://src/actor/Exit.tscn",
	"box": "res://src/actor/Box.tscn",
	"note": "res://src/actor/Note.tscn",
	"switch_red": "res://src/actor/Switch.tscn",
	"switch_blue": "res://src/actor/SwitchBlue.tscn",
	"block_red": "res://src/actor/SwitchBlock.tscn",
	"block_blue": "res://src/actor/SwitchBlockBlue.tscn",
	"passthrough": "res://src/actor/Passthrough.tscn",
	"spawner_red": "res://src/actor/BoxSpawner.tscn",
}

static func new_level(level_name := "level_1", w := DEFAULT_WIDTH, h := DEFAULT_HEIGHT) -> Dictionary:
	w = clamp(w, 4, MAX_SIZE)
	h = clamp(h, 4, MAX_SIZE)
	var data := {
		"version": VERSION,
		"name": level_name,
		"width": w,
		"height": h,
		"palette": 0,
		"solid": {},
		"detail": {},
		"spikes": {},
		"actors": [],
	}
	for x in w:
		data["solid"][Vector2i(x, h - 1)] = 1
	data["actors"].append({"type": "player", "cell": Vector2i(2, h - 2)})
	data["actors"].append({"type": "exit", "cell": Vector2i(w - 3, h - 2)})
	return data

static func duplicate_level(data: Dictionary) -> Dictionary:
	var out := {
		"version": int(data.get("version", VERSION)),
		"name": str(data.get("name", "level_1")),
		"width": int(data.get("width", DEFAULT_WIDTH)),
		"height": int(data.get("height", DEFAULT_HEIGHT)),
		"palette": int(data.get("palette", 0)),
		"solid": (data.get("solid", {}) as Dictionary).duplicate(),
		"detail": (data.get("detail", {}) as Dictionary).duplicate(),
		"spikes": (data.get("spikes", {}) as Dictionary).duplicate(),
		"actors": [],
	}
	for a in data.get("actors", []):
		if a is Dictionary:
			out["actors"].append({"type": str(a.get("type", "")), "cell": a.get("cell", Vector2i.ZERO)})
	return out

static func cell_in_bounds(cell: Vector2i, data: Dictionary) -> bool:
	var w := int(data.get("width", DEFAULT_WIDTH))
	var h := int(data.get("height", DEFAULT_HEIGHT))
	return cell.x >= 0 and cell.y >= 0 and cell.x < w and cell.y < h

### JSON / text conversion

static func encode(data: Dictionary) -> Dictionary:
	var solid := []
	for cell in data.get("solid", {}).keys():
		solid.append([cell.x, cell.y])
	solid.sort_custom(func(a, b): return a[1] < b[1] if a[1] != b[1] else a[0] < b[0])

	var detail := []
	for cell in data.get("detail", {}).keys():
		detail.append([cell.x, cell.y, int(data["detail"][cell])])
	detail.sort_custom(func(a, b): return a[1] < b[1] if a[1] != b[1] else a[0] < b[0])

	var spikes := []
	for cell in data.get("spikes", {}).keys():
		spikes.append([cell.x, cell.y])
	spikes.sort_custom(func(a, b): return a[1] < b[1] if a[1] != b[1] else a[0] < b[0])

	var actors := []
	for a in data.get("actors", []):
		if a is Dictionary:
			var c: Vector2i = a.get("cell", Vector2i.ZERO)
			actors.append({"type": str(a.get("type", "")), "x": c.x, "y": c.y})
	actors.sort_custom(func(a, b):
		if a["y"] != b["y"]:
			return a["y"] < b["y"]
		if a["x"] != b["x"]:
			return a["x"] < b["x"]
		return a["type"] < b["type"]
	)

	return {
		"version": int(data.get("version", VERSION)),
		"name": str(data.get("name", "level_1")),
		"width": int(data.get("width", DEFAULT_WIDTH)),
		"height": int(data.get("height", DEFAULT_HEIGHT)),
		"palette": int(data.get("palette", 0)),
		"solid": solid,
		"detail": detail,
		"spikes": spikes,
		"actors": actors,
	}

static func decode(encoded: Dictionary) -> Dictionary:
	if encoded.is_empty():
		return {}
	var w: int = clampi(int(encoded.get("width", DEFAULT_WIDTH)), 4, MAX_SIZE)
	var h: int = clampi(int(encoded.get("height", DEFAULT_HEIGHT)), 4, MAX_SIZE)
	var level_name := str(encoded.get("name", "level_1")).strip_edges()
	if level_name == "":
		level_name = "level_1"
	var data := {
		"version": VERSION,
		"name": level_name,
		"width": w,
		"height": h,
		"palette": clamp(int(encoded.get("palette", 0)), 0, 4),
		"solid": {},
		"detail": {},
		"spikes": {},
		"actors": [],
	}
	var solid = encoded.get("solid", [])
	if solid is Array:
		for item in solid:
			if item is Array and item.size() >= 2:
				var cell := Vector2i(int(item[0]), int(item[1]))
				if cell_in_bounds(cell, data):
					data["solid"][cell] = 1
	var detail = encoded.get("detail", [])
	if detail is Array:
		for item in detail:
			if item is Array and item.size() >= 3:
				var cell := Vector2i(int(item[0]), int(item[1]))
				if cell_in_bounds(cell, data):
					data["detail"][cell] = clamp(int(item[2]), 0, DETAIL_SOURCES.size() - 1)
	var spikes = encoded.get("spikes", [])
	if spikes is Array:
		for item in spikes:
			if item is Array and item.size() >= 2:
				var cell := Vector2i(int(item[0]), int(item[1]))
				if cell_in_bounds(cell, data):
					data["spikes"][cell] = 1
	var actors = encoded.get("actors", [])
	if actors is Array:
		for item in actors:
			if item is Dictionary:
				var t := str(item.get("type", ""))
				if not ACTOR_SCENES.has(t):
					continue
				var cell := Vector2i(int(item.get("x", -1)), int(item.get("y", -1)))
				if cell_in_bounds(cell, data):
					data["actors"].append({"type": t, "cell": cell})
	return data

static func export_code(data: Dictionary) -> String:
	var json := JSON.stringify(encode(data))
	return "TC1:" + Marshalls.raw_to_base64(json.to_utf8_buffer())

static func import_code(code: String) -> Dictionary:
	var text := code.strip_edges()
	if text == "":
		return {}
	if text.begins_with("TC1:"):
		var payload := text.substr(4).replace("\n", "").replace("\r", "").strip_edges()
		var raw := Marshalls.base64_to_raw(payload)
		if raw.is_empty():
			return {}
		text = raw.get_string_from_utf8()
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary:
		var data := decode(parsed)
		if not data.is_empty():
			return data
	return {}

### Files

static func get_map_dir() -> String:
	if OS.has_feature("template"):
		return "user://user_maps/"
	return "res://src/user_maps/"

static func safe_file_name(level_name: String) -> String:
	var out := ""
	var allowed := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"
	for i in level_name.length():
		var ch := level_name.substr(i, 1)
		if allowed.contains(ch):
			out += ch
		else:
			out += "_"
	out = out.strip_edges()
	if out == "":
		out = "level"
	return out

static func list_levels() -> Array:
	var out := []
	var dir := DirAccess.open(get_map_dir())
	if dir != null:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if !dir.current_is_dir() and fname.ends_with(".json"):
				out.append(fname.get_basename())
			fname = dir.get_next()
		dir.list_dir_end()
	out.sort()
	return out

static func next_name() -> String:
	var max_n := 0
	for level_name in list_levels():
		if str(level_name).begins_with("level_"):
			var suffix: String = str(level_name).substr(6)
			if suffix.is_valid_int():
				max_n = max(max_n, int(suffix))
	return "level_" + str(max_n + 1)

static func save_level(data: Dictionary) -> int:
	var dir := get_map_dir()
	var mk := DirAccess.make_dir_recursive_absolute(dir)
	if mk != OK and mk != ERR_ALREADY_EXISTS:
		return mk
	var fname := safe_file_name(str(data.get("name", "level")))
	data["name"] = fname
	var file := FileAccess.open(dir + fname + ".json", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(encode(data), "\t"))
	file.close()
	return OK

static func load_level(level_name: String) -> Dictionary:
	var fname := safe_file_name(level_name)
	var path := get_map_dir() + fname + ".json"
	if !FileAccess.file_exists(path):
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {}
	var data := decode(parsed)
	if data.is_empty():
		return {}
	data["name"] = fname
	return data

### Tiles and actors

static func put_solid_cell(map: TileMap, cell: Vector2i) -> void:
	if map == null or map.tile_set == null:
		return
	var ax := posmod(cell.x * 3 + cell.y * 5, 2)
	var alt := posmod(cell.x * 7 + cell.y * 11, 8)
	map.set_cell(0, cell, 0, Vector2i(ax, 0), alt)

static func put_detail_cell(map: TileMap, cell: Vector2i, kind: int) -> void:
	if map == null or map.tile_set == null:
		return
	kind = clamp(kind, 0, DETAIL_SOURCES.size() - 1)
	var atlas_list: Array = DETAIL_ATLAS[kind]
	var ax := posmod(cell.x * 5 + cell.y * 3, atlas_list.size())
	var alt := posmod(cell.x * 11 + cell.y * 7, 8)
	map.set_cell(0, cell, int(DETAIL_SOURCES[kind]), atlas_list[ax], alt)

static func put_spike_cell(map: TileMap, cell: Vector2i) -> void:
	if map == null or map.tile_set == null:
		return
	map.set_cell(0, cell, 0, Vector2i(2, 0), 0)

static func apply_tiles(solid_map: TileMap, detail_map: TileMap, spike_map: TileMap, data: Dictionary) -> void:
	if solid_map == null or detail_map == null or spike_map == null:
		return
	solid_map.clear()
	detail_map.clear()
	spike_map.clear()
	for cell in data.get("solid", {}).keys():
		put_solid_cell(solid_map, cell)
	for cell in data.get("detail", {}).keys():
		put_detail_cell(detail_map, cell, int(data["detail"][cell]))
	for cell in data.get("spikes", {}).keys():
		put_spike_cell(spike_map, cell)

static func _strip_scripts(node: Node) -> void:
	if node.get_script() != null:
		node.set_script(null)
	for child in node.get_children():
		_strip_scripts(child)

static func make_actor(actor_type: String, cell: Vector2i, preview := false) -> Node2D:
	var path := str(ACTOR_SCENES.get(actor_type, ""))
	if path == "":
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var inst := scene.instantiate() as Node2D
	if inst == null:
		return null
	inst.position = Vector2(cell.x * CELL, cell.y * CELL)
	if preview:
		_strip_scripts(inst)
		if actor_type == "player":
			# The idle animation calls the script's anim_frame(); a static preview
			# actor has no script, so drop its AnimationPlayer.
			var anim := inst.get_node_or_null("AnimationPlayer")
			if anim != null:
				inst.remove_child(anim)
				anim.free()
			var sprite := inst.get_node_or_null("Sprite2D")
			if sprite != null and sprite is Sprite2D:
				Player.set_palette(sprite.material, Shared.player_colors)
	return inst

static func apply_actors(actors_node: Node2D, data: Dictionary, preview := false) -> void:
	if actors_node == null:
		return
	for child in actors_node.get_children():
		actors_node.remove_child(child)
		child.queue_free()
	var counts := {}
	for a in data.get("actors", []):
		if not (a is Dictionary):
			continue
		var t := str(a.get("type", ""))
		if not ACTOR_SCENES.has(t):
			continue
		var cell: Vector2i = a.get("cell", Vector2i.ZERO)
		if not cell_in_bounds(cell, data):
			continue
		var inst := make_actor(t, cell, preview)
		if inst == null:
			continue
		var n := int(counts.get(t, 0))
		counts[t] = n + 1
		inst.name = t + "_" + str(n)
		actors_node.add_child(inst)

### Runtime stage builder for play testing

static func build_play_stage(root: Node2D, data: Dictionary) -> Node2D:
	var stage := Node2D.new()
	stage.name = "Stage"
	stage.set_script(load("res://src/stage/Stage.gd"))

	var solid_map: TileMap = SOLID_SCENE.instantiate()
	solid_map.name = "SolidTileMap"
	stage.add_child(solid_map)

	var detail_map: TileMap = DETAIL_SCENE.instantiate()
	detail_map.name = "DetailTileMap"
	detail_map.z_index = -11
	stage.add_child(detail_map)

	var spike_map: TileMap = SPIKE_SCENE.instantiate()
	spike_map.name = "SpikeTileMap"
	stage.add_child(spike_map)

	var actors_node := Node2D.new()
	actors_node.name = "Actors"
	stage.add_child(actors_node)

	apply_tiles(solid_map, detail_map, spike_map, data)
	apply_actors(actors_node, data, false)

	var cb := Node2D.new()
	cb.name = "CamBounds"
	cb.set_script(load("res://src/stage/CamBounds.gd"))
	var w := float(int(data.get("width", DEFAULT_WIDTH)) * CELL)
	var h := float(int(data.get("height", DEFAULT_HEIGHT)) * CELL)
	var screen := Vector2(228, 128)
	var half := screen * 0.5
	var center := Vector2(w * 0.5, h * 0.5)
	var min_pos := Vector2(minf(half.x, center.x), minf(half.y, center.y))
	var max_pos := Vector2(maxf(w - half.x, center.x), maxf(h - half.y, center.y))
	cb.position = min_pos
	cb.set("bounds", Rect2(Vector2.ZERO, max_pos - min_pos))
	stage.add_child(cb)

	root.add_child(stage)
	stage.set_palette(int(data.get("palette", 0)))
	return stage
