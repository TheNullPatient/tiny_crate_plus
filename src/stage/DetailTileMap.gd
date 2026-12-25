@tool
extends TileMapLayer

@export var brick_color := Color("5f574f"): set = set_brick_color
@export var grass_color := Color("008751"): set = set_grass_color
@export var wood_color := Color("ad0028"): set = set_wood_color
var _palette_ready := false

func _ready():
	tile_set = tile_set.duplicate(true)
	_palette_ready = true
	if Engine.is_editor_hint(): return
	
	Shared.connect("background_signal", Callable(self, "background_signal"))
	background_signal()
	
	set_brick_color()
	set_grass_color()
	set_wood_color()

func set_brick_color(arg := brick_color):
	brick_color = arg
	_set_source_modulate(4, brick_color)
	
func set_grass_color(arg := grass_color):
	grass_color = arg
	_set_source_modulate(5, grass_color)

func set_wood_color(arg := wood_color):
	wood_color = arg
	_set_source_modulate(6, wood_color)

func background_signal():
	var f = float(Shared.background_option)
	modulate = Color.BLACK.lerp(Color.WHITE, f / 10.0)
	visible = f > 0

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
