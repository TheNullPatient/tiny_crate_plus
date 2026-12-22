@tool
extends TouchScreenButton

@export var radius := 60.0: set = set_radius
@export var points := 5: set = set_points
@export var angle := 0.0: set = set_angle
@export var deadzone := 3.0: set = set_deadzone

@export var poly_path : NodePath = ""
@onready var poly : Polygon2D = get_node_or_null(poly_path)
@export var inner_radius := 50.0: set = set_inner_radius
@export var inner_offset := 5.0: set = set_inner_offset

func set_radius(arg := radius):
	radius = arg
	act()

func set_points(arg := points):
	points = arg
	act()

func set_angle(arg := angle):
	angle = arg
	act()

func set_deadzone(arg := deadzone):
	deadzone = arg
	act()

func set_inner_radius(arg := inner_radius):
	inner_radius = arg
	inner_act()

func set_inner_offset(arg := inner_offset):
	inner_offset = arg
	inner_act()

func act():
	shape = ConvexPolygonShape2D.new()
	var pts = Geometry2D.convex_hull(make_shape())
	if pts.size() > 1 and pts[0].is_equal_approx(pts[pts.size() - 1]):
		pts.remove_at(pts.size() - 1)
	shape.points = pts

func inner_act():
	if is_instance_valid(poly):
		poly.polygon = make_shape(inner_radius)
		poly.position = Vector2(inner_offset, 0).rotated(deg_to_rad(angle))

func make_shape(_radius := radius, _points := points, _angle := angle, _deadzone := deadzone):
	var r = Vector2(_radius, 0)
	var vec = PackedVector2Array()
	
	for i in [1, 0, -1]:
		vec.append(Vector2(_deadzone, 0).rotated(deg_to_rad(_angle + (i * 45))))
	
	for i in _points:
		var f = i / float(_points - 1)
		vec.append(r.rotated(deg_to_rad(_angle + lerp(-45, 45, f))))
	
	return vec
