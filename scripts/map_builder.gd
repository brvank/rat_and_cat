class_name MapBuilder
extends Node3D

signal clutter_sound_ping(world_pos: Vector3, radius: float)
signal platform_sound_ping(world_pos: Vector3, radius: float, kind: String)

const MAP_IDS := ["kitchen", "study", "garage", "garden", "rooftop"]
const MAP_NAMES := {
	"kitchen": "The Kitchen (Indoor)",
	"study": "The Study (Indoor)",
	"garage": "The Garage (Indoor)",
	"garden": "Backyard Garden (Outdoor)",
	"rooftop": "Rooftop Terrace (Outdoor)",
}

var map_id: String = "kitchen"
var exit_vent: ExitVent
var exit_vents: Array[ExitVent] = []
var exit_world_pos: Vector3 = Vector3(13.92, 0.0, 0.0)
var exit_b_world_pos: Vector3 = Vector3(2.8, 0.0, 11.92)
var exit_b_rot_y: float = -PI * 0.5
var rat_spawn_points: Array[Vector3] = []
var cat_spawn_point: Vector3 = Vector3(2.4, 0.05, -0.8)
var cat_patrol_points: Array[Vector3] = []
var rat_cover_points: Array[Vector3] = []

var cat_nav_map: RID
var rat_nav_map: RID

var _nav_geo_root: Node3D
var _clutter_root: Node3D
var _platforms_root: Node3D
var _decor_root: Node3D
var _cat_nav_region: NavigationRegion3D
var _rat_nav_region: NavigationRegion3D


func setup_map(p_map_id: String) -> void:
	map_id = p_map_id if MAP_IDS.has(p_map_id) else "kitchen"


func _ready() -> void:
	_nav_geo_root = Node3D.new()
	_nav_geo_root.name = "NavGeometry"
	_nav_geo_root.add_to_group(&"kitchen_nav_geo")
	add_child(_nav_geo_root)

	_clutter_root = Node3D.new()
	_clutter_root.name = "ClutterRoot"
	add_child(_clutter_root)

	_platforms_root = Node3D.new()
	_platforms_root.name = "PlatformsRoot"
	add_child(_platforms_root)

	_decor_root = Node3D.new()
	_decor_root.name = "DecorRoot"
	add_child(_decor_root)

	_build_selected_map()
	_build_exit_vent()
	_spawn_clutter()
	_setup_navigation()
	_setup_nav_links()


func _exit_tree() -> void:
	if _nav_geo_root and _nav_geo_root.is_in_group(&"kitchen_nav_geo"):
		_nav_geo_root.remove_from_group(&"kitchen_nav_geo")
	if rat_nav_map.is_valid():
		NavigationServer3D.free_rid(rat_nav_map)
		rat_nav_map = RID()


func reset_round_props() -> void:
	for v in exit_vents:
		if is_instance_valid(v):
			v.reset_vent()
	for child in _clutter_root.get_children():
		_clutter_root.remove_child(child)
		child.queue_free()
	_spawn_clutter()


func get_exit_approach_positions() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for v in exit_vents:
		if is_instance_valid(v):
			pts.append(v.get_interior_approach_pos())
	return pts


func get_random_rat_spawn(exclude_idx: int = -1) -> Vector3:
	if rat_spawn_points.is_empty():
		return Vector3(-12.6, 0.05, 6.2)
	if rat_spawn_points.size() == 1 or exclude_idx < 0:
		return rat_spawn_points[randi() % rat_spawn_points.size()]
	var idx := randi() % rat_spawn_points.size()
	if idx == exclude_idx:
		idx = (idx + 1) % rat_spawn_points.size()
	return rat_spawn_points[idx]


func _make_mat(color: Color, roughness: float = 0.6, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _make_checker_floor(c1: Color, c2: Color, tile_scale: float = 0.5, roughness: float = 0.6) -> StandardMaterial3D:
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.set_pixel(0, 0, c1)
	img.set_pixel(1, 1, c1)
	img.set_pixel(1, 0, c2)
	img.set_pixel(0, 1, c2)
	var tex := ImageTexture.create_from_image(img)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(tile_scale, tile_scale, tile_scale)
	mat.roughness = roughness
	return mat


func _build_selected_map() -> void:
	match map_id:
		"study":
			_build_study_map()
		"garage":
			_build_garage_map()
		"garden":
			_build_garden_map()
		"rooftop":
			_build_rooftop_map()
		_:
			_build_kitchen_map()


# ==============================================================================
# MAP 1: THE KITCHEN (Indoor)
# ==============================================================================
func _build_kitchen_map() -> void:
	_build_indoor_env(Color(0.16, 0.18, 0.22), Color(0.75, 0.76, 0.80), Color(1.0, 0.96, 0.88), 2.6)
	_build_indoor_shell(
		_make_checker_floor(Color(0.88, 0.85, 0.79), Color(0.74, 0.78, 0.76), 0.5, 0.55),
		_make_mat(Color(0.90, 0.85, 0.77), 0.85)
	)
	exit_world_pos = Vector3(13.92, 0.0, 0.0)
	exit_b_world_pos = Vector3(2.8, 0.0, 11.92)
	exit_b_rot_y = -PI * 0.5
	cat_spawn_point = Vector3(2.4, 0.05, -0.8)

	var cabinet_mat := _make_mat(Color(0.32, 0.45, 0.52), 0.65)
	var counter_mat := _make_mat(Color(0.84, 0.82, 0.78), 0.35)
	var wood_mat := _make_mat(Color(0.64, 0.44, 0.25), 0.60)
	var dark_wood := _make_mat(Color(0.36, 0.24, 0.14), 0.65)
	var metal_mat := _make_mat(Color(0.62, 0.65, 0.69), 0.28, 0.55)
	var fridge_mat := _make_mat(Color(0.82, 0.86, 0.90), 0.30, 0.30)
	var red_mat := _make_mat(Color(0.85, 0.28, 0.22), 0.45)
	var ramp_mat := _make_mat(Color(0.76, 0.58, 0.36), 0.58)
	var shelf_mat := _make_mat(Color(0.50, 0.36, 0.24), 0.62)
	var rope_mat := _make_mat(Color(0.84, 0.72, 0.46), 0.85)

	# Perimeter counters & Fridge
	_add_raised_block("WestCounter", Vector3(2.4, 2.2, 17.0), Vector3(-12.6, 0.42, 0.0), 0.42, cabinet_mat, dark_wood,
		[Vector2(-0.95, -8.2), Vector2(0.95, -8.2), Vector2(-0.95, -3.2), Vector2(0.95, -3.2),
		 Vector2(-0.95, 3.2), Vector2(0.95, 3.2), Vector2(-0.95, 8.2), Vector2(0.95, 8.2)], Vector2(0.32, 0.32))
	_add_static_box("WestCounterTop", Vector3(2.55, 0.14, 17.2), Vector3(-12.55, 2.69, 0.0), counter_mat)
	_add_static_box("SinkBasin", Vector3(1.2, 0.16, 2.2), Vector3(-12.55, 2.74, 0.0), metal_mat)
	_add_static_cyl("FaucetStem", 0.08, 0.08, 0.65, Vector3(-13.25, 3.05, 0.0), metal_mat)

	_add_raised_block("NorthCounter", Vector3(16.0, 2.2, 2.4), Vector3(-1.5, 0.42, -10.6), 0.42, cabinet_mat, dark_wood,
		[Vector2(-7.7, -0.95), Vector2(-7.7, 0.95), Vector2(-2.6, -0.95), Vector2(-2.6, 0.95),
		 Vector2(2.6, -0.95), Vector2(2.6, 0.95), Vector2(7.7, -0.95), Vector2(7.7, 0.95)], Vector2(0.32, 0.32))
	_add_static_box("NorthCounterTop", Vector3(16.2, 0.14, 2.55), Vector3(-1.5, 2.69, -10.55), counter_mat)
	for bx in [-2.3, -0.9]:
		for bz in [-11.0, -10.1]:
			_add_static_cyl("Burner", 0.34, 0.34, 0.08, Vector3(bx, 2.78, bz), dark_wood)
	_add_static_box("RangeHood", Vector3(3.2, 0.65, 2.0), Vector3(-1.6, 5.2, -10.8), metal_mat)

	_add_raised_block("Fridge", Vector3(2.2, 4.7, 2.2), Vector3(12.1, 0.42, -9.9), 0.42, fridge_mat, metal_mat,
		[Vector2(-0.85, -0.85), Vector2(0.85, -0.85), Vector2(-0.85, 0.85), Vector2(0.85, 0.85)], Vector2(0.28, 0.28))
	_add_static_box("FridgeHandle", Vector3(0.14, 1.4, 0.14), Vector3(11.3, 3.1, -8.72), metal_mat)

	_add_raised_block("CenterIsland", Vector3(4.4, 2.05, 2.8), Vector3(-1.5, 0.42, 0.0), 0.42, wood_mat, dark_wood,
		[Vector2(-1.75, -1.0), Vector2(1.75, -1.0), Vector2(-1.75, 1.0), Vector2(1.75, 1.0)], Vector2(0.62, 0.62))
	_add_static_box("IslandTop", Vector3(4.7, 0.18, 3.1), Vector3(-1.5, 2.56, 0.0), counter_mat)
	_add_static_box("CuttingBoard", Vector3(1.1, 0.08, 0.8), Vector3(-2.4, 2.69, 0.2), wood_mat)
	_add_static_cyl("FruitBowl", 0.48, 0.34, 0.26, Vector3(-0.6, 2.78, -0.2), red_mat)

	_add_raised_block("DiningTable", Vector3(4.0, 0.22, 2.4), Vector3(3.8, 2.15, 6.2), 2.15, wood_mat, dark_wood,
		[Vector2(-1.75, -0.95), Vector2(1.75, -0.95), Vector2(-1.75, 0.95), Vector2(1.75, 0.95)], Vector2(0.22, 0.22))
	for idx in 4:
		var cp: Vector3 = [Vector3(2.6, 0, 4.6), Vector3(5.0, 0, 4.6), Vector3(2.6, 0, 7.8), Vector3(5.0, 0, 7.8)][idx]
		_build_chair("KChair_%d" % idx, cp, -1.0 if cp.z < 6.2 else 1.0, wood_mat, dark_wood)

	_add_raised_block("SouthPantry", Vector3(4.6, 4.2, 1.8), Vector3(-6.0, 0.42, 10.6), 0.42, dark_wood, dark_wood,
		[Vector2(-2.0, -0.68), Vector2(2.0, -0.68), Vector2(-2.0, 0.68), Vector2(2.0, 0.68)], Vector2(0.28, 0.28))
	_add_static_cyl("TrashBin", 0.92, 0.84, 2.15, Vector3(12.2, 1.075, 10.2), metal_mat)
	_add_static_cyl("TrashLid", 0.98, 0.96, 0.22, Vector3(12.2, 2.24, 10.2), dark_wood)
	_add_raised_block("StepStool", Vector3(2.0, 0.85, 1.5), Vector3(6.2, 0.42, -5.0), 0.42, wood_mat, dark_wood,
		[Vector2(-0.82, -0.58), Vector2(0.82, -0.58), Vector2(-0.82, 0.58), Vector2(0.82, 0.58)], Vector2(0.22, 0.22))

	# Elevated & vertical platforms
	_add_static_box("StepCrateA", Vector3(1.3, 0.70, 1.3), Vector3(-5.0, 0.35, -2.5), wood_mat)
	_add_static_box("StepCrateB", Vector3(1.3, 1.40, 1.3), Vector3(-4.8, 0.70, -0.6), dark_wood)
	_add_raised_block("BakersRack", Vector3(2.2, 0.22, 2.2), Vector3(6.6, 2.33, 0.0), 2.33, shelf_mat, metal_mat,
		[Vector2(-0.88, -0.88), Vector2(0.88, -0.88), Vector2(-0.88, 0.88), Vector2(0.88, 0.88)], Vector2(0.20, 0.20))
	_add_static_box("PotRack", Vector3(3.2, 0.20, 2.0), Vector3(-1.5, 4.15, 0.0), metal_mat)
	for rx in [-2.8, -0.2]:
		for rz in [-0.75, 0.75]:
			_add_static_cyl("PotRackRod", 0.05, 0.05, 2.75, Vector3(rx, 5.62, rz), metal_mat)
	_add_static_box("WestWindowSill", Vector3(1.6, 0.24, 3.2), Vector3(-13.1, 4.28, -9.8), shelf_mat)
	_add_static_box("NorthUpperShelf", Vector3(3.6, 0.24, 1.9), Vector3(8.5, 3.98, -10.8), shelf_mat)
	_add_static_box("NorthHighShelf", Vector3(3.2, 0.24, 1.8), Vector3(-6.0, 4.48, -10.9), shelf_mat)
	_add_static_box("EastUpperShelf", Vector3(1.8, 0.24, 4.2), Vector3(13.0, 3.60, 4.5), shelf_mat)

	_add_slanted_ramp("DiningRamp", Vector3(10.6, 0.0, 6.2), Vector3(5.8, 2.37, 6.2), 1.45, 0.16, ramp_mat)
	_add_slanted_ramp("WestRamp", Vector3(-5.6, 0.0, 5.6), Vector3(-11.28, 2.76, 5.6), 1.45, 0.16, ramp_mat)
	_add_slanted_ramp("NorthShelfRamp", Vector3(4.5, 2.76, -10.6), Vector3(6.8, 4.10, -10.6), 1.40, 0.14, ramp_mat)

	_add_climbable_curtain("Curtain", Vector3(-13.65, 0.0, -9.8), 4.40, Vector3(1.0, 0.0, 0.0), red_mat, metal_mat)
	_add_climbable_rope("IslandRope", Vector3(-1.5, 0.0, 1.62), 4.25, Vector3(0.0, 0.0, -1.0), rope_mat)
	_add_climbable_stand("PantryStand", Vector3(-3.58, 0.0, 10.6), 4.62, Vector3(-1.0, 0.0, 0.0), wood_mat)
	_add_climbable_stand("TableStand", Vector3(1.62, 0.0, 4.82), 2.37, Vector3(1.0, 0.0, 1.0), red_mat)
	_add_climbable_stand("FridgeStand", Vector3(10.86, 0.0, -9.9), 5.12, Vector3(1.0, 0.0, 0.0), metal_mat)

	_add_bounce_pad("SpongePad", Vector3(2.4, 0.0, -7.8), Vector3(1.45, 0.34, 1.45), 11.4, 10.4, Color(0.95, 0.84, 0.22))
	_add_bounce_pad("ToasterPad", Vector3(-6.0, 2.76, -10.3), Vector3(1.15, 0.42, 0.90), 9.6, 8.8, Color(0.75, 0.78, 0.84))
	_add_seesaw("SeesawTray", Vector3(3.18, 2.60, 0.0), 4.55, 1.35, Color(0.70, 0.74, 0.80))

	rat_spawn_points.assign([
		Vector3(-12.6, 0.05, 6.2), Vector3(-12.6, 0.05, -6.2),
		Vector3(-6.8, 0.05, -10.6), Vector3(-6.0, 0.05, 10.6), Vector3(-12.6, 0.05, 0.0),
	])
	cat_patrol_points.assign([
		Vector3(9.0, 0.0, 0.0), Vector3(8.8, 0.0, -5.5), Vector3(8.8, 0.0, 5.5),
		Vector3(2.4, 0.0, -5.8), Vector3(0.0, 0.0, 6.2), Vector3(-6.5, 0.0, 5.2),
		Vector3(-6.5, 0.0, -5.2), Vector3(-9.5, 0.0, 0.0),
		Vector3(3.8, 2.37, 6.2), Vector3(-1.5, 2.65, 0.0), Vector3(-1.5, 2.76, -10.5),
	])
	rat_cover_points.assign([
		Vector3(-12.6, 0.0, -6.0), Vector3(-12.6, 0.0, 0.0), Vector3(-12.6, 0.0, 6.0),
		Vector3(-6.5, 0.0, -10.6), Vector3(-1.5, 0.0, -10.6), Vector3(13.55, 0.0, -9.8),
		Vector3(-1.5, 0.0, 0.0), Vector3(-6.0, 0.0, 10.6), Vector3(6.2, 0.0, -5.0),
		Vector3(-1.5, 4.25, 0.0), Vector3(-6.0, 4.62, 10.6), Vector3(8.5, 4.10, -10.8),
	])


# ==============================================================================
# MAP 2: THE STUDY / LIBRARY (Indoor — Bookshelf Aisles, Fireplace, Lounge)
# ==============================================================================
func _build_study_map() -> void:
	_build_indoor_env(Color(0.14, 0.11, 0.10), Color(0.72, 0.64, 0.56), Color(1.0, 0.88, 0.68), 2.5)
	_build_indoor_shell(
		_make_checker_floor(Color(0.46, 0.31, 0.20), Color(0.39, 0.26, 0.16), 0.35, 0.62),
		_make_mat(Color(0.76, 0.70, 0.60), 0.88)
	)
	exit_world_pos = Vector3(13.92, 0.0, 4.5)
	exit_b_world_pos = Vector3(0.0, 0.0, -11.92)
	exit_b_rot_y = PI * 0.5
	cat_spawn_point = Vector3(-0.8, 0.05, 1.8)

	var shelf_wood := _make_mat(Color(0.38, 0.22, 0.14), 0.62)
	var desk_green := _make_mat(Color(0.24, 0.42, 0.28), 0.55)
	var oak_mat := _make_mat(Color(0.58, 0.38, 0.22), 0.58)
	var dark_oak := _make_mat(Color(0.28, 0.16, 0.10), 0.66)
	var brass_mat := _make_mat(Color(0.76, 0.62, 0.26), 0.25, 0.65)
	var brick_mat := _make_mat(Color(0.54, 0.30, 0.24), 0.82)
	var velvet_mat := _make_mat(Color(0.58, 0.14, 0.22), 0.82)
	var gold_mat := _make_mat(Color(0.86, 0.72, 0.34), 0.45)

	# Velvet Lounge Rug
	_add_visual_box("StudyRug", Vector3(9.5, 0.02, 7.0), Vector3(1.5, 0.01, 5.5), velvet_mat)

	# Parallel North-South Library Bookshelf Aisles (distinct corridor layout!)
	_add_raised_block("WestBookshelf", Vector3(1.8, 4.2, 11.5), Vector3(-10.2, 0.42, -3.2), 0.42, shelf_wood, dark_oak,
		[Vector2(-0.68, -5.4), Vector2(0.68, -5.4), Vector2(-0.68, 0.0), Vector2(0.68, 0.0),
		 Vector2(-0.68, 5.4), Vector2(0.68, 5.4)], Vector2(0.26, 0.26))
	_add_raised_block("MidBookshelf", Vector3(1.8, 4.2, 10.5), Vector3(-4.2, 0.42, -4.0), 0.42, shelf_wood, dark_oak,
		[Vector2(-0.68, -4.9), Vector2(0.68, -4.9), Vector2(-0.68, 0.0), Vector2(0.68, 0.0),
		 Vector2(-0.68, 4.9), Vector2(0.68, 4.9)], Vector2(0.26, 0.26))
	# Overhead bridge connecting West & Mid bookshelves at y = 4.62
	_add_static_box("AisleBookBridge", Vector3(4.6, 0.22, 2.2), Vector3(-7.2, 4.51, -4.0), oak_mat)

	# South-West Study Credenza (low 2.6m height for slanted ramp access)
	_add_raised_block("SouthCredenza", Vector3(6.2, 2.15, 1.9), Vector3(-8.4, 0.42, 8.2), 0.42, oak_mat, dark_oak,
		[Vector2(-2.8, -0.75), Vector2(2.8, -0.75), Vector2(-2.8, 0.75), Vector2(2.8, 0.75)], Vector2(0.26, 0.26))
	_add_static_box("CredenzaTop", Vector3(6.4, 0.14, 2.1), Vector3(-8.4, 2.64, 8.2), desk_green)

	# North-East Executive Desk (offset to NE quadrant!)
	_add_raised_block("ExecDesk", Vector3(4.6, 1.95, 2.8), Vector3(4.8, 0.42, -7.4), 0.42, oak_mat, dark_oak,
		[Vector2(-1.9, -1.1), Vector2(1.9, -1.1), Vector2(-1.9, 1.1), Vector2(1.9, 1.1)], Vector2(0.55, 0.55))
	_add_static_box("DeskBlotter", Vector3(4.8, 0.16, 3.0), Vector3(4.8, 2.45, -7.4), desk_green)
	_add_static_cyl("BrassLamp", 0.32, 0.38, 0.80, Vector3(6.3, 2.93, -8.2), brass_mat)

	# Brick Fireplace in NE Corner (0.85m behind/side squeeze gap)
	_add_raised_block("Fireplace", Vector3(2.4, 5.2, 2.6), Vector3(12.0, 0.42, -9.2), 0.42, brick_mat, dark_oak,
		[Vector2(-0.9, -1.0), Vector2(0.9, -1.0), Vector2(-0.9, 1.0), Vector2(0.9, 1.0)], Vector2(0.32, 0.32))
	_add_static_box("MantelShelf", Vector3(2.8, 0.24, 2.8), Vector3(11.4, 3.30, -9.2), dark_oak)

	# Reading Lounge (South-Center: Round Coffee Table, Armchair, Ottomans)
	_add_static_cyl("CoffeeTableTop", 1.55, 1.55, 0.18, Vector3(2.0, 1.75, 5.8), oak_mat)
	_add_static_cyl("CoffeeTableBase", 0.35, 0.55, 1.66, Vector3(2.0, 0.83, 5.8), dark_oak)
	_add_raised_block("ReadingChair", Vector3(2.0, 0.55, 2.0), Vector3(2.0, 0.42, 9.6), 0.42, velvet_mat, dark_oak,
		[Vector2(-0.8, -0.8), Vector2(0.8, -0.8), Vector2(-0.8, 0.8), Vector2(0.8, 0.8)], Vector2(0.22, 0.22))
	_add_static_box("ChairBack", Vector3(2.0, 1.5, 0.35), Vector3(2.0, 1.65, 10.42), velvet_mat)
	_add_raised_block("Ottoman", Vector3(1.4, 0.38, 1.4), Vector3(-1.4, 0.42, 6.2), 0.42, velvet_mat, dark_oak,
		[Vector2(-0.55, -0.55), Vector2(0.55, -0.55), Vector2(-0.55, 0.55), Vector2(0.55, 0.55)], Vector2(0.16, 0.16))

	# Elevated Brass Chandelier & East Reading Stand
	_add_static_box("ChandelierDeck", Vector3(3.2, 0.22, 2.6), Vector3(2.0, 4.15, 0.2), brass_mat)
	_add_static_cyl("ChandelierChain", 0.08, 0.08, 2.8, Vector3(2.0, 5.65, 0.2), brass_mat)
	_add_raised_block("EastLectern", Vector3(2.2, 0.20, 2.2), Vector3(7.4, 1.65, 5.8), 1.65, oak_mat, brass_mat,
		[Vector2(-0.88, -0.88), Vector2(0.88, -0.88), Vector2(-0.88, 0.88), Vector2(0.88, 0.88)], Vector2(0.20, 0.20))

	# Stepping Book Stacks
	_add_static_box("BookStep1", Vector3(1.2, 0.65, 1.2), Vector3(2.0, 0.325, -4.6), brick_mat)
	_add_static_box("BookStep2", Vector3(1.2, 1.35, 1.2), Vector3(3.2, 0.675, -5.6), velvet_mat)

	# Slanted Ramps (distinct positions & orientations!)
	_add_slanted_ramp("CredenzaRamp", Vector3(-0.6, 0.0, 8.2), Vector3(-5.2, 2.71, 8.2), 1.45, 0.16, oak_mat)
	_add_slanted_ramp("DeskRamp", Vector3(-1.4, 0.0, -7.4), Vector3(2.4, 2.53, -7.4), 1.45, 0.16, oak_mat)
	_add_slanted_ramp("MantelRamp", Vector3(7.2, 2.53, -7.4), Vector3(10.0, 3.42, -8.5), 1.35, 0.14, oak_mat)

	# Climbables (Rat-only)
	_add_climbable_curtain("SouthDrapes", Vector3(5.0, 0.0, 11.65), 3.80, Vector3(0.0, 0.0, -1.0), velvet_mat, brass_mat)
	_add_static_box("SouthWindowShelf", Vector3(3.4, 0.22, 1.6), Vector3(5.0, 3.69, 11.0), oak_mat)
	_add_climbable_rope("ChandelierRope", Vector3(2.0, 0.0, 1.62), 4.26, Vector3(0.0, 0.0, -1.0), gold_mat)
	_add_climbable_stand("MidShelfLadder", Vector3(-3.16, 0.0, -4.0), 4.62, Vector3(-1.0, 0.0, 0.0), oak_mat)
	_add_climbable_stand("WestShelfLadder", Vector3(-9.16, 0.0, -3.2), 4.62, Vector3(-1.0, 0.0, 0.0), oak_mat)
	_add_climbable_stand("FireplaceStand", Vector3(10.66, 0.0, -9.2), 5.62, Vector3(1.0, 0.0, 0.0), brass_mat)

	# Creative Platforms
	_add_bounce_pad("CushionPad", Vector3(2.0, 0.0, 3.4), Vector3(1.5, 0.36, 1.5), 12.8, 11.6, Color(0.72, 0.20, 0.28))
	_add_bounce_pad("BookSpringPad", Vector3(4.8, 2.53, -7.4), Vector3(1.15, 0.34, 1.15), 9.2, 8.5, Color(0.86, 0.74, 0.32))
	_add_static_box("HighStudyLoft", Vector3(3.4, 0.22, 2.0), Vector3(4.8, 4.45, -10.8), shelf_wood)
	_add_seesaw("RulerSeesaw", Vector3(4.7, 1.85, 5.8), 3.8, 1.25, Color(0.76, 0.62, 0.26))

	rat_spawn_points.assign([
		Vector3(-10.2, 0.05, -6.0), Vector3(-4.2, 0.05, -6.5),
		Vector3(-9.5, 0.05, 8.2), Vector3(-1.4, 0.05, 6.2), Vector3(-10.2, 0.05, 0.2),
	])
	cat_patrol_points.assign([
		Vector3(9.5, 0.0, 4.5), Vector3(8.5, 0.0, -2.0), Vector3(1.0, 0.0, -1.5),
		Vector3(-7.2, 0.0, -4.0), Vector3(-7.2, 0.0, 3.5), Vector3(-1.0, 0.0, 9.0),
		Vector3(6.5, 0.0, 8.5), Vector3(4.8, 2.53, -7.4), Vector3(-8.4, 2.71, 8.2),
	])
	rat_cover_points.assign([
		Vector3(-10.2, 0.0, -6.0), Vector3(-10.2, 0.0, 0.2), Vector3(-4.2, 0.0, -6.5),
		Vector3(-4.2, 0.0, -1.0), Vector3(-8.4, 0.0, 8.2), Vector3(2.0, 0.0, 9.6),
		Vector3(-1.4, 0.0, 6.2), Vector3(4.8, 0.0, -7.4), Vector3(13.5, 0.0, -9.2),
		Vector3(-7.2, 4.62, -4.0), Vector3(2.0, 4.26, 0.2), Vector3(4.8, 4.56, -10.8),
	])


# ==============================================================================
# MAP 3: THE GARAGE / WORKSHOP (Indoor — 2 Vehicles, Hydraulic Lift, Tire Stacks)
# ==============================================================================
func _build_garage_map() -> void:
	_build_indoor_env(Color(0.14, 0.16, 0.19), Color(0.68, 0.74, 0.82), Color(0.92, 0.96, 1.0), 2.8)
	_build_indoor_shell(
		_make_checker_floor(Color(0.45, 0.48, 0.52), Color(0.41, 0.44, 0.48), 0.5, 0.78),
		_make_mat(Color(0.64, 0.68, 0.72), 0.80)
	)
	exit_world_pos = Vector3(13.92, 0.0, -4.5)
	exit_b_world_pos = Vector3(-2.0, 0.0, 11.92)
	exit_b_rot_y = -PI * 0.5
	cat_spawn_point = Vector3(3.2, 0.05, 1.2)

	var steel_blue := _make_mat(Color(0.22, 0.34, 0.48), 0.45, 0.45)
	var metal_top := _make_mat(Color(0.58, 0.62, 0.66), 0.32, 0.60)
	var car_red := _make_mat(Color(0.78, 0.20, 0.18), 0.28, 0.40)
	var truck_blue := _make_mat(Color(0.22, 0.46, 0.76), 0.32, 0.35)
	var tire_black := _make_mat(Color(0.16, 0.17, 0.19), 0.88)
	var yellow_mat := _make_mat(Color(0.92, 0.74, 0.18), 0.48)
	var ply_mat := _make_mat(Color(0.68, 0.54, 0.36), 0.72)

	_add_visual_box("CautionBay", Vector3(1.0, 0.02, 18.0), Vector3(10.8, 0.01, 0.0), yellow_mat)

	# Vehicle 1: Red Sedan in West-Center (0.42m crawl undercarriage!)
	_add_raised_block("RedCarBody", Vector3(5.2, 1.65, 2.8), Vector3(-6.2, 0.42, -2.0), 0.42, car_red, tire_black,
		[Vector2(-1.7, -1.2), Vector2(1.7, -1.2), Vector2(-1.7, 1.2), Vector2(1.7, 1.2)], Vector2(0.55, 0.35))
	_add_static_box("RedCarCabin", Vector3(2.4, 0.90, 2.4), Vector3(-6.4, 2.52, -2.0), car_red)

	# Vehicle 2: Blue Pickup Truck in South-East (truck bed + cab)
	_add_raised_block("PickupChassis", Vector3(5.4, 1.75, 2.8), Vector3(5.0, 0.42, 7.6), 0.42, truck_blue, tire_black,
		[Vector2(-1.8, -1.2), Vector2(1.8, -1.2), Vector2(-1.8, 1.2), Vector2(1.8, 1.2)], Vector2(0.55, 0.35))
	_add_static_box("PickupCab", Vector3(2.1, 1.35, 2.6), Vector3(6.6, 2.84, 7.6), truck_blue)

	# Hydraulic Car Lift in North-Center (open floor underneath!)
	_add_raised_block("HydraulicLift", Vector3(4.4, 0.25, 2.8), Vector3(1.2, 2.55, -7.8), 2.55, steel_blue, yellow_mat,
		[Vector2(-1.2, 0.0), Vector2(1.2, 0.0)], Vector2(0.52, 0.52))
	_add_static_box("CraneBeam", Vector3(4.2, 0.22, 2.0), Vector3(1.2, 4.45, -7.8), yellow_mat)

	# Perimeter Tool Cabinets & Tire Stacks
	_add_raised_block("WestToolChest", Vector3(2.2, 2.8, 6.4), Vector3(-12.5, 0.42, -7.8), 0.42, car_red, tire_black,
		[Vector2(-0.85, -2.8), Vector2(0.85, -2.8), Vector2(-0.85, 2.8), Vector2(0.85, 2.8)], Vector2(0.28, 0.28))
	_add_static_box("WestLoft", Vector3(2.4, 0.22, 5.2), Vector3(-12.5, 3.33, -2.2), metal_top)
	_add_raised_block("SWRack", Vector3(4.8, 3.6, 2.0), Vector3(-10.8, 0.42, 9.8), 0.42, steel_blue, tire_black,
		[Vector2(-2.1, -0.75), Vector2(2.1, -0.75), Vector2(-2.1, 0.75), Vector2(2.1, 0.75)], Vector2(0.28, 0.28))

	# Tire Stacks & Oil Drums
	_add_static_cyl("TireStep1", 0.85, 0.85, 0.72, Vector3(-10.6, 0.36, 4.4), tire_black)
	_add_static_cyl("TireStep2", 0.85, 0.85, 1.44, Vector3(-9.0, 0.72, 6.2), tire_black)
	_add_static_cyl("OilDrum1", 0.75, 0.75, 2.20, Vector3(-1.5, 1.10, 6.8), yellow_mat)
	_add_static_cyl("OilDrum2", 0.75, 0.75, 2.20, Vector3(8.5, 1.10, -8.8), car_red)
	_add_static_cyl("OilDrum3", 0.75, 0.75, 2.20, Vector3(11.8, 1.10, 8.8), steel_blue)

	# Mid-Room Workbench Tower (connects to Red Car via Seesaw!)
	_add_raised_block("MidWorkbench", Vector3(2.4, 1.75, 2.4), Vector3(1.6, 0.42, -2.0), 0.42, ply_mat, steel_blue,
		[Vector2(-0.95, -0.95), Vector2(0.95, -0.95), Vector2(-0.95, 0.95), Vector2(0.95, 0.95)], Vector2(0.24, 0.24))

	# Slanted Ramps
	_add_slanted_ramp("PickupRamp", Vector3(-1.8, 0.0, 7.6), Vector3(2.3, 2.17, 7.6), 1.5, 0.16, metal_top)
	_add_slanted_ramp("LiftRamp", Vector3(6.8, 0.0, -7.8), Vector3(3.4, 2.80, -7.8), 1.45, 0.16, ply_mat)
	_add_slanted_ramp("CarLoftRamp", Vector3(-8.8, 2.07, -2.0), Vector3(-11.3, 3.44, -2.0), 1.40, 0.14, ply_mat)

	# Climbables (Rat-only)
	_add_climbable_rope("ChainHoist", Vector3(1.2, 0.0, -6.2), 4.56, Vector3(0.0, 0.0, -1.0), yellow_mat)
	_add_climbable_curtain("HoseWall", Vector3(-13.6, 0.0, 1.8), 3.44, Vector3(1.0, 0.0, 0.0), steel_blue, metal_top)
	_add_climbable_stand("SWRackStand", Vector3(-8.26, 0.0, 9.8), 4.02, Vector3(-1.0, 0.0, 0.0), yellow_mat)
	_add_climbable_stand("CarFrontStand", Vector3(-3.46, 0.0, -2.0), 2.07, Vector3(-1.0, 0.0, 0.0), tire_black)

	# Creative Platforms
	_add_bounce_pad("SpareTirePad", Vector3(-1.6, 0.0, -2.0), Vector3(1.5, 0.36, 1.5), 11.2, 10.2, Color(0.18, 0.18, 0.22))
	_add_bounce_pad("AirJackPad", Vector3(1.2, 2.80, -7.8), Vector3(1.2, 0.34, 1.2), 9.4, 8.6, Color(0.92, 0.45, 0.16))
	_add_seesaw("CrowbarBridge", Vector3(-1.6, 2.12, -2.0), 3.9, 1.30, Color(0.75, 0.78, 0.84))

	rat_spawn_points.assign([
		Vector3(-6.2, 0.05, -2.0), Vector3(-12.5, 0.05, -7.8),
		Vector3(-10.8, 0.05, 9.8), Vector3(5.0, 0.05, 7.6), Vector3(1.6, 0.05, -2.0),
	])
	cat_patrol_points.assign([
		Vector3(9.5, 0.0, -4.5), Vector3(9.5, 0.0, 2.5), Vector3(1.5, 0.0, 3.0),
		Vector3(-5.0, 0.0, 3.0), Vector3(-10.0, 0.0, 0.5), Vector3(-4.0, 0.0, -7.5),
		Vector3(5.5, 0.0, -5.0), Vector3(4.5, 2.17, 7.6), Vector3(-6.2, 2.07, -2.0),
	])
	rat_cover_points.assign([
		Vector3(-6.2, 0.0, -2.0), Vector3(-12.5, 0.0, -7.8), Vector3(-10.8, 0.0, 9.8),
		Vector3(5.0, 0.0, 7.6), Vector3(1.6, 0.0, -2.0), Vector3(-1.5, 0.0, 8.2),
		Vector3(12.8, 0.0, 9.2), Vector3(1.2, 2.80, -7.8), Vector3(1.2, 4.56, -7.8),
		Vector3(-12.5, 3.44, -2.2), Vector3(-10.8, 4.02, 9.8),
	])


# ==============================================================================
# MAP 4: BACKYARD GARDEN (Outdoor — Oak Tree, Gazebo, Pond, Shed)
# ==============================================================================
func _build_garden_map() -> void:
	_build_outdoor_env(Color(0.50, 0.78, 0.96), Color(0.78, 0.88, 0.98), Color(1.0, 0.96, 0.84), 1.35, Color(0.82, 0.88, 0.96))
	var fence_mat := _make_mat(Color(0.58, 0.40, 0.24), 0.78)
	_build_outdoor_shell(
		_make_checker_floor(Color(0.32, 0.60, 0.28), Color(0.28, 0.54, 0.24), 0.4, 0.88),
		fence_mat, 4.4
	)
	exit_world_pos = Vector3(13.92, 0.0, 0.0)
	exit_b_world_pos = Vector3(-8.5, 0.0, -11.92)
	exit_b_rot_y = PI * 0.5
	cat_spawn_point = Vector3(-1.0, 0.05, -0.5)

	var planter_mat := _make_mat(Color(0.62, 0.34, 0.22), 0.82)
	var hedge_mat := _make_mat(Color(0.22, 0.48, 0.20), 0.85)
	var bark_mat := _make_mat(Color(0.42, 0.28, 0.18), 0.84)
	var dark_bark := _make_mat(Color(0.28, 0.18, 0.12), 0.88)
	var stone_mat := _make_mat(Color(0.68, 0.68, 0.66), 0.78)
	var shed_mat := _make_mat(Color(0.46, 0.62, 0.42), 0.72)
	var vine_mat := _make_mat(Color(0.26, 0.62, 0.26), 0.75)

	for sx in [-4.5, 0.0, 4.5, 9.0]:
		_add_visual_box("GardenStone", Vector3(1.5, 0.03, 1.3), Vector3(sx, 0.015, 0.8), stone_mat)

	# Giant Oak Tree in NW Quarter with low & high branch platforms
	_add_static_cyl("OakTrunk", 1.25, 1.45, 5.4, Vector3(-7.6, 2.7, -5.6), bark_mat)
	_add_static_box("OakLowBranch", Vector3(4.8, 0.24, 3.8), Vector3(-6.4, 2.45, -5.6), bark_mat)
	_add_static_box("OakHighCanopy", Vector3(4.6, 0.28, 4.4), Vector3(-7.6, 4.35, -5.6), hedge_mat)
	# Hollow Log tunnel nearby
	_add_raised_block("HollowLog", Vector3(4.4, 1.15, 1.8), Vector3(-7.6, 0.42, 0.6), 0.42, dark_bark, dark_bark,
		[Vector2(-1.8, -0.7), Vector2(1.8, -0.7), Vector2(-1.8, 0.7), Vector2(1.8, 0.7)], Vector2(0.30, 0.24))

	# Garden Gazebo in South-East (0.42m crawl space under deck + roof platform!)
	_add_raised_block("GazeboDeck", Vector3(5.0, 0.28, 5.0), Vector3(6.2, 0.42, 6.2), 0.42, fence_mat, dark_bark,
		[Vector2(-2.1, -2.1), Vector2(2.1, -2.1), Vector2(-2.1, 2.1), Vector2(2.1, 2.1)], Vector2(0.35, 0.35))
	for px in [-2.1, 2.1]:
		for pz in [-2.1, 2.1]:
			_add_static_cyl("GazeboPost", 0.16, 0.16, 2.25, Vector3(6.2 + px, 1.82, 6.2 + pz), fence_mat)
	_add_static_box("GazeboRoof", Vector3(5.4, 0.26, 5.4), Vector3(6.2, 3.05, 6.2), planter_mat)

	# Garden Shed in North-East (0.42m under-skid tunnel + behind gap)
	_add_raised_block("GardenShed", Vector3(3.4, 2.2, 3.0), Vector3(9.4, 0.42, -8.2), 0.42, shed_mat, dark_bark,
		[Vector2(-1.4, -1.2), Vector2(1.4, -1.2), Vector2(-1.4, 1.2), Vector2(1.4, 1.2)], Vector2(0.30, 0.30))

	# Birdbath & Stepping Lilypads in South-West
	_add_visual_box("PondWater", Vector3(5.6, 0.03, 4.8), Vector3(-7.4, 0.015, 7.2), _make_mat(Color(0.24, 0.56, 0.78), 0.25))
	_add_static_cyl("Lilypad1", 0.75, 0.75, 0.55, Vector3(-9.0, 0.275, 6.2), vine_mat)
	_add_static_cyl("Lilypad2", 0.75, 0.75, 1.05, Vector3(-7.4, 0.525, 7.8), vine_mat)
	_add_static_cyl("BirdbathBasin", 1.25, 0.95, 0.26, Vector3(-5.5, 2.15, 6.6), stone_mat)
	_add_static_cyl("BirdbathPillar", 0.32, 0.45, 2.02, Vector3(-5.5, 1.01, 6.6), stone_mat)

	# Raised Planter Hedges
	_add_raised_block("WestPlanter", Vector3(2.0, 1.8, 7.0), Vector3(-12.5, 0.42, -3.5), 0.42, planter_mat, stone_mat,
		[Vector2(-0.75, -3.1), Vector2(0.75, -3.1), Vector2(-0.75, 3.1), Vector2(0.75, 3.1)], Vector2(0.28, 0.28))
	_add_static_box("WestHedgeTop", Vector3(2.1, 0.9, 7.0), Vector3(-12.5, 2.67, -3.5), hedge_mat)
	_add_raised_block("NorthPlanter", Vector3(6.0, 1.8, 2.0), Vector3(-0.5, 0.42, -10.5), 0.42, planter_mat, stone_mat,
		[Vector2(-2.7, -0.75), Vector2(2.7, -0.75), Vector2(-2.7, 0.75), Vector2(2.7, 0.75)], Vector2(0.28, 0.28))

	# Mid-North Pergola Tower for Seesaw connection to Oak Branch
	_add_raised_block("NorthArbor", Vector3(2.4, 0.24, 2.4), Vector3(1.6, 2.33, -5.6), 2.33, fence_mat, bark_mat,
		[Vector2(-0.95, -0.95), Vector2(0.95, -0.95), Vector2(-0.95, 0.95), Vector2(0.95, 0.95)], Vector2(0.22, 0.22))

	# Slanted Ramps
	_add_slanted_ramp("OakRamp", Vector3(0.4, 0.0, -5.6), Vector3(-4.0, 2.57, -5.6), 1.45, 0.16, bark_mat)
	_add_slanted_ramp("GazeboDeckRamp", Vector3(2.2, 0.0, 6.2), Vector3(3.7, 0.70, 6.2), 1.50, 0.14, fence_mat)
	_add_slanted_ramp("ShedRamp", Vector3(3.2, 0.0, -8.2), Vector3(7.7, 2.62, -8.2), 1.45, 0.16, fence_mat)

	# Climbables (Rat-only)
	_add_climbable_curtain("WestIvyWall", Vector3(-13.6, 0.0, 4.2), 3.60, Vector3(1.0, 0.0, 0.0), vine_mat, bark_mat)
	_add_static_box("WestFencePerch", Vector3(1.8, 0.22, 3.2), Vector3(-12.9, 3.49, 4.2), fence_mat)
	_add_climbable_rope("OakVineRope", Vector3(-7.6, 0.0, -3.6), 4.49, Vector3(0.0, 0.0, -1.0), vine_mat)
	_add_climbable_rope("GazeboFlowerRope", Vector3(6.2, 0.0, 3.4), 3.18, Vector3(0.0, 0.0, 1.0), _make_mat(Color(0.82, 0.74, 0.52), 0.85))
	_add_climbable_stand("ShedChainStand", Vector3(11.24, 0.0, -8.2), 2.62, Vector3(-1.0, 0.0, 0.0), stone_mat)

	# Creative Platforms
	_add_bounce_pad("MushroomPad", Vector3(-7.6, 0.0, 3.0), Vector3(1.5, 0.38, 1.5), 11.6, 10.4, Color(0.88, 0.24, 0.22))
	_add_bounce_pad("CompostPad", Vector3(6.2, 0.70, 6.2), Vector3(1.3, 0.34, 1.3), 9.6, 8.8, Color(0.76, 0.48, 0.24))
	_add_seesaw("DriftwoodBridge", Vector3(-1.8, 2.55, -5.6), 4.4, 1.30, Color(0.58, 0.40, 0.24))

	rat_spawn_points.assign([
		Vector3(-12.5, 0.05, -3.5), Vector3(-7.6, 0.05, 0.6),
		Vector3(-0.5, 0.05, -10.5), Vector3(6.2, 0.05, 6.2), Vector3(9.4, 0.05, -8.2),
	])
	cat_patrol_points.assign([
		Vector3(9.0, 0.0, 0.0), Vector3(6.2, 0.70, 6.2), Vector3(1.5, 0.0, 7.5),
		Vector3(-4.0, 0.0, 3.5), Vector3(-4.2, 0.0, -3.0), Vector3(3.0, 0.0, -4.5),
		Vector3(9.5, 0.0, -4.5), Vector3(-6.4, 2.57, -5.6), Vector3(9.4, 2.62, -8.2),
	])
	rat_cover_points.assign([
		Vector3(-12.5, 0.0, -3.5), Vector3(-7.6, 0.0, 0.6), Vector3(-0.5, 0.0, -10.5),
		Vector3(6.2, 0.0, 6.2), Vector3(9.4, 0.0, -8.2), Vector3(12.2, 0.0, -8.2),
		Vector3(-7.6, 4.49, -5.6), Vector3(6.2, 3.18, 6.2), Vector3(-12.9, 3.60, 4.2),
		Vector3(9.4, 2.62, -8.2),
	])


# ==============================================================================
# MAP 5: ROOFTOP TERRACE (Outdoor Night — Water Tower, HVAC Terraces, Pergola)
# ==============================================================================
func _build_rooftop_map() -> void:
	_build_outdoor_env(Color(0.08, 0.11, 0.20), Color(0.32, 0.38, 0.56), Color(0.72, 0.82, 1.0), 1.10, Color(0.42, 0.48, 0.68))
	var parapet_mat := _make_mat(Color(0.44, 0.46, 0.50), 0.78)
	_build_outdoor_shell(
		_make_checker_floor(Color(0.30, 0.33, 0.38), Color(0.25, 0.28, 0.33), 0.5, 0.72),
		parapet_mat, 3.2
	)
	exit_world_pos = Vector3(13.92, 0.0, -3.5)
	exit_b_world_pos = Vector3(1.5, 0.0, 11.92)
	exit_b_rot_y = -PI * 0.5
	cat_spawn_point = Vector3(-1.8, 0.05, 0.8)

	var hvac_mat := _make_mat(Color(0.56, 0.60, 0.65), 0.38, 0.48)
	var deck_mat := _make_mat(Color(0.48, 0.34, 0.22), 0.65)
	var steel_dark := _make_mat(Color(0.24, 0.26, 0.30), 0.45, 0.55)
	var tank_mat := _make_mat(Color(0.34, 0.52, 0.66), 0.42, 0.35)
	var awning_mat := _make_mat(Color(0.84, 0.42, 0.18), 0.68)
	var glass_mat := _make_mat(Color(0.32, 0.62, 0.78), 0.18, 0.25)

	# City Skyline Silhouettes outside parapet
	var skyline_mat := _make_mat(Color(0.11, 0.14, 0.22), 0.9)
	for t in [[Vector3(-24, 6, -18), Vector3(8, 22, 8)], [Vector3(24, 8, -20), Vector3(9, 28, 9)],
			  [Vector3(-25, 5, 16), Vector3(7, 18, 10)], [Vector3(25, 7, 18), Vector3(10, 24, 8)],
			  [Vector3(0, 6, -24), Vector3(12, 20, 7)]]:
		_add_visual_box("SkylineTower", t[1], t[0], skyline_mat)

	# Twin Water Tower in North-West (0.42m crawl under steel stilts + tank platform at 2.85m!)
	_add_raised_block("WaterTowerDeck", Vector3(4.0, 0.24, 4.0), Vector3(-9.8, 2.61, -7.6), 2.61, deck_mat, steel_dark,
		[Vector2(-1.6, -1.6), Vector2(1.6, -1.6), Vector2(-1.6, 1.6), Vector2(1.6, 1.6)], Vector2(0.32, 0.32))
	_add_static_cyl("WaterTank", 1.45, 1.45, 2.30, Vector3(-9.8, 4.00, -7.6), tank_mat)
	# Under-tower utility box (0.42m crawl pocket!)
	_add_raised_block("PumpBox", Vector3(2.2, 1.3, 2.2), Vector3(-9.8, 0.42, -7.6), 0.42, hvac_mat, steel_dark,
		[Vector2(-0.85, -0.85), Vector2(0.85, -0.85), Vector2(-0.85, 0.85), Vector2(0.85, 0.85)], Vector2(0.22, 0.22))

	# Stepped Terraced HVAC Ducts across South-West -> South-Center (0.42m underneath!)
	_add_raised_block("DuctLow", Vector3(5.2, 1.40, 2.2), Vector3(-10.2, 0.42, 7.2), 0.42, hvac_mat, steel_dark,
		[Vector2(-2.3, -0.85), Vector2(2.3, -0.85), Vector2(-2.3, 0.85), Vector2(2.3, 0.85)], Vector2(0.26, 0.26))
	_add_raised_block("DuctHigh", Vector3(5.2, 2.20, 2.2), Vector3(-3.2, 0.42, 7.2), 0.42, hvac_mat, steel_dark,
		[Vector2(-2.3, -0.85), Vector2(2.3, -0.85), Vector2(-2.3, 0.85), Vector2(2.3, 0.85)], Vector2(0.26, 0.26))

	# Central Glass Skylight + Vent Pipes
	_add_static_box("SkylightBase", Vector3(3.8, 0.70, 3.2), Vector3(0.4, 0.35, -1.6), parapet_mat)
	_add_static_box("SkylightGlass", Vector3(3.0, 0.70, 2.4), Vector3(0.4, 1.05, -1.6), glass_mat)

	# North Solar Deck + East Comms Tower (connected by Seesaw!)
	_add_raised_block("SolarArray", Vector3(3.4, 2.0, 2.4), Vector3(-1.5, 0.42, -7.2), 0.42, steel_dark, hvac_mat,
		[Vector2(-1.4, -0.95), Vector2(1.4, -0.95), Vector2(-1.4, 0.95), Vector2(1.4, 0.95)], Vector2(0.26, 0.26))
	_add_raised_block("CommsTower", Vector3(2.8, 3.2, 2.6), Vector3(8.5, 0.42, -8.2), 0.42, hvac_mat, steel_dark,
		[Vector2(-1.1, -1.0), Vector2(1.1, -1.0), Vector2(-1.1, 1.0), Vector2(1.1, 1.0)], Vector2(0.28, 0.28))
	_add_raised_block("MidBridgeStand", Vector3(2.2, 0.22, 2.2), Vector3(4.2, 2.20, -7.2), 2.20, hvac_mat, steel_dark,
		[Vector2(-0.88, -0.88), Vector2(0.88, -0.88), Vector2(-0.88, 0.88), Vector2(0.88, 0.88)], Vector2(0.20, 0.20))

	# South-East Pergola Patio (4 slender posts + pergola roof + 2 lounge chairs)
	_add_static_box("PergolaRoof", Vector3(4.8, 0.22, 4.4), Vector3(7.4, 3.10, 6.2), deck_mat)
	for px in [-2.1, 2.1]:
		for pz in [-1.9, 1.9]:
			_add_static_cyl("PergolaPost", 0.14, 0.14, 3.0, Vector3(7.4 + px, 1.5, 6.2 + pz), deck_mat)
	_add_raised_block("LoungerA", Vector3(2.2, 0.22, 1.1), Vector3(6.2, 0.42, 5.2), 0.42, awning_mat, steel_dark,
		[Vector2(-0.9, -0.4), Vector2(0.9, -0.4), Vector2(-0.9, 0.4), Vector2(0.9, 0.4)], Vector2(0.14, 0.14))
	_add_raised_block("LoungerB", Vector3(2.2, 0.22, 1.1), Vector3(6.2, 0.42, 7.2), 0.42, awning_mat, steel_dark,
		[Vector2(-0.9, -0.4), Vector2(0.9, -0.4), Vector2(-0.9, 0.4), Vector2(0.9, 0.4)], Vector2(0.14, 0.14))

	# Overhead Rooftop Beam (target for Exhaust Bounce Pad)
	_add_static_box("OverheadCrane", Vector3(3.4, 0.22, 2.2), Vector3(-3.2, 4.40, 3.2), steel_dark)

	# Slanted Ramps
	_add_slanted_ramp("DuctLowRamp", Vector3(-13.2, 0.0, 2.6), Vector3(-11.4, 1.82, 6.2), 1.45, 0.16, hvac_mat)
	_add_slanted_ramp("DuctStepRamp", Vector3(-7.6, 1.82, 7.2), Vector3(-5.8, 2.62, 7.2), 1.45, 0.14, hvac_mat)
	_add_slanted_ramp("PergolaRamp", Vector3(0.4, 0.0, 6.2), Vector3(5.0, 3.21, 6.2), 1.45, 0.16, deck_mat)

	# Climbables (Rat-only)
	_add_climbable_stand("WaterTowerLadder", Vector3(-7.66, 0.0, -7.6), 2.85, Vector3(-1.0, 0.0, 0.0), steel_dark)
	_add_climbable_rope("CommsGuyRope", Vector3(7.0, 0.0, -8.2), 3.62, Vector3(1.0, 0.0, 0.0), awning_mat)
	_add_climbable_curtain("PergolaLights", Vector3(7.4, 0.0, 3.85), 3.21, Vector3(0.0, 0.0, 1.0), awning_mat, steel_dark)
	_add_climbable_stand("SkylightPipe", Vector3(-1.66, 0.0, -1.6), 1.40, Vector3(1.0, 0.0, 0.0), hvac_mat)

	# Creative Platforms
	_add_bounce_pad("ExhaustUpdraftPad", Vector3(-3.2, 2.62, 7.2), Vector3(1.35, 0.34, 1.35), 9.6, 8.8, Color(0.24, 0.72, 0.86))
	_add_bounce_pad("PatioSpringPad", Vector3(4.4, 0.0, 1.6), Vector3(1.5, 0.36, 1.5), 11.4, 10.4, Color(0.92, 0.56, 0.22))
	_add_seesaw("ScaffoldingBridge", Vector3(1.4, 2.45, -7.2), 3.6, 1.30, Color(0.68, 0.72, 0.78))

	rat_spawn_points.assign([
		Vector3(-9.8, 0.05, -7.6), Vector3(-10.2, 0.05, 7.2),
		Vector3(-3.2, 0.05, 7.2), Vector3(-1.5, 0.05, -7.2), Vector3(6.2, 0.05, 5.2),
	])
	cat_patrol_points.assign([
		Vector3(10.0, 0.0, -3.5), Vector3(10.0, 0.0, 2.0), Vector3(3.5, 0.0, 2.5),
		Vector3(-4.5, 0.0, 2.5), Vector3(-11.0, 0.0, -2.0), Vector3(-4.5, 0.0, -4.5),
		Vector3(4.5, 0.0, -5.0), Vector3(-10.2, 1.82, 7.2), Vector3(7.4, 3.21, 6.2),
	])
	rat_cover_points.assign([
		Vector3(-9.8, 0.0, -7.6), Vector3(-10.2, 0.0, 7.2), Vector3(-3.2, 0.0, 7.2),
		Vector3(-1.5, 0.0, -7.2), Vector3(8.5, 0.0, -8.2), Vector3(6.2, 0.0, 5.2),
		Vector3(6.2, 0.0, 7.2), Vector3(-9.8, 2.85, -7.6), Vector3(7.4, 3.21, 6.2),
		Vector3(8.5, 3.62, -8.2), Vector3(-3.2, 4.51, 3.2),
	])


# ==============================================================================
# SHARED BUILDERS & PER-MAP CLUTTER / NAV LINKS
# ==============================================================================
func _build_chair(chair_name: String, base_pos: Vector3, back_z_sign: float, mat: Material, leg_mat: Material) -> void:
	_add_raised_block(chair_name, Vector3(1.0, 0.14, 1.0), Vector3(base_pos.x, 0.42, base_pos.z), 0.42, mat, leg_mat,
		[Vector2(-0.42, -0.42), Vector2(0.42, -0.42), Vector2(-0.42, 0.42), Vector2(0.42, 0.42)], Vector2(0.12, 0.12))
	_add_static_box(chair_name + "_Back", Vector3(1.0, 1.1, 0.14),
		Vector3(base_pos.x, 1.11, base_pos.z + back_z_sign * 0.43), mat)


func _add_bounce_pad(pad_name: String, pos: Vector3, size: Vector3, rat_v: float, cat_v: float, color: Color) -> void:
	var pad := BouncePad.new()
	pad.name = pad_name
	pad.position = pos
	pad.setup(size, rat_v, cat_v, color, pad_name)
	pad.bounced.connect(_on_bounce_triggered)
	_platforms_root.add_child(pad)


func _add_seesaw(bridge_name: String, pos: Vector3, length: float, width: float, color: Color) -> void:
	var seesaw := SeesawBridge.new()
	seesaw.name = bridge_name
	seesaw.position = pos
	seesaw.setup(length, width, color)
	seesaw.cat_clattered.connect(_on_seesaw_clattered)
	_platforms_root.add_child(seesaw)


func _build_indoor_env(bg_color: Color, ambient_color: Color, light_color: Color, light_energy: float) -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = bg_color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient_color
	env.ambient_light_energy = 0.74
	world_env.environment = env
	add_child(world_env)

	var light_positions := [Vector3(-6.5, 6.2, -5.0), Vector3(6.5, 6.2, -5.0), Vector3(-6.5, 6.2, 5.0), Vector3(6.5, 6.2, 5.0)]
	for i in light_positions.size():
		var light := OmniLight3D.new()
		light.position = light_positions[i]
		light.light_color = light_color
		light.light_energy = light_energy
		light.omni_range = 18.0
		light.omni_attenuation = 1.15
		light.shadow_enabled = (i % 2 == 0)
		add_child(light)


func _build_outdoor_env(sky_color: Color, ambient_color: Color, sun_color: Color, sun_energy: float, fill_color: Color) -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = sky_color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient_color
	env.ambient_light_energy = 0.78
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.light_color = sun_color
	sun.light_energy = sun_energy
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-52.0, 32.0, 0.0)
	add_child(sun)

	var fill := OmniLight3D.new()
	fill.position = Vector3(0.0, 9.0, 0.0)
	fill.light_color = fill_color
	fill.light_energy = 1.1
	fill.omni_range = 28.0
	add_child(fill)


func _build_indoor_shell(floor_mat: Material, wall_mat: Material) -> void:
	_add_static_box("Floor", Vector3(28.4, 0.4, 24.4), Vector3(0.0, -0.2, 0.0), floor_mat)
	_add_static_box("WallNorth", Vector3(29.2, 7.0, 0.6), Vector3(0.0, 3.5, -12.3), wall_mat)
	_add_static_box("WallSouth", Vector3(29.2, 7.0, 0.6), Vector3(0.0, 3.5, 12.3), wall_mat)
	_add_static_box("WallWest", Vector3(0.6, 7.0, 24.0), Vector3(-14.3, 3.5, 0.0), wall_mat)
	_add_static_box("WallEast", Vector3(0.6, 7.0, 24.0), Vector3(14.3, 3.5, 0.0), wall_mat)

	var ceiling := _add_static_box("Ceiling", Vector3(29.2, 0.4, 24.6), Vector3(0.0, 7.2, 0.0), wall_mat)
	for child in ceiling.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_outdoor_shell(floor_mat: Material, fence_mat: Material, wall_h: float) -> void:
	_add_static_box("Floor", Vector3(28.4, 0.4, 24.4), Vector3(0.0, -0.2, 0.0), floor_mat)
	_add_static_box("WallNorth", Vector3(29.2, wall_h, 0.6), Vector3(0.0, wall_h * 0.5, -12.3), fence_mat)
	_add_static_box("WallSouth", Vector3(29.2, wall_h, 0.6), Vector3(0.0, wall_h * 0.5, 12.3), fence_mat)
	_add_static_box("WallWest", Vector3(0.6, wall_h, 24.0), Vector3(-14.3, wall_h * 0.5, 0.0), fence_mat)
	_add_static_box("WallEast", Vector3(0.6, wall_h, 24.0), Vector3(14.3, wall_h * 0.5, 0.0), fence_mat)

	_add_invisible_barrier(Vector3(29.2, 6.0, 0.6), Vector3(0.0, wall_h + 3.0, -12.3))
	_add_invisible_barrier(Vector3(29.2, 6.0, 0.6), Vector3(0.0, wall_h + 3.0, 12.3))
	_add_invisible_barrier(Vector3(0.6, 6.0, 24.0), Vector3(-14.3, wall_h + 3.0, 0.0))
	_add_invisible_barrier(Vector3(0.6, 6.0, 24.0), Vector3(14.3, wall_h + 3.0, 0.0))


func _add_invisible_barrier(size: Vector3, pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.collision_layer = 1
	sb.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	sb.add_child(col)
	add_child(sb)


func _add_visual_box(node_name: String, size: Vector3, pos: Vector3, mat: Material) -> void:
	var custom_prop := AssetLibrary.try_instantiate_prop(node_name)
	if custom_prop != null:
		custom_prop.name = node_name
		custom_prop.position = pos
		_decor_root.add_child(custom_prop)
		return
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	_decor_root.add_child(mi)


func _add_raised_block(
	block_name: String,
	body_size: Vector3,
	body_bottom_pos: Vector3,
	leg_height: float,
	body_mat: Material,
	leg_mat: Material,
	leg_offsets: Array,
	leg_footprint: Vector2
) -> void:
	var body_center := Vector3(body_bottom_pos.x, body_bottom_pos.y + body_size.y * 0.5, body_bottom_pos.z)
	_add_static_box(block_name, body_size, body_center, body_mat)
	for i in leg_offsets.size():
		var off: Vector2 = leg_offsets[i]
		var leg_center := Vector3(body_bottom_pos.x + off.x, leg_height * 0.5, body_bottom_pos.z + off.y)
		_add_static_box("%s_Leg%d" % [block_name, i], Vector3(leg_footprint.x, leg_height, leg_footprint.y), leg_center, leg_mat)


func _add_static_box(node_name: String, size: Vector3, pos: Vector3, mat: Material) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.position = pos
	sb.collision_layer = 1
	sb.collision_mask = 0

	var custom_prop := AssetLibrary.try_instantiate_prop(node_name)
	if custom_prop != null:
		sb.add_child(custom_prop)
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		sb.add_child(mi)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	sb.add_child(col)

	_nav_geo_root.add_child(sb)
	return sb


func _add_static_cyl(node_name: String, top_r: float, bottom_r: float, height: float, pos: Vector3, mat: Material) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.position = pos
	sb.collision_layer = 1
	sb.collision_mask = 0

	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bottom_r
	cm.height = height
	cm.radial_segments = 16
	mi.mesh = cm
	mi.material_override = mat
	sb.add_child(mi)

	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = maxf(top_r, bottom_r)
	shape.height = height
	col.shape = shape
	sb.add_child(col)

	_nav_geo_root.add_child(sb)
	return sb


func _add_slanted_ramp(node_name: String, start_pos: Vector3, end_pos: Vector3, width: float, thickness: float, mat: Material) -> void:
	var diff := end_pos - start_pos
	var slope_len := diff.length()
	if slope_len < 0.1:
		return

	var fwd := diff.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var up_n := right.cross(fwd).normalized()

	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.position = (start_pos + end_pos) * 0.5 - up_n * (thickness * 0.5)
	sb.basis = Basis(right, up_n, -fwd)
	sb.collision_layer = 1
	sb.collision_mask = 0

	var size := Vector3(width, thickness, slope_len)
	var custom_prop := AssetLibrary.try_instantiate_prop(node_name)
	if custom_prop != null:
		sb.add_child(custom_prop)
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		sb.add_child(mi)

	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	col.shape = bs
	sb.add_child(col)

	_nav_geo_root.add_child(sb)


func _add_climbable_curtain(node_name: String, base_pos: Vector3, height: float, exit_dir: Vector3, cloth_mat: Material, rod_mat: Material) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = base_pos
	_platforms_root.add_child(root)

	var face_dir := -exit_dir.normalized()
	var rot_y := atan2(-face_dir.x, -face_dir.z)
	root.rotation.y = rot_y

	var rod := MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.top_radius = 0.06
	rc.bottom_radius = 0.06
	rc.height = 2.6
	rod.mesh = rc
	rod.rotation.z = PI * 0.5
	rod.position = Vector3(0.0, height + 0.15, 0.0)
	rod.material_override = rod_mat
	root.add_child(rod)

	for i in 4:
		var pleat := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.48, height, 0.10)
		pleat.mesh = pb
		pleat.position = Vector3(-0.82 + float(i) * 0.55, height * 0.5, -0.06 if (i % 2 == 0) else 0.0)
		pleat.material_override = cloth_mat
		root.add_child(pleat)

	var area := ClimbableSurface.new()
	area.position = Vector3(0.0, height * 0.5, 0.0)
	area.setup(Vector3(2.3, height + 0.35, 0.95), base_pos.y + height, exit_dir, "curtain")
	root.add_child(area)


func _add_climbable_rope(node_name: String, base_pos: Vector3, height: float, exit_dir: Vector3, rope_mat: Material) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = base_pos
	_platforms_root.add_child(root)

	var rope := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.06
	cyl.bottom_radius = 0.06
	cyl.height = height
	rope.mesh = cyl
	rope.position = Vector3(0.0, height * 0.5, 0.0)
	rope.material_override = rope_mat
	root.add_child(rope)

	var knot_count := int(height / 0.65)
	for k in knot_count:
		var knot := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.10
		sph.height = 0.18
		knot.mesh = sph
		knot.position = Vector3(0.0, 0.45 + float(k) * 0.65, 0.0)
		knot.material_override = rope_mat
		root.add_child(knot)

	var area := ClimbableSurface.new()
	area.position = Vector3(0.0, height * 0.5, 0.0) - exit_dir.normalized() * 0.12
	area.setup(Vector3(0.85, height + 0.35, 0.85), base_pos.y + height, exit_dir, "rope")
	root.add_child(area)


func _add_climbable_stand(node_name: String, base_pos: Vector3, height: float, exit_dir: Vector3, mat: Material) -> void:
	var root := Node3D.new()
	root.name = node_name
	root.position = base_pos
	_platforms_root.add_child(root)

	var face_dir := -exit_dir.normalized()
	var side_dir := face_dir.cross(Vector3.UP).normalized()

	for s in [-0.24, 0.24]:
		var rail := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.045
		rm.bottom_radius = 0.045
		rm.height = height
		rail.mesh = rm
		rail.position = side_dir * s + Vector3(0.0, height * 0.5, 0.0)
		rail.material_override = mat
		root.add_child(rail)

	var rung_count := int(height / 0.45)
	for r in rung_count:
		var rung := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.54, 0.06, 0.06)
		rung.mesh = bm
		rung.position = Vector3(0.0, 0.35 + float(r) * 0.45, 0.0)
		rung.rotation.y = atan2(-face_dir.x, -face_dir.z)
		rung.material_override = mat
		root.add_child(rung)

	var area := ClimbableSurface.new()
	area.position = face_dir * 0.18 + Vector3(0.0, height * 0.5, 0.0)
	area.setup(Vector3(0.90, height + 0.35, 0.90), base_pos.y + height, exit_dir, "stand")
	root.add_child(area)


func _on_bounce_triggered(world_pos: Vector3, is_rat: bool) -> void:
	platform_sound_ping.emit(world_pos, 5.5 if is_rat else 7.5, "bounce")


func _on_seesaw_clattered(world_pos: Vector3, radius: float) -> void:
	platform_sound_ping.emit(world_pos, radius, "seesaw")


func _build_exit_vent() -> void:
	exit_vents.clear()

	var vent_a := ExitVent.new()
	vent_a.name = "ExitVentA"
	vent_a.vent_label = "Exit A"
	vent_a.position = exit_world_pos
	vent_a.rotation.y = 0.0
	add_child(vent_a)
	exit_vents.append(vent_a)
	exit_vent = vent_a

	var vent_b := ExitVent.new()
	vent_b.name = "ExitVentB"
	vent_b.vent_label = "Exit B"
	vent_b.position = exit_b_world_pos
	vent_b.rotation.y = exit_b_rot_y
	add_child(vent_b)
	exit_vents.append(vent_b)


func _spawn_clutter() -> void:
	var clutter_defs := []
	match map_id:
		"study":
			clutter_defs = [
				[ClutterProp.PropKind.BOOK, Vector3(9.0, 0.12, 2.5), Color(0.62, 0.22, 0.20)],
				[ClutterProp.PropKind.BOOK, Vector3(4.5, 0.12, 1.5), Color(0.22, 0.38, 0.64)],
				[ClutterProp.PropKind.CUP, Vector3(6.8, 0.22, -2.5), Color(0.76, 0.62, 0.26)],
				[ClutterProp.PropKind.MARBLE, Vector3(-6.8, 0.16, -1.2), Color(0.28, 0.72, 0.48)],
				[ClutterProp.PropKind.MARBLE, Vector3(-7.1, 0.16, -0.9), Color(0.88, 0.64, 0.22)],
				[ClutterProp.PropKind.BOOK, Vector3(-2.0, 0.12, 3.8), Color(0.36, 0.52, 0.30)],
				[ClutterProp.PropKind.CUP, Vector3(9.2, 0.22, 7.2), Color(0.42, 0.26, 0.18)],
				[ClutterProp.PropKind.BALL, Vector3(0.5, 0.26, -3.5), Color(0.68, 0.24, 0.28)],
			]
		"garage":
			clutter_defs = [
				[ClutterProp.PropKind.BALL, Vector3(8.5, 0.26, -2.0), Color(0.88, 0.76, 0.18)],
				[ClutterProp.PropKind.BALL, Vector3(3.2, 0.26, 4.2), Color(0.85, 0.32, 0.18)],
				[ClutterProp.PropKind.CUP, Vector3(9.4, 0.22, -6.2), Color(0.22, 0.38, 0.58)],
				[ClutterProp.PropKind.UTENSIL, Vector3(-2.5, 0.08, 2.8), Color(0.68, 0.72, 0.78)],
				[ClutterProp.PropKind.UTENSIL, Vector3(-8.2, 0.08, 1.8), Color(0.68, 0.72, 0.78)],
				[ClutterProp.PropKind.MARBLE, Vector3(5.0, 0.16, -3.5), Color(0.74, 0.76, 0.80)],
				[ClutterProp.PropKind.MARBLE, Vector3(5.4, 0.16, -3.2), Color(0.74, 0.76, 0.80)],
				[ClutterProp.PropKind.CUP, Vector3(0.5, 0.22, 9.2), Color(0.82, 0.24, 0.20)],
			]
		"garden":
			clutter_defs = [
				[ClutterProp.PropKind.BALL, Vector3(2.2, 0.26, 2.8), Color(0.88, 0.30, 0.24)],
				[ClutterProp.PropKind.BALL, Vector3(-3.0, 0.26, -1.8), Color(0.95, 0.78, 0.22)],
				[ClutterProp.PropKind.CUP, Vector3(8.5, 0.22, -2.2), Color(0.68, 0.36, 0.22)],
				[ClutterProp.PropKind.CUP, Vector3(1.5, 0.22, 8.8), Color(0.68, 0.36, 0.22)],
				[ClutterProp.PropKind.MARBLE, Vector3(5.2, 0.16, -2.0), Color(0.62, 0.65, 0.66)],
				[ClutterProp.PropKind.MARBLE, Vector3(5.6, 0.16, -1.7), Color(0.45, 0.68, 0.42)],
				[ClutterProp.PropKind.UTENSIL, Vector3(-3.8, 0.08, 4.5), Color(0.68, 0.48, 0.28)],
			]
		"rooftop":
			clutter_defs = [
				[ClutterProp.PropKind.CUP, Vector3(9.5, 0.22, -1.5), Color(0.82, 0.22, 0.24)],
				[ClutterProp.PropKind.CUP, Vector3(4.2, 0.22, -2.5), Color(0.24, 0.56, 0.86)],
				[ClutterProp.PropKind.BALL, Vector3(2.5, 0.26, 3.8), Color(0.92, 0.60, 0.20)],
				[ClutterProp.PropKind.UTENSIL, Vector3(-6.2, 0.08, 2.4), Color(0.70, 0.74, 0.78)],
				[ClutterProp.PropKind.UTENSIL, Vector3(9.2, 0.08, 2.2), Color(0.70, 0.74, 0.78)],
				[ClutterProp.PropKind.MARBLE, Vector3(-4.5, 0.16, -4.5), Color(0.55, 0.78, 0.92)],
				[ClutterProp.PropKind.MARBLE, Vector3(-4.1, 0.16, -4.2), Color(0.92, 0.82, 0.32)],
			]
		_:
			clutter_defs = [
				[ClutterProp.PropKind.CUP, Vector3(8.5, 0.22, -2.5), Color(0.85, 0.28, 0.22)],
				[ClutterProp.PropKind.CUP, Vector3(8.2, 0.22, 2.8), Color(0.24, 0.56, 0.84)],
				[ClutterProp.PropKind.MARBLE, Vector3(4.2, 0.16, -2.8), Color(0.25, 0.82, 0.55)],
				[ClutterProp.PropKind.MARBLE, Vector3(4.6, 0.16, -2.5), Color(0.95, 0.78, 0.22)],
				[ClutterProp.PropKind.MARBLE, Vector3(4.4, 0.16, -3.1), Color(0.78, 0.35, 0.88)],
				[ClutterProp.PropKind.UTENSIL, Vector3(1.2, 0.08, 3.6), Color(0.75, 0.78, 0.82)],
				[ClutterProp.PropKind.UTENSIL, Vector3(-5.2, 0.08, 2.4), Color(0.75, 0.78, 0.82)],
				[ClutterProp.PropKind.CUP, Vector3(-8.8, 0.22, -4.5), Color(0.92, 0.62, 0.20)],
				[ClutterProp.PropKind.MARBLE, Vector3(-3.0, 0.16, -6.5), Color(0.30, 0.75, 0.92)],
				[ClutterProp.PropKind.CUP, Vector3(10.5, 0.22, 6.2), Color(0.85, 0.28, 0.22)],
				[ClutterProp.PropKind.UTENSIL, Vector3(9.4, 0.08, -6.4), Color(0.75, 0.78, 0.82)],
				[ClutterProp.PropKind.MARBLE, Vector3(-9.5, 0.16, 7.4), Color(0.95, 0.78, 0.22)],
			]

	for item in clutter_defs:
		var prop := ClutterProp.new()
		prop.setup(item[0], item[1], item[2])
		prop.clutter_bumped.connect(_on_clutter_bumped)
		_clutter_root.add_child(prop)


func _on_clutter_bumped(world_pos: Vector3, radius: float) -> void:
	clutter_sound_ping.emit(world_pos, radius)


func _setup_navigation() -> void:
	cat_nav_map = get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(cat_nav_map, 0.16)
	NavigationServer3D.map_set_cell_height(cat_nav_map, 0.10)

	_cat_nav_region = NavigationRegion3D.new()
	_cat_nav_region.name = "CatNavRegion"
	var cat_mesh := NavigationMesh.new()
	cat_mesh.cell_size = 0.16
	cat_mesh.cell_height = 0.10
	cat_mesh.agent_radius = 0.58
	cat_mesh.agent_height = 1.15
	cat_mesh.agent_max_climb = 0.15
	cat_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	cat_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	cat_mesh.geometry_source_group_name = &"kitchen_nav_geo"
	cat_mesh.geometry_collision_mask = 1
	_cat_nav_region.navigation_mesh = cat_mesh
	add_child(_cat_nav_region)
	_cat_nav_region.bake_navigation_mesh(false)

	rat_nav_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_up(rat_nav_map, Vector3.UP)
	NavigationServer3D.map_set_cell_size(rat_nav_map, 0.10)
	NavigationServer3D.map_set_cell_height(rat_nav_map, 0.08)
	NavigationServer3D.map_set_active(rat_nav_map, true)

	_rat_nav_region = NavigationRegion3D.new()
	_rat_nav_region.name = "RatNavRegion"
	_rat_nav_region.set_navigation_map(rat_nav_map)
	var rat_mesh := NavigationMesh.new()
	rat_mesh.cell_size = 0.10
	rat_mesh.cell_height = 0.08
	rat_mesh.agent_radius = 0.20
	rat_mesh.agent_height = 0.28
	rat_mesh.agent_max_climb = 0.15
	rat_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	rat_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	rat_mesh.geometry_source_group_name = &"kitchen_nav_geo"
	rat_mesh.geometry_collision_mask = 1
	_rat_nav_region.navigation_mesh = rat_mesh
	add_child(_rat_nav_region)
	_rat_nav_region.bake_navigation_mesh(false)


func _setup_nav_links() -> void:
	match map_id:
		"study":
			_add_nav_link(cat_nav_map, Vector3(2.0, 0.0, 2.2), Vector3(2.0, 4.26, 0.2), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(2.0, 0.0, 7.6), Vector3(2.0, 1.84, 5.8), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(2.5, 1.84, 5.8), Vector3(7.4, 1.85, 5.8), "jump", true)
			_add_nav_link(rat_nav_map, Vector3(5.0, 0.0, 11.1), Vector3(5.0, 3.80, 10.9), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(2.0, 0.0, 1.85), Vector3(2.0, 4.26, 0.6), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-2.9, 0.0, -4.0), Vector3(-4.2, 4.62, -4.0), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-8.9, 0.0, -3.2), Vector3(-10.2, 4.62, -3.2), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(2.0, 0.0, -3.8), Vector3(2.0, 0.65, -4.6), "jump", true)
			_add_nav_link(rat_nav_map, Vector3(2.0, 0.65, -4.6), Vector3(3.2, 1.35, -5.6), "jump", true)
		"garage":
			_add_nav_link(cat_nav_map, Vector3(-6.2, 0.0, 0.2), Vector3(-6.2, 2.07, -2.0), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(-4.2, 2.07, -2.0), Vector3(1.6, 2.17, -2.0), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(1.2, 2.80, -7.8), Vector3(1.2, 4.56, -7.8), "jump", true)
			_add_nav_link(rat_nav_map, Vector3(1.2, 0.0, -6.0), Vector3(1.2, 2.80, -7.4), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(1.2, 2.80, -6.6), Vector3(1.2, 4.56, -7.4), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-13.1, 0.0, 1.8), Vector3(-12.5, 3.44, 1.8), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-8.0, 0.0, 9.8), Vector3(-9.5, 4.02, 9.8), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-3.2, 0.0, -2.0), Vector3(-4.5, 2.07, -2.0), "climb", true)
		"garden":
			_add_nav_link(cat_nav_map, Vector3(6.2, 0.70, 6.2), Vector3(6.2, 3.18, 6.2), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(-5.0, 2.57, -5.6), Vector3(1.6, 2.57, -5.6), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(-6.4, 2.57, -5.6), Vector3(-7.6, 4.49, -5.6), "jump", true)
			_add_nav_link(rat_nav_map, Vector3(-13.1, 0.0, 4.2), Vector3(-12.8, 3.60, 4.2), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-7.6, 0.0, -3.4), Vector3(-7.6, 4.49, -4.6), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(6.2, 0.0, 3.2), Vector3(6.2, 3.18, 5.2), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(11.4, 0.0, -8.2), Vector3(9.8, 2.62, -8.2), "climb", true)
		"rooftop":
			_add_nav_link(cat_nav_map, Vector3(-3.2, 2.62, 7.2), Vector3(-3.2, 4.51, 3.2), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(-1.5, 2.42, -7.2), Vector3(4.2, 2.42, -7.2), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(4.2, 2.42, -7.2), Vector3(8.5, 3.62, -8.2), "jump", true)
			_add_nav_link(rat_nav_map, Vector3(-7.4, 0.0, -7.6), Vector3(-9.0, 2.85, -7.6), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(6.8, 0.0, -8.2), Vector3(8.2, 3.62, -8.2), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(7.4, 0.0, 3.6), Vector3(7.4, 3.21, 5.2), "climb", true)
		_:
			_add_nav_link(cat_nav_map, Vector3(1.5, 0.0, 0.0), Vector3(0.2, 2.65, 0.0), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(-1.5, 0.0, -7.8), Vector3(-1.5, 2.76, -10.2), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(0.4, 2.65, 0.0), Vector3(6.2, 2.55, 0.0), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(-1.5, 2.65, 0.0), Vector3(-1.5, 4.25, 0.0), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(10.2, 0.0, 9.6), Vector3(12.2, 2.35, 10.2), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(12.2, 2.35, 10.2), Vector3(12.8, 3.72, 5.5), "jump", true)

			_add_nav_link(rat_nav_map, Vector3(-13.1, 0.0, -9.8), Vector3(-12.9, 4.40, -9.8), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-1.5, 0.0, 1.85), Vector3(-1.5, 2.65, 0.9), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-1.5, 2.65, 1.3), Vector3(-1.5, 4.25, 0.4), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-3.3, 0.0, 10.6), Vector3(-4.5, 4.62, 10.6), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(1.3, 0.0, 4.5), Vector3(2.4, 2.37, 5.6), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(10.6, 0.0, -9.9), Vector3(12.1, 5.12, -9.9), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-5.8, 0.0, -2.5), Vector3(-5.0, 0.70, -2.5), "jump", true)
			_add_nav_link(rat_nav_map, Vector3(-5.0, 0.70, -2.5), Vector3(-4.8, 1.40, -0.6), "jump", true)


func _add_nav_link(nav_map: RID, start_pt: Vector3, end_pt: Vector3, link_type: String, bidir: bool) -> void:
	var link := NavigationLink3D.new()
	link.set_navigation_map(nav_map)
	link.start_position = start_pt
	link.end_position = end_pt
	link.bidirectional = bidir
	link.set_meta(&"link_type", link_type)
	add_child(link)
