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
	_define_waypoints()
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
	if exit_vent:
		exit_vent.reset_vent()
	for child in _clutter_root.get_children():
		_clutter_root.remove_child(child)
		child.queue_free()
	_spawn_clutter()


func get_random_rat_spawn(exclude_idx: int = -1) -> Vector3:
	if rat_spawn_points.is_empty():
		return Vector3(-12.6, 0.05, 6.2)
	if rat_spawn_points.size() == 1 or exclude_idx < 0:
		return rat_spawn_points[randi() % rat_spawn_points.size()]
	var idx := randi() % rat_spawn_points.size()
	if idx == exclude_idx:
		idx = (idx + 1) % rat_spawn_points.size()
	return rat_spawn_points[idx]


func get_rat_spawn_pair() -> Array[Vector3]:
	if rat_spawn_points.size() < 2:
		return [Vector3(-12.6, 0.05, 6.2), Vector3(-12.6, 0.05, -6.2)]
	var i1 := randi() % rat_spawn_points.size()
	var i2 := (i1 + 1 + (randi() % (rat_spawn_points.size() - 1))) % rat_spawn_points.size()
	return [rat_spawn_points[i1], rat_spawn_points[i2]]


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


func _build_kitchen_map() -> void:
	_build_indoor_env(Color(0.16, 0.18, 0.22), Color(0.75, 0.76, 0.80), Color(1.0, 0.96, 0.88), 2.6)
	var floor_mat := _make_checker_floor(Color(0.88, 0.85, 0.79), Color(0.74, 0.78, 0.76), 0.5, 0.55)
	var wall_mat := _make_mat(Color(0.90, 0.85, 0.77), 0.85)
	_build_indoor_shell(floor_mat, wall_mat)

	var cabinet_mat := _make_mat(Color(0.32, 0.45, 0.52), 0.65)
	var counter_mat := _make_mat(Color(0.84, 0.82, 0.78), 0.35)
	var wood_mat := _make_mat(Color(0.64, 0.44, 0.25), 0.60)
	var dark_wood := _make_mat(Color(0.36, 0.24, 0.14), 0.65)
	var metal_mat := _make_mat(Color(0.62, 0.65, 0.69), 0.28, 0.55)
	var fridge_mat := _make_mat(Color(0.82, 0.86, 0.90), 0.30, 0.30)
	var red_mat := _make_mat(Color(0.85, 0.28, 0.22), 0.45)

	_build_layout_skeleton(cabinet_mat, counter_mat, wood_mat, dark_wood, metal_mat, fridge_mat,
		_make_mat(Color(0.76, 0.58, 0.36), 0.58),
		_make_mat(Color(0.50, 0.36, 0.24), 0.62),
		_make_mat(Color(0.84, 0.72, 0.46), 0.85),
		_make_mat(Color(0.78, 0.32, 0.28), 0.82),
		Color(0.95, 0.84, 0.22), Color(0.75, 0.78, 0.84))

	# Kitchen props
	_add_static_box("SinkBasin", Vector3(1.2, 0.16, 2.2), Vector3(-12.55, 2.74, 0.0), metal_mat)
	_add_static_cyl("FaucetStem", 0.08, 0.08, 0.65, Vector3(-13.25, 3.05, 0.0), metal_mat)
	for bx in [-2.3, -0.9]:
		for bz in [-11.0, -10.1]:
			_add_static_cyl("Burner", 0.34, 0.34, 0.08, Vector3(bx, 2.78, bz), dark_wood)
	_add_static_box("RangeHood", Vector3(3.2, 0.65, 2.0), Vector3(-1.6, 5.2, -10.8), metal_mat)
	_add_static_box("FridgeHandle", Vector3(0.14, 1.4, 0.14), Vector3(11.3, 3.1, -8.72), metal_mat)
	_add_static_box("CuttingBoard", Vector3(1.1, 0.08, 0.8), Vector3(-2.4, 2.69, 0.2), wood_mat)
	_add_static_cyl("FruitBowl", 0.48, 0.34, 0.26, Vector3(-0.6, 2.78, -0.2), red_mat)


func _build_study_map() -> void:
	_build_indoor_env(Color(0.14, 0.11, 0.10), Color(0.72, 0.64, 0.56), Color(1.0, 0.88, 0.68), 2.5)
	var floor_mat := _make_checker_floor(Color(0.46, 0.31, 0.20), Color(0.39, 0.26, 0.16), 0.35, 0.62)
	var wall_mat := _make_mat(Color(0.76, 0.70, 0.60), 0.88)
	_build_indoor_shell(floor_mat, wall_mat)

	var shelf_wood := _make_mat(Color(0.38, 0.22, 0.14), 0.62)
	var desk_top := _make_mat(Color(0.24, 0.42, 0.28), 0.55) # Green leather desk blotter
	var oak_mat := _make_mat(Color(0.58, 0.38, 0.22), 0.58)
	var dark_oak := _make_mat(Color(0.28, 0.16, 0.10), 0.66)
	var brass_mat := _make_mat(Color(0.76, 0.62, 0.26), 0.25, 0.65)
	var fireplace_mat := _make_mat(Color(0.54, 0.32, 0.26), 0.80)
	var velvet_mat := _make_mat(Color(0.58, 0.14, 0.22), 0.82)
	var gold_mat := _make_mat(Color(0.86, 0.72, 0.34), 0.45)

	_build_layout_skeleton(shelf_wood, desk_top, oak_mat, dark_oak, brass_mat, fireplace_mat,
		oak_mat, shelf_wood, gold_mat, velvet_mat,
		Color(0.72, 0.20, 0.28), Color(0.86, 0.74, 0.32))

	# Study props: decorative carpet rug (non-colliding thin box), globe, lamp, book stacks
	_add_visual_box("StudyRug", Vector3(8.5, 0.02, 6.2), Vector3(-1.2, 0.01, 0.0), velvet_mat)
	_add_static_cyl("DeskLampBase", 0.36, 0.42, 0.16, Vector3(-2.8, 2.73, -0.5), brass_mat)
	_add_static_cyl("DeskLampStem", 0.06, 0.06, 0.75, Vector3(-2.8, 3.12, -0.5), brass_mat)
	_add_static_box("BookStackTop", Vector3(1.1, 0.45, 0.8), Vector3(-0.3, 2.86, 0.4), _make_mat(Color(0.25, 0.40, 0.68), 0.65))
	_add_static_box("MantelTrim", Vector3(2.4, 0.35, 2.4), Vector3(12.1, 5.25, -9.9), dark_oak)


func _build_garage_map() -> void:
	_build_indoor_env(Color(0.14, 0.16, 0.19), Color(0.68, 0.74, 0.82), Color(0.92, 0.96, 1.0), 2.8)
	var floor_mat := _make_checker_floor(Color(0.45, 0.48, 0.52), Color(0.41, 0.44, 0.48), 0.5, 0.78)
	var wall_mat := _make_mat(Color(0.64, 0.68, 0.72), 0.80)
	_build_indoor_shell(floor_mat, wall_mat)

	var steel_blue := _make_mat(Color(0.22, 0.34, 0.48), 0.45, 0.45)
	var metal_top := _make_mat(Color(0.58, 0.62, 0.66), 0.32, 0.60)
	var car_red := _make_mat(Color(0.78, 0.20, 0.18), 0.28, 0.40)
	var tire_black := _make_mat(Color(0.16, 0.17, 0.19), 0.88)
	var yellow_mat := _make_mat(Color(0.92, 0.74, 0.18), 0.48)
	var ply_mat := _make_mat(Color(0.68, 0.54, 0.36), 0.72)

	_build_layout_skeleton(steel_blue, metal_top, car_red, tire_black, metal_top, yellow_mat,
		ply_mat, steel_blue, yellow_mat, steel_blue,
		Color(0.18, 0.18, 0.20), Color(0.92, 0.45, 0.16))

	# Garage Car Cabin on top of Center Chassis & Tire wheels
	_add_static_box("CarCabin", Vector3(2.4, 0.92, 2.4), Vector3(-1.6, 3.08, 0.0), car_red)
	_add_static_box("CarWindshield", Vector3(2.46, 0.56, 2.0), Vector3(-1.6, 3.10, 0.0), _make_mat(Color(0.24, 0.36, 0.46), 0.15, 0.3))
	_add_visual_box("CautionLine", Vector3(1.2, 0.02, 18.0), Vector3(10.5, 0.01, 0.0), yellow_mat)


func _build_garden_map() -> void:
	_build_outdoor_env(Color(0.50, 0.78, 0.96), Color(0.78, 0.88, 0.98), Color(1.0, 0.96, 0.84), 1.35, Color(0.82, 0.88, 0.96))
	var floor_mat := _make_checker_floor(Color(0.32, 0.60, 0.28), Color(0.28, 0.54, 0.24), 0.4, 0.88)
	var fence_mat := _make_mat(Color(0.58, 0.40, 0.24), 0.78)
	_build_outdoor_shell(floor_mat, fence_mat, 4.4)

	var planter_mat := _make_mat(Color(0.62, 0.34, 0.22), 0.82)
	var hedge_mat := _make_mat(Color(0.22, 0.48, 0.20), 0.85)
	var bark_mat := _make_mat(Color(0.42, 0.28, 0.18), 0.84)
	var dark_bark := _make_mat(Color(0.28, 0.18, 0.12), 0.88)
	var stone_mat := _make_mat(Color(0.68, 0.68, 0.66), 0.78)
	var shed_mat := _make_mat(Color(0.46, 0.62, 0.42), 0.72)
	var vine_mat := _make_mat(Color(0.26, 0.62, 0.26), 0.75)

	_build_layout_skeleton(planter_mat, hedge_mat, bark_mat, dark_bark, stone_mat, shed_mat,
		fence_mat, bark_mat, _make_mat(Color(0.82, 0.74, 0.52), 0.85), vine_mat,
		Color(0.88, 0.24, 0.22), Color(0.76, 0.48, 0.24))

	# Garden stepping stones & flowerpots
	for sx in [-4.5, 0.5, 5.5, 9.5]:
		_add_visual_box("SteppingStone", Vector3(1.4, 0.03, 1.2), Vector3(sx, 0.015, 2.2), stone_mat)
	_add_static_cyl("FlowerPotTop", 0.55, 0.40, 0.55, Vector3(-2.4, 2.92, 0.0), planter_mat)
	_add_static_cyl("BushFoliage", 0.75, 0.55, 0.65, Vector3(-2.4, 3.40, 0.0), hedge_mat)


func _build_rooftop_map() -> void:
	_build_outdoor_env(Color(0.08, 0.11, 0.20), Color(0.32, 0.38, 0.56), Color(0.72, 0.82, 1.0), 1.10, Color(0.42, 0.48, 0.68))
	var floor_mat := _make_checker_floor(Color(0.30, 0.33, 0.38), Color(0.25, 0.28, 0.33), 0.5, 0.72)
	var parapet_mat := _make_mat(Color(0.44, 0.46, 0.50), 0.78)
	_build_outdoor_shell(floor_mat, parapet_mat, 3.2)

	var hvac_mat := _make_mat(Color(0.56, 0.60, 0.65), 0.38, 0.48)
	var deck_mat := _make_mat(Color(0.48, 0.34, 0.22), 0.65)
	var steel_dark := _make_mat(Color(0.24, 0.26, 0.30), 0.45, 0.55)
	var tank_mat := _make_mat(Color(0.34, 0.52, 0.66), 0.42, 0.35)
	var awning_mat := _make_mat(Color(0.84, 0.42, 0.18), 0.68)

	_build_layout_skeleton(hvac_mat, steel_dark, deck_mat, steel_dark, hvac_mat, tank_mat,
		deck_mat, steel_dark, _make_mat(Color(0.80, 0.76, 0.66), 0.75), awning_mat,
		Color(0.24, 0.72, 0.86), Color(0.92, 0.56, 0.22))

	# Rooftop AC fan cylinder + distant city skyline silhouettes outside fence
	_add_static_cyl("ACFanShroud", 0.85, 0.85, 0.32, Vector3(-1.5, 2.80, 0.0), steel_dark)
	var skyline_mat := _make_mat(Color(0.11, 0.14, 0.22), 0.9)
	var towers := [
		[Vector3(-24, 6, -18), Vector3(8, 22, 8)],
		[Vector3(24, 8, -20), Vector3(9, 28, 9)],
		[Vector3(-25, 5, 16), Vector3(7, 18, 10)],
		[Vector3(25, 7, 18), Vector3(10, 24, 8)],
		[Vector3(0, 6, -24), Vector3(12, 20, 7)],
	]
	for t in towers:
		_add_visual_box("SkylineTower", t[1], t[0], skyline_mat)


func _build_layout_skeleton(
	side_body_mat: Material,
	top_mat: Material,
	center_mat: Material,
	leg_mat: Material,
	metal_mat: Material,
	corner_tower_mat: Material,
	ramp_mat: Material,
	shelf_mat: Material,
	rope_mat: Material,
	curtain_mat: Material,
	sponge_color: Color,
	high_pad_color: Color
) -> void:
	# 1. West Run (0.42m rat crawl pocket underneath)
	_add_raised_block("WestRun", Vector3(2.4, 2.2, 17.0), Vector3(-12.6, 0.42, 0.0), 0.42, side_body_mat, leg_mat,
		[Vector2(-0.95, -8.2), Vector2(0.95, -8.2), Vector2(-0.95, -3.2), Vector2(0.95, -3.2),
		 Vector2(-0.95, 3.2), Vector2(0.95, 3.2), Vector2(-0.95, 8.2), Vector2(0.95, 8.2)], Vector2(0.32, 0.32))
	_add_static_box("WestRunTop", Vector3(2.55, 0.14, 17.2), Vector3(-12.55, 2.69, 0.0), top_mat)

	# 2. North Run (0.42m rat crawl pocket underneath)
	_add_raised_block("NorthRun", Vector3(16.0, 2.2, 2.4), Vector3(-1.5, 0.42, -10.6), 0.42, side_body_mat, leg_mat,
		[Vector2(-7.7, -0.95), Vector2(-7.7, 0.95), Vector2(-2.6, -0.95), Vector2(-2.6, 0.95),
		 Vector2(2.6, -0.95), Vector2(2.6, 0.95), Vector2(7.7, -0.95), Vector2(7.7, 0.95)], Vector2(0.32, 0.32))
	_add_static_box("NorthRunTop", Vector3(16.2, 0.14, 2.55), Vector3(-1.5, 2.69, -10.55), top_mat)

	# 3. NE Corner Tower (0.80m behind gap & 0.42m underneath)
	_add_raised_block("CornerTower", Vector3(2.2, 4.7, 2.2), Vector3(12.1, 0.42, -9.9), 0.42, corner_tower_mat, metal_mat,
		[Vector2(-0.85, -0.85), Vector2(0.85, -0.85), Vector2(-0.85, 0.85), Vector2(0.85, 0.85)], Vector2(0.28, 0.28))

	# 4. Center Landmark (0.42m cross-tunnels underneath)
	_add_raised_block("CenterBlock", Vector3(4.4, 2.05, 2.8), Vector3(-1.5, 0.42, 0.0), 0.42, center_mat, leg_mat,
		[Vector2(-1.75, -1.0), Vector2(1.75, -1.0), Vector2(-1.75, 1.0), Vector2(1.75, 1.0)], Vector2(0.62, 0.62))
	_add_static_box("CenterTop", Vector3(4.7, 0.18, 3.1), Vector3(-1.5, 2.56, 0.0), top_mat)

	# 5. Dining / Elevated Table (Cat can go under) & 4 Seats (0.42m under-seat pockets)
	_add_raised_block("ElevatedTable", Vector3(4.0, 0.22, 2.4), Vector3(3.8, 2.15, 6.2), 2.15, center_mat, leg_mat,
		[Vector2(-1.75, -0.95), Vector2(1.75, -0.95), Vector2(-1.75, 0.95), Vector2(1.75, 0.95)], Vector2(0.22, 0.22))
	var chair_positions := [
		Vector3(2.6, 0.0, 4.6),
		Vector3(5.0, 0.0, 4.6),
		Vector3(2.6, 0.0, 7.8),
		Vector3(5.0, 0.0, 7.8),
	]
	for idx in chair_positions.size():
		var cp: Vector3 = chair_positions[idx]
		var back_z_sign := -1.0 if cp.z < 6.2 else 1.0
		_add_raised_block("Seat_%d" % idx, Vector3(1.0, 0.14, 1.0), Vector3(cp.x, 0.42, cp.z), 0.42, center_mat, leg_mat,
			[Vector2(-0.42, -0.42), Vector2(0.42, -0.42), Vector2(-0.42, 0.42), Vector2(0.42, 0.42)], Vector2(0.12, 0.12))
		_add_static_box("Seat_%d_Back" % idx, Vector3(1.0, 1.1, 0.14),
			Vector3(cp.x, 1.11, cp.z + back_z_sign * 0.43), center_mat)

	# 6. South Rack (0.42m crawl pocket)
	_add_raised_block("SouthRack", Vector3(4.6, 4.2, 1.8), Vector3(-6.0, 0.42, 10.6), 0.42, leg_mat, leg_mat,
		[Vector2(-2.0, -0.68), Vector2(2.0, -0.68), Vector2(-2.0, 0.68), Vector2(2.0, 0.68)], Vector2(0.28, 0.28))

	# 7. SE Corner Barrel/Bin (0.88m behind gap)
	_add_static_cyl("CornerDrum", 0.92, 0.84, 2.15, Vector3(12.2, 1.075, 10.2), metal_mat)
	_add_static_cyl("CornerDrumCap", 0.98, 0.96, 0.22, Vector3(12.2, 2.24, 10.2), leg_mat)

	# 8. NE Low Step-Cover (0.42m tunnel)
	_add_raised_block("LowCover", Vector3(2.0, 0.85, 1.5), Vector3(6.2, 0.42, -5.0), 0.42, center_mat, leg_mat,
		[Vector2(-0.82, -0.58), Vector2(0.82, -0.58), Vector2(-0.82, 0.58), Vector2(0.82, 0.58)], Vector2(0.22, 0.22))

	# --- Elevated Jumpable Platforms ---
	_add_static_box("StepCrateA", Vector3(1.3, 0.70, 1.3), Vector3(-5.0, 0.35, -2.5), center_mat)
	_add_static_box("StepCrateB", Vector3(1.3, 1.40, 1.3), Vector3(-4.8, 0.70, -0.6), leg_mat)
	_add_raised_block("EastRack", Vector3(2.2, 0.22, 2.2), Vector3(6.6, 2.33, 0.0), 2.33, shelf_mat, metal_mat,
		[Vector2(-0.88, -0.88), Vector2(0.88, -0.88), Vector2(-0.88, 0.88), Vector2(0.88, 0.88)], Vector2(0.20, 0.20))
	_add_static_box("HighCenterPlatform", Vector3(3.2, 0.20, 2.0), Vector3(-1.5, 4.15, 0.0), metal_mat)
	for rx in [-2.8, -0.2]:
		for rz in [-0.75, 0.75]:
			_add_static_cyl("HighCenterRod", 0.05, 0.05, 2.75, Vector3(rx, 5.62, rz), metal_mat)

	_add_static_box("WestUpperSill", Vector3(1.6, 0.24, 3.2), Vector3(-13.1, 4.28, -9.8), shelf_mat)
	_add_static_box("NorthUpperShelf", Vector3(3.6, 0.24, 1.9), Vector3(8.5, 3.98, -10.8), shelf_mat)
	_add_static_box("NorthHighShelf", Vector3(3.2, 0.24, 1.8), Vector3(-6.0, 4.48, -10.9), shelf_mat)
	_add_static_box("EastUpperShelf", Vector3(1.8, 0.24, 4.2), Vector3(13.0, 3.60, 4.5), shelf_mat)

	# --- Slanted Runnable Ramps ---
	_add_slanted_ramp("TableRamp", Vector3(10.6, 0.0, 6.2), Vector3(5.8, 2.37, 6.2), 1.45, 0.16, ramp_mat)
	_add_slanted_ramp("WestRamp", Vector3(-5.6, 0.0, 5.6), Vector3(-11.28, 2.76, 5.6), 1.45, 0.16, ramp_mat)
	_add_slanted_ramp("NorthShelfRamp", Vector3(4.5, 2.76, -10.6), Vector3(6.8, 4.10, -10.6), 1.40, 0.14, ramp_mat)

	# --- Climbable Platforms (Rat-only) ---
	_add_climbable_curtain("ClimbCurtain", Vector3(-13.65, 0.0, -9.8), 4.40, Vector3(1.0, 0.0, 0.0), curtain_mat, metal_mat)
	_add_climbable_rope("ClimbRope", Vector3(-1.5, 0.0, 1.62), 4.25, Vector3(0.0, 0.0, -1.0), rope_mat)
	_add_climbable_stand("ClimbSouthStand", Vector3(-3.58, 0.0, 10.6), 4.62, Vector3(-1.0, 0.0, 0.0), center_mat)
	_add_climbable_stand("ClimbTableStand", Vector3(1.62, 0.0, 4.82), 2.37, Vector3(1.0, 0.0, 1.0), curtain_mat)
	_add_climbable_stand("ClimbCornerStand", Vector3(10.86, 0.0, -9.9), 5.12, Vector3(1.0, 0.0, 0.0), metal_mat)

	# --- Creative Platforms (Bounce Pads & Seesaw Bridge) ---
	var low_pad := BouncePad.new()
	low_pad.name = "LowBouncePad"
	low_pad.position = Vector3(2.4, 0.0, -7.8)
	low_pad.setup(Vector3(1.45, 0.34, 1.45), 11.4, 10.4, sponge_color, "low_pad")
	low_pad.bounced.connect(_on_bounce_triggered)
	_platforms_root.add_child(low_pad)

	var high_pad := BouncePad.new()
	high_pad.name = "HighBouncePad"
	high_pad.position = Vector3(-6.0, 2.76, -10.3)
	high_pad.setup(Vector3(1.15, 0.42, 0.90), 9.6, 8.8, high_pad_color, "high_pad")
	high_pad.bounced.connect(_on_bounce_triggered)
	_platforms_root.add_child(high_pad)

	var seesaw := SeesawBridge.new()
	seesaw.name = "SeesawBridge"
	seesaw.position = Vector3(3.18, 2.60, 0.0)
	seesaw.setup(4.55, 1.35, Color(0.70, 0.74, 0.80))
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

	var light_positions := [
		Vector3(-6.5, 6.2, -5.0),
		Vector3(6.5, 6.2, -5.0),
		Vector3(-6.5, 6.2, 5.0),
		Vector3(6.5, 6.2, 5.0),
	]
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
	# Perimeter walls (open sky overhead, invisible high boundary top so Cat cannot jump out of map)
	_add_static_box("WallNorth", Vector3(29.2, wall_h, 0.6), Vector3(0.0, wall_h * 0.5, -12.3), fence_mat)
	_add_static_box("WallSouth", Vector3(29.2, wall_h, 0.6), Vector3(0.0, wall_h * 0.5, 12.3), fence_mat)
	_add_static_box("WallWest", Vector3(0.6, wall_h, 24.0), Vector3(-14.3, wall_h * 0.5, 0.0), fence_mat)
	_add_static_box("WallEast", Vector3(0.6, wall_h, 24.0), Vector3(14.3, wall_h * 0.5, 0.0), fence_mat)

	# Invisible upper containment barriers above fence/parapet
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

	var rod := MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.top_radius = 0.06
	rc.bottom_radius = 0.06
	rc.height = 2.6
	rod.mesh = rc
	rod.rotation.x = PI * 0.5
	rod.position = Vector3(0.0, height + 0.15, 0.0)
	rod.material_override = rod_mat
	root.add_child(rod)

	for i in 4:
		var pleat := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.10, height, 0.48)
		pleat.mesh = pb
		pleat.position = Vector3(0.06 if (i % 2 == 0) else 0.0, height * 0.5, -0.82 + float(i) * 0.55)
		pleat.material_override = cloth_mat
		root.add_child(pleat)

	var area := ClimbableSurface.new()
	area.position = Vector3(0.28, height * 0.5, 0.0)
	area.setup(Vector3(0.75, height + 0.35, 2.3), base_pos.y + height, exit_dir, "curtain")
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
	area.position = Vector3(0.0, height * 0.5, 0.12)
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
	exit_vent = ExitVent.new()
	exit_vent.name = "ExitVent"
	exit_vent.position = Vector3(13.92, 0.0, 0.0)
	add_child(exit_vent)


func _define_waypoints() -> void:
	cat_spawn_point = Vector3(2.4, 0.05, -0.8)

	rat_spawn_points.assign([
		Vector3(-12.6, 0.05, 6.2),
		Vector3(-12.6, 0.05, -6.2),
		Vector3(-6.8, 0.05, -10.6),
		Vector3(-6.0, 0.05, 10.6),
		Vector3(-12.6, 0.05, 0.0),
	])

	cat_patrol_points.assign([
		Vector3(9.0, 0.0, 0.0),
		Vector3(8.8, 0.0, -5.5),
		Vector3(8.8, 0.0, 5.5),
		Vector3(2.4, 0.0, -5.8),
		Vector3(0.0, 0.0, 6.2),
		Vector3(-6.5, 0.0, 5.2),
		Vector3(-6.5, 0.0, -5.2),
		Vector3(-9.5, 0.0, 0.0),
		Vector3(3.8, 2.37, 6.2),
		Vector3(-1.5, 2.65, 0.0),
		Vector3(-1.5, 2.76, -10.5),
	])

	rat_cover_points.assign([
		Vector3(-12.6, 0.0, -6.0),
		Vector3(-12.6, 0.0, 0.0),
		Vector3(-12.6, 0.0, 6.0),
		Vector3(-6.5, 0.0, -10.6),
		Vector3(-1.5, 0.0, -10.6),
		Vector3(3.5, 0.0, -10.6),
		Vector3(13.55, 0.0, -9.8),
		Vector3(-1.5, 0.0, 0.0),
		Vector3(-6.0, 0.0, 10.6),
		Vector3(6.2, 0.0, -5.0),
		Vector3(2.6, 0.0, 4.6),
		Vector3(5.0, 0.0, 7.8),
		Vector3(-1.5, 4.25, 0.0),
		Vector3(-6.0, 4.62, 10.6),
		Vector3(8.5, 4.10, -10.8),
		Vector3(12.1, 5.12, -9.9),
	])


func _spawn_clutter() -> void:
	var clutter_defs := [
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
