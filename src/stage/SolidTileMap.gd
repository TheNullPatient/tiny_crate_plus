@tool
extends TileMapLayer

@export var tile_color := Color("c2c3c7"): set = set_tile_color
var _palette_ready := false

func _ready():
	tile_set = tile_set.duplicate(true)
	_palette_ready = true
	if Engine.is_editor_hint(): return
	
	Shared.map_solid = self
	
	set_tile_color()
	_set_source_modulate(1, Color.TRANSPARENT)

func set_tile_color(arg := tile_color):
	tile_color = arg
	_set_source_modulate(0, tile_color)
	

func _set_source_modulate(source_id: int, color: Color):
	if !_palette_ready or tile_set == null: return
	var source = tile_set.get_source(source_id)
	if !(source is TileSetAtlasSource): return
	var src: TileSetAtlasSource = source
	for i in src.get_tiles_count():
		var coords = src.get_tile_id(i)
		for j in src.get_alternative_tiles_count(coords):
			var alt = src.get_alternative_tile_id(coords, j)
			var data = src.get_tile_data(coords, alt)
			if data:
				data.modulate = color
