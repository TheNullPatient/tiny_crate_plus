extends Node

# Lightweight permanent parity / smoke suite for the Godot 4 migration.
# Run from a fresh HOME so the autoloads do not read or mutate player saves:
#   HOME="$(mktemp -d)" godot --headless --path . res://tests/test_runner.tscn

const BASELINE_PATH := "res://tests/map_baseline.json"
const SHARED_TILESETS := ["SolidTileMap", "SpikeTileMap", "DetailTileMap", "ObscureMap"]
const STAGE_SCRIPT_PATH := "res://src/stage/Stage.gd"

var passed := 0
var failed: Array[String] = []
var baseline := {}
var temp_save_path := ""
var saved_save_path := ""
var temp_initialized := false

func _ready():
	call_deferred("_run")

func _check(condition: bool, message: String):
	if condition:
		passed += 1
	else:
		failed.append(message)
		print("FAIL: ", message)

func _run():
	baseline = JSON.parse_string(FileAccess.get_file_as_string(BASELINE_PATH))
	_check(baseline is Dictionary and baseline.has("scenes"), "map baseline fixture loads")

	_setup_temp_save_path()
	_test_project_settings()
	await _test_scenes_and_tilesets()
	await _test_gameplay_smoke()
	await _test_menus()
	await _test_options_ui()
	_test_options_roundtrip()
	_test_slots_and_replays()
	_test_key_migration()
	_cleanup_temp_save_path()

	print("TESTS PASSED: ", passed, " FAILED: ", failed.size())
	for f in failed:
		print("  - ", f)
	get_tree().quit(0 if failed.is_empty() else 1)

func _setup_temp_save_path():
	temp_save_path = "user://test_run_%d/" % OS.get_process_id()
	saved_save_path = Shared.save_path
	var dir = DirAccess.open(temp_save_path)
	if dir == null:
		DirAccess.make_dir_recursive_absolute(temp_save_path)
	for i in Shared.save_limit:
		DirAccess.make_dir_recursive_absolute(temp_save_path + str(i))
	Shared.save_path = temp_save_path
	temp_initialized = true

func _cleanup_temp_save_path():
	if temp_initialized:
		Shared.save_path = saved_save_path
		_remove_dir_recursive(temp_save_path)
		temp_initialized = false

func _remove_dir_recursive(path: String):
	var dir = DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry = dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			if dir.current_is_dir():
				_remove_dir_recursive(path.path_join(entry))
			else:
				dir.remove(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)

func _test_project_settings():
	_check(int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter")) == 0, "nearest texture filtering is enabled")
	_check(bool(ProjectSettings.get_setting("rendering/2d/snap/snap_2d_transforms_to_pixel")), "2D transforms snap to pixels")
	_check(bool(ProjectSettings.get_setting("rendering/2d/snap/snap_2d_vertices_to_pixel")), "2D vertices snap to pixels")
	_check(int(ProjectSettings.get_setting("display/window/size/viewport_width")) == 228 and int(ProjectSettings.get_setting("display/window/size/viewport_height")) == 128, "native 228x128 viewport")
	_check(str(ProjectSettings.get_setting("application/run/main_scene")) == "res://src/menu/splash.tscn", "main scene is splash")

func _test_scenes_and_tilesets():
	Shared.is_level_select = true
	Shared.is_in_game = false

	var shared_refs := {}
	var shared_sigs_before := {}
	for ts_name in SHARED_TILESETS:
		var path = "res://src/stage/%s.tres" % ts_name
		var ts: TileSet = load(path)
		_check(ts != null, "shared tileset exists: " + path)
		shared_refs[ts_name] = ts
		shared_sigs_before[ts_name] = _tileset_signature(ts)

	var scenes = baseline["scenes"]
	_check(scenes.size() == 39, "baseline contains 37 maps + Creator + StartMenu (got %d)" % scenes.size())
	var map_count := 0
	var total_cells := 0

	for scene_path in scenes.keys():
		if str(scene_path).begins_with("res://src/map/"):
			map_count += 1
		var packed: PackedScene = load(scene_path)
		_check(packed != null, "scene loads: " + scene_path)
		if packed == null:
			continue
		var inst = packed.instantiate()
		add_child(inst)
		await get_tree().process_frame
		await get_tree().process_frame

		var stage = _find_stage(inst)
		var expected_nodes: Dictionary = scenes[scene_path]
		for node_path in expected_nodes.keys():
			var node = inst.get_node_or_null(node_path)
			_check(node is TileMapLayer, "%s %s is TileMapLayer" % [scene_path, node_path])
			if not (node is TileMapLayer):
				continue
			var layer: TileMapLayer = node
			_check(layer.tile_set is TileSet, "%s %s has TileSet" % [scene_path, node_path])
			if not (layer.tile_set is TileSet):
				continue

			var sig = _layer_signature(layer)
			var expected = expected_nodes[node_path]
			_check(int(sig["count"]) == int(expected["count"]), "%s %s cell count matches baseline" % [scene_path, node_path])
			_check(str(sig["sha256"]) == str(expected["sha256"]), "%s %s cell data matches baseline" % [scene_path, node_path])
			_check(bool(sig["valid"]), "%s %s all cells resolve in tileset" % [scene_path, node_path])
			total_cells += int(sig["count"])

			var shared_ts: TileSet = shared_refs.get(str(node.name))
			if shared_ts != null:
				if str(node.name) == "SpikeTileMap":
					_check(layer.tile_set == shared_ts, "%s %s reuses shared tileset" % [scene_path, node_path])
				else:
					_check(layer.tile_set != shared_ts, "%s %s duplicates shared tileset at runtime" % [scene_path, node_path])

			if stage != null:
				_check(_palette_applied(layer, stage), "%s %s runtime palette modulation applied" % [scene_path, node_path])

		inst.queue_free()
		await get_tree().process_frame

	_check(map_count == 37, "37 map scenes covered (36 levels + win), got %d" % map_count)
	_check(total_cells > 16000, "all map cells validated (got %d)" % total_cells)

	Shared.map_solid = null
	Shared.map_obscure = null
	Shared.player = null
	Shared.actors.clear()

	for ts_name in SHARED_TILESETS:
		var ts: TileSet = shared_refs[ts_name]
		_check(_tileset_signature(ts) == shared_sigs_before[ts_name], "shared tileset not mutated at runtime: " + ts_name)

func _find_stage(inst: Node):
	var stage_script = load(STAGE_SCRIPT_PATH)
	if inst.get_script() == stage_script:
		return inst
	var child = inst.get_node_or_null("Stage")
	if child != null and child.get_script() == stage_script:
		return child
	return null

func _layer_signature(layer: TileMapLayer) -> Dictionary:
	var cells = layer.get_used_cells()
	var lines := PackedStringArray()
	var valid := true
	for cell in cells:
		var sid = layer.get_cell_source_id(cell)
		var atlas = layer.get_cell_atlas_coords(cell)
		var alt = layer.get_cell_alternative_tile(cell)
		lines.append("%d,%d,%d,%d,%d,%d" % [cell.x, cell.y, sid, atlas.x, atlas.y, alt])
		var source = layer.tile_set.get_source(sid)
		if not (source is TileSetAtlasSource) or not source.has_tile(atlas) or not source.has_alternative_tile(atlas, alt):
			valid = false
	lines.sort()
	return {
		"count": cells.size(),
		"sha256": "\n".join(lines).sha256_text(),
		"valid": valid,
	}

func _tileset_signature(ts: TileSet) -> String:
	if ts == null:
		return ""
	var parts := PackedStringArray()
	for i in ts.get_source_count():
		var sid = ts.get_source_id(i)
		var source = ts.get_source(sid)
		parts.append("source:%d" % sid)
		if source is TileSetAtlasSource:
			for t in source.get_tiles_count():
				var coords = source.get_tile_id(t)
				for a in source.get_alternative_tiles_count(coords):
					var alt = source.get_alternative_tile_id(coords, a)
					var data = source.get_tile_data(coords, alt)
					parts.append("%d,%d,%d:%s" % [coords.x, coords.y, alt, data.modulate.to_html()])
	return "\n".join(parts)

func _palette_applied(layer: TileMapLayer, stage) -> bool:
	match str(layer.name):
		"SolidTileMap":
			return _source_color(layer, 0, stage.color_solid) and _source_alpha(layer, 1, 0.0)
		"DetailTileMap":
			return _source_color(layer, 4, stage.color_back) and _source_color(layer, 5, stage.color_grass) and _source_color(layer, 6, stage.color_wood)
		"ObscureMap":
			return _source_color(layer, 2, stage.color_solid) and _source_alpha(layer, 0, 0.0)
		"SpikeTileMap":
			return true
	return false

func _source_color(layer: TileMapLayer, source_id: int, expected: Color) -> bool:
	var source = layer.tile_set.get_source(source_id)
	if not (source is TileSetAtlasSource) or source.get_tiles_count() == 0:
		return false
	var coords = source.get_tile_id(0)
	var data = source.get_tile_data(coords, 0)
	return data != null and data.modulate.is_equal_approx(expected)

func _source_alpha(layer: TileMapLayer, source_id: int, alpha: float) -> bool:
	var source = layer.tile_set.get_source(source_id)
	if not (source is TileSetAtlasSource) or source.get_tiles_count() == 0:
		return false
	var coords = source.get_tile_id(0)
	var data = source.get_tile_data(coords, 0)
	return data != null and is_equal_approx(data.modulate.a, alpha)

func _test_gameplay_smoke():
	Shared.is_level_select = false
	Shared.is_in_game = true
	Shared.is_replay = false
	Shared.is_replay_note = false
	Shared.player = null
	Shared.map_solid = null
	Shared.map_obscure = null
	Shared.actors.clear()

	# 1-1: solid collision, player movement / jump, background modulation.
	var name_11 = "1-1"
	var inst = await _load_map(name_11)
	var player = Shared.player
	_check(player is Player, "1-1 player instantiates")
	var solid = inst.get_node_or_null("SolidTileMap")
	_check(solid is TileMapLayer and Shared.map_solid == solid, "1-1 registers TileMapLayer solid map")
	var obscure = inst.get_node_or_null("ObscureMap")
	_check(obscure is TileMapLayer and Shared.map_obscure == obscure, "1-1 registers TileMapLayer obscure map")
	if player is Player and solid is TileMapLayer:
		var solid_cells = solid.get_used_cells()
		_check(solid_cells.size() > 0, "1-1 has solid cells")
		var solid_cell = solid_cells[0]
		_check(player.is_area_solid_tile(solid_cell.x * 8, solid_cell.y * 8, 8, 8), "solid tile blocks actor area")
		_check(not player.is_area_solid_tile(player.position.x, player.position.y, 8, 8), "player starts in open space")

		var start_x = player.position.x
		Input.action_press("right")
		for i in 20:
			await get_tree().physics_frame
		Input.action_release("right")
		_check(player.position.x > start_x, "player moves right")

		await get_tree().physics_frame
		await get_tree().physics_frame
		var start_y = player.position.y
		Input.action_press("jump")
		var min_y = start_y
		for i in 8:
			await get_tree().physics_frame
			min_y = min(min_y, player.position.y)
		Input.action_release("jump")
		_check(min_y < start_y, "player jumps")

		Shared.background_option = 5
		await get_tree().process_frame
		var detail = inst.get_node("DetailTileMap")
		_check(detail.visible and detail.modulate.is_equal_approx(Color(0.5, 0.5, 0.5, 1.0)), "detail map responds to background option 5")
		Shared.background_option = 0
		await get_tree().process_frame
		_check(not detail.visible and detail.modulate.is_equal_approx(Color.BLACK), "detail map hides at background option 0")
		Shared.background_option = 10
		await get_tree().process_frame

	await _unload_map(inst)

	# 2-2: spike cells spawn spike actors, then the tile layer is cleared.
	var name_22 = "2-2"
	inst = await _load_map(name_22)
	var spike_layer = inst.get_node_or_null("SpikeTileMap")
	_check(spike_layer is TileMapLayer, "2-2 SpikeTileMap is TileMapLayer")
	var expected_spikes = int(baseline["scenes"]["res://src/map/2-2.tscn"]["SpikeTileMap"]["count"])
	_check(expected_spikes == 11, "2-2 baseline spike cell count")
	_check(spike_layer.get_used_cells().size() == 0, "SpikeTileMap clears cells after spawn")
	_check(spike_layer.get_child_count() == expected_spikes, "SpikeTileMap spawns one actor per spike cell")
	var spike_count := 0
	var first_spike = null
	for actor in Shared.actors:
		if actor.tag == "spike":
			spike_count += 1
			if first_spike == null:
				first_spike = actor
	_check(spike_count == expected_spikes, "spike actors registered")
	if first_spike != null and Shared.player != null:
		_check(Shared.player.is_area_actor("spike", first_spike.position.x, first_spike.position.y, 8, 8), "spike actor hitbox detected")
	await _unload_map(inst)

	# 1-3: box pickup / throw smoke test.
	inst = await _load_map("1-3")
	player = Shared.player
	var box = null
	for actor in Shared.actors:
		if actor.tag == "box":
			box = actor
			break
	_check(player is Player and box is Actor, "1-3 player and box instantiate")
	if player is Player and box is Actor:
		player.position = box.position + Vector2(-8, 0)
		player.dir = 1
		await get_tree().physics_frame
		player.box_pickup(4, 0)
		_check(player.is_pickup and player.ignore_actor == box, "player picks up box")
		player.box_release(1.0, -2.6)
		_check(not player.is_pickup and box.is_moving and box.speed.is_equal_approx(Vector2(1.0, -2.6)), "player throws box with speed")
		await get_tree().physics_frame
	await _unload_map(inst)
	Shared.is_in_game = false

func _load_map(map_name: String):
	Shared.map_name = map_name
	Shared.scene_path = "res://src/map/%s.tscn" % map_name
	var inst = load(Shared.scene_path).instantiate()
	add_child(inst)
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	return inst

func _unload_map(inst):
	if is_instance_valid(inst):
		inst.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	Shared.player = null
	Shared.map_solid = null
	Shared.map_obscure = null
	Shared.actors.clear()
	Input.action_release("right")
	Input.action_release("jump")

func _test_menus():
	Shared.is_level_select = true
	Shared.is_in_game = false
	Shared.player = null
	Shared.map_solid = null
	Shared.map_obscure = null
	Shared.actors.clear()

	_check(load("res://src/menu/splash.tscn") is PackedScene, "splash scene loads")

	for path in ["res://src/menu/StartMenu.tscn", "res://src/menu/select.tscn", "res://src/menu/Creator.tscn"]:
		var packed: PackedScene = load(path)
		_check(packed != null, "menu scene loads: " + path)
		if packed == null:
			continue
		Shared.is_level_select = path.ends_with("select.tscn")
		var inst = packed.instantiate()
		add_child(inst)
		await get_tree().process_frame
		await get_tree().process_frame
		_check(is_instance_valid(inst) and inst.is_inside_tree(), "menu instantiates: " + path)
		if path.ends_with("StartMenu.tscn"):
			_check(inst.get_node_or_null("Control/Main") != null, "StartMenu builds menu items")
			_check(inst.get_node_or_null("Stage/SolidTileMap") is TileMapLayer, "StartMenu preview uses TileMapLayer")
		elif path.ends_with("Creator.tscn"):
			_check(inst.get_node_or_null("Stage/SolidTileMap") is TileMapLayer, "Creator preview uses TileMapLayer")
			_check(inst.get_node_or_null("Stage/DetailTileMap") is TileMapLayer, "Creator detail preview uses TileMapLayer")
			# Creator scene scales CamBounds to 0.5; Godot 4 zoom is inverted
			# compared to Godot 3, so this must become 2x zoom-in.
			_check(Shared.cam.zoom.is_equal_approx(Vector2(2, 2)), "Creator camera zoom matches Godot 3 0.5 scale (2x zoom-in)")
		elif path.ends_with("select.tscn"):
			_check(inst.get_node_or_null("MapLayer") != null, "select map layer exists")
			var gem_sprite = inst.overlay_node.get_node_or_null("Gem/Sprite2D")
			_check(gem_sprite != null and gem_sprite.material is ShaderMaterial, "select completion gem uses outline shader material")
		inst.queue_free()
		await get_tree().process_frame

	Shared.is_level_select = true
	Shared.cam.zoom = Vector2.ONE
	var outline_shader = load("res://src/shader/outline2D_outer.gdshader")
	_check(outline_shader is Shader, "outline shader loads")
	if outline_shader is Shader:
		var shader_code: String = outline_shader.code
		_check(shader_code.contains("varying vec4 tint;"), "outline shader declares tint varying")
		_check(shader_code.contains("void vertex()") and shader_code.contains("tint = COLOR;"), "outline shader passes vertex modulate tint to fragment")
		_check(shader_code.contains("mix(color, line_color, outline - color.a) * tint"), "outline shader applies tint after mixing the outline")

	Shared.actors.clear()

func _test_options_ui():
	var options = get_node_or_null("/root/OptionsMenu")
	var key_menu = get_node_or_null("/root/KeyMenu")
	_check(options is CanvasLayer, "OptionsMenu autoload exists")
	_check(key_menu != null and key_menu.actions.size() > 0, "KeyMenu builds action list")
	_check(key_menu != null and key_menu.default_keys_dict.size() > 0, "KeyMenu records default keys")
	if options == null:
		return

	options.open(true)
	await get_tree().process_frame
	_check(options.is_open, "OptionsMenu opens")
	options.open(false)
	await get_tree().process_frame

	var detail = options.get_node_or_null("Center/Control/MenuItems/Detail")
	_check(detail != null, "Background option control exists")
	if detail != null:
		var old_back = Shared.background_option
		Shared.background_option = 10
		detail.text()
		detail.scroll(-1)
		_check(Shared.background_option == 9, "Background option decrements")
		_check(detail.get_node("Label2").text == "90%", "Background option label updates")
		detail.scroll(-1)
		_check(Shared.background_option == 8, "Background option decrements again")
		_check(detail.get_node("Label2").text == "80%", "Background option label updates again")
		Shared.background_option = old_back
		detail.text()

	var touch = options.get_node_or_null("Center/Control/MenuItems/Touch")
	_check(touch != null, "Touch option control exists")
	if touch != null:
		var old_touch = TouchScreen.is_stay
		touch.scroll(1)
		_check(TouchScreen.is_stay == !old_touch, "Touch option toggles")
		_check(touch.get_node("Label2").text == ("always" if TouchScreen.is_stay else "toggle"), "Touch option label updates")
		touch.scroll(1)
		_check(TouchScreen.is_stay == old_touch, "Touch option toggles back")
		_check(touch.get_node("Label2").text == ("always" if TouchScreen.is_stay else "toggle"), "Touch option label restores")

	var sounds = options.get_node_or_null("Center/Control/MenuItems/Sounds")
	_check(sounds != null, "Sounds option control exists")
	if sounds != null:
		var old_volume = Shared.bus_volume[1]
		var target = 3 if old_volume != 3 else 4
		Shared.set_bus_volume(1, target)
		sounds.set_color()
		sounds.scroll(1)
		_check(Shared.bus_volume[1] == clampi(target + 1, 0, 10), "Volume option increments bus volume")
		Shared.set_bus_volume(1, old_volume)
		sounds.set_color()

	var view = options.get_node_or_null("Center/Control/MenuItems/View")
	_check(view != null and view.text_labels.size() == 4, "Fullscreen/view option exists")
	if view != null:
		_check(view.label.text == view.text_labels[Shared.window_option], "View option label matches window option")

	var window_size = options.get_node_or_null("Center/Control/MenuItems/WindowSize")
	_check(window_size != null, "WindowSize option exists")
	if window_size != null:
		window_size.size_changed()
		var ws = get_window().size
		_check(window_size.label_res.text == "%d x %d" % [ws.x, ws.y], "WindowSize resolution label updates")
		var scale_cursor = int(floor(ws.y / Shared.view_size.y))
		var expected_scale = (str(scale_cursor) + "x") if Vector2(ws) == Shared.view_size * scale_cursor else ""
		_check(window_size.label_scale.text == expected_scale, "WindowSize scale label updates")

func _test_options_roundtrip():
	var old_path = Shared.save_path
	Shared.save_path = temp_save_path
	var old_sfx = Shared.bus_volume[1]
	var old_ost = Shared.bus_volume[2]
	var old_touch = TouchScreen.is_stay
	var old_time = Shared.time_elapsed
	var old_back = Shared.background_option
	var old_view = Shared.window_option

	Shared.bus_volume[1] = 6
	Shared.bus_volume[2] = 8
	Shared.set_bus_volume(1, 6)
	Shared.set_bus_volume(2, 8)
	TouchScreen.is_stay = true
	Shared.time_elapsed = 321
	Shared.background_option = 4
	Shared.window_option = 0
	Shared.save_options()
	_check(FileAccess.file_exists(temp_save_path + Shared.options_path), "options file written")

	Shared.bus_volume[1] = 1
	Shared.bus_volume[2] = 2
	TouchScreen.is_stay = false
	Shared.time_elapsed = 0
	Shared.background_option = 10
	Shared.load_options()
	_check(Shared.bus_volume[1] == 6 and Shared.bus_volume[2] == 8, "options roundtrip volumes")
	_check(TouchScreen.is_stay == true, "options roundtrip touch setting")
	_check(Shared.time_elapsed == 321, "options roundtrip elapsed time")
	_check(Shared.background_option == 4, "options roundtrip background")
	_check(Shared.window_option == 0, "options roundtrip window option")

	Shared.set_bus_volume(1, old_sfx)
	Shared.set_bus_volume(2, old_ost)
	TouchScreen.is_stay = old_touch
	Shared.time_elapsed = old_time
	Shared.background_option = old_back
	Shared.window_option = old_view
	Shared.save_path = old_path

func _test_slots_and_replays():
	var old_path = Shared.save_path
	Shared.save_path = temp_save_path

	Shared.save_slot = 0
	Shared.username = "tester"
	Shared.player_colors = [1, 2, 3, 4]
	Shared.save_maps = {"1-1": {"time": 12, "note": 34, "die": 2}}
	Shared.save_clock = 56.0
	Shared.save()
	Shared.username = "changed"
	Shared.player_colors = [5, 6, 7, 8]
	Shared.save_maps = {}
	Shared.save_clock = 0.0
	Shared.load_save(0)
	_check(Shared.username == "tester", "save slot loads username")
	var colors_ok := Shared.player_colors.size() == 4
	if colors_ok:
		for i in 4:
			if int(Shared.player_colors[i]) != i + 1:
				colors_ok = false
	_check(colors_ok, "save slot loads player colors")
	_check(Shared.save_maps.has("1-1") and int(Shared.save_maps["1-1"]["time"]) == 12 and int(Shared.save_maps["1-1"]["note"]) == 34, "save slot loads map stats")
	_check(is_equal_approx(float(Shared.save_clock), 56.0), "save slot loads clock")

	var list_11 := []
	var list_note := []
	for i in 12:
		list_11.append({"frames": 100 - i, "x": [i], "y": [i], "sprite": [0]})
	for i in 2:
		list_note.append({"frames": 20 + i, "x": [i], "y": [i], "sprite": [0]})
	Shared.replays[0] = {"1-1": list_11, "1-1-note": list_note}
	Shared.save_replays("1-1", 0)
	Shared.save_replays("1-1-note", 0)
	Shared.replays[0] = {}
	Shared.load_replays(0)
	_check(Shared.replays[0].has("1-1") and Shared.replays[0]["1-1"].size() == 12, "replay file loads")
	_check(Shared.replays[0].has("1-1-note") and Shared.replays[0]["1-1-note"].size() == 2, "note replay file loads separately")

	Shared.is_in_game = true
	Shared.is_replay = true
	Shared.is_replay_note = false
	Shared.map_name = "1-1"
	Shared.save_slot = 0
	Shared.setup_ghosts()
	_check(Shared.replaying.size() == Shared.ghost_count, "replays capped to ghost_count")
	_check(Shared.replaying[0]["frames"] == 89, "replays sorted fastest first")
	Shared.is_replay_note = true
	Shared.setup_ghosts()
	_check(Shared.replaying.size() == 2 and Shared.replaying[0]["frames"] == 20, "note replays selected separately")
	Shared.is_in_game = false
	Shared.is_replay = false
	Shared.is_replay_note = false

	Shared.save_maps = {"1-1": {"time": 1}}
	Shared.username = "tester"
	Shared.save()
	var replay_file = temp_save_path + "0/1-1.save"
	_check(FileAccess.file_exists(replay_file), "replay file exists before delete_slot")
	Shared.delete_slot(0)
	_check(not FileAccess.file_exists(temp_save_path + "0/" + Shared.save_filename), "delete_slot removes save file")
	_check(Shared.replays[0].is_empty(), "delete_slot clears replays")
	_check(Shared.save_maps.is_empty(), "delete_slot resets save maps")
	Shared.save_path = old_path

func _test_key_migration():
	var snapshot := {}
	for action in InputMap.get_actions():
		snapshot[action] = InputMap.action_get_events(action)

	var old_path = Shared.save_path
	Shared.save_path = temp_save_path
	var legacy = """[gd_resource type="Resource" load_steps=4 format=2]

[sub_resource type="InputEventKey" id=1]
scancode = 16777217

[sub_resource type="InputEventJoypadButton" id=2]
button_index = 4

[sub_resource type="InputEventKey" id=3]
scancode = 75

[resource]
dict = {
"ui_right": [ SubResource( 1 ) ],
"jump": [ SubResource( 2 ), SubResource( 3 ) ]
}
"""
	var legacy_path = temp_save_path + Shared.keys_path
	var f = FileAccess.open(legacy_path, FileAccess.WRITE)
	f.store_string(legacy)
	f.close()
	Shared.load_keys()
	var right_events = InputMap.action_get_events("ui_right")
	var jump_events = InputMap.action_get_events("jump")
	_check(right_events.size() == 1 and right_events[0] is InputEventKey and right_events[0].keycode == 4194305, "legacy key scancode migrates")
	_check(jump_events.size() == 2, "legacy key action migrates all events")
	var has_joy := false
	var has_key := false
	for event in jump_events:
		if event is InputEventJoypadButton and event.button_index == 9:
			has_joy = true
		if event is InputEventKey and event.keycode == 75:
			has_key = true
	_check(has_joy and has_key, "legacy joypad button remapped and keyboard kept")
	var migrated_raw = FileAccess.get_file_as_string(legacy_path)
	_check(not migrated_raw.contains("scancode ="), "legacy keys file rewritten in new format")

	for action in InputMap.get_actions():
		InputMap.action_erase_events(action)
	InputMap.action_add_event("jump", InputEventKey.new())
	Shared.load_keys()
	jump_events = InputMap.action_get_events("jump")
	_check(jump_events.size() == 2, "migrated keys file reloads")

	for action in snapshot.keys():
		InputMap.action_erase_events(action)
		for event in snapshot[action]:
			InputMap.action_add_event(action, event)
	Shared.save_path = old_path
