class_name KitchenBuilder
extends Node3D

signal clutter_sound_ping(world_pos: Vector3, radius: float)

var exit_vent: ExitVent
var rat_spawn_points: Array[Vector3] = []
var cat_spawn_point: Vector3 = Vector3(2.2, 0.05, -0.8)
var cat_patrol_points: Array[Vector3] = []
var rat_cover_points: Array[Vector3] = []

var cat_nav_map: RID
var rat_nav_map: RID

var _nav_geo_root: Node3D
var _clutter_root: Node3D
var _cat_nav_region: NavigationRegion3D
var _rat_nav_region: NavigationRegion3D

var _mat_wall: StandardMaterial3D
var _mat_cabinet: StandardMaterial3D
var _mat_countertop: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_dark_wood: StandardMaterial3D
var _mat_metal: StandardMaterial3D
var _mat_fridge: StandardMaterial3D
var _mat_plastic_red: StandardMaterial3D
var _mat_plastic_blue: StandardMaterial3D


func _ready() -> void:
	_init_materials()
	_build_environment_and_lights()

	_nav_geo_root = Node3D.new()
	_nav_geo_root.name = "NavGeometry"
	_nav_geo_root.add_to_group(&"kitchen_nav_geo")
	add_child(_nav_geo_root)

	_clutter_root = Node3D.new()
	_clutter_root.name = "ClutterRoot"
	add_child(_clutter_root)

	_build_room_shell()
	_build_furniture()
	_build_exit_vent()
	_define_waypoints()
	_spawn_clutter()
	_setup_navigation()


func _exit_tree() -> void:
	if rat_nav_map.is_valid():
		NavigationServer3D.free_rid(rat_nav_map)
		rat_nav_map = RID()


func reset_round_props() -> void:
	if exit_vent:
		exit_vent.reset_vent()
	for child in _clutter_root.get_children():
		child.queue_free()
	_spawn_clutter()


func get_random_rat_spawn() -> Vector3:
	if rat_spawn_points.is_empty():
		return Vector3(-12.6, 0.05, 6.2)
	return rat_spawn_points[randi() % rat_spawn_points.size()]


func _init_materials() -> void:
	_mat_wall = _make_mat(Color(0.90, 0.85, 0.77), 0.85)
	_mat_cabinet = _make_mat(Color(0.32, 0.45, 0.52), 0.65)
	_mat_countertop = _make_mat(Color(0.84, 0.82, 0.78), 0.35)
	_mat_wood = _make_mat(Color(0.64, 0.44, 0.25), 0.60)
	_mat_dark_wood = _make_mat(Color(0.36, 0.24, 0.14), 0.65)
	_mat_metal = _make_mat(Color(0.62, 0.65, 0.69), 0.28, 0.55)
	_mat_fridge = _make_mat(Color(0.82, 0.86, 0.90), 0.30, 0.30)
	_mat_plastic_red = _make_mat(Color(0.85, 0.28, 0.22), 0.45)
	_mat_plastic_blue = _make_mat(Color(0.24, 0.56, 0.84), 0.45)


func _make_mat(color: Color, roughness: float = 0.6, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _build_environment_and_lights() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.76, 0.80)
	env.ambient_light_energy = 0.72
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
		light.light_color = Color(1.0, 0.96, 0.88)
		light.light_energy = 2.6
		light.omni_range = 18.0
		light.omni_attenuation = 1.15
		light.shadow_enabled = (i % 2 == 0)
		add_child(light)


func _build_room_shell() -> void:
	# Checkerboard floor texture (1m x 1m tiles)
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	var c1 := Color(0.88, 0.85, 0.79)
	var c2 := Color(0.74, 0.78, 0.76)
	img.set_pixel(0, 0, c1)
	img.set_pixel(1, 1, c1)
	img.set_pixel(1, 0, c2)
	img.set_pixel(0, 1, c2)
	var tex := ImageTexture.create_from_image(img)

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = tex
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	floor_mat.uv1_triplanar = true
	floor_mat.uv1_scale = Vector3(0.5, 0.5, 0.5)
	floor_mat.roughness = 0.55

	# Floor (28m x 24m playable interior)
	_add_static_box("Floor", Vector3(28.4, 0.4, 24.4), Vector3(0.0, -0.2, 0.0), floor_mat)

	# Enclosing walls (interior faces at x = +-14, z = +-12)
	_add_static_box("WallNorth", Vector3(29.2, 7.0, 0.6), Vector3(0.0, 3.5, -12.3), _mat_wall)
	_add_static_box("WallSouth", Vector3(29.2, 7.0, 0.6), Vector3(0.0, 3.5, 12.3), _mat_wall)
	_add_static_box("WallWest", Vector3(0.6, 7.0, 24.0), Vector3(-14.3, 3.5, 0.0), _mat_wall)
	_add_static_box("WallEast", Vector3(0.6, 7.0, 24.0), Vector3(14.3, 3.5, 0.0), _mat_wall)

	# Ceiling (no shadow casting so interior lights work cleanly)
	var ceiling := _add_static_box("Ceiling", Vector3(29.2, 0.4, 24.6), Vector3(0.0, 7.2, 0.0), _mat_wall)
	for child in ceiling.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_furniture() -> void:
	# 1. West Countertop & Sink Run (under-cabinet 0.42m rat crawl tunnel along West wall)
	_add_raised_block("WestCounter", Vector3(2.4, 2.2, 17.0), Vector3(-12.6, 0.42, 0.0), 0.42, _mat_cabinet, _mat_dark_wood,
		[Vector2(-0.95, -8.2), Vector2(0.95, -8.2), Vector2(-0.95, -3.2), Vector2(0.95, -3.2),
		 Vector2(-0.95, 3.2), Vector2(0.95, 3.2), Vector2(-0.95, 8.2), Vector2(0.95, 8.2)], Vector2(0.32, 0.32))
	_add_static_box("WestCounterTop", Vector3(2.55, 0.14, 17.2), Vector3(-12.55, 2.69, 0.0), _mat_countertop)
	# Sink basin & faucet props (visual detail above counter)
	_add_static_box("SinkBasin", Vector3(1.2, 0.16, 2.2), Vector3(-12.55, 2.74, 0.0), _mat_metal)
	_add_static_cyl("FaucetStem", 0.08, 0.08, 0.65, Vector3(-13.25, 3.05, 0.0), _mat_metal)

	# 2. North Countertop & Stove (under-cabinet 0.42m rat crawl tunnel along North wall)
	_add_raised_block("NorthCounter", Vector3(16.0, 2.2, 2.4), Vector3(-1.5, 0.42, -10.6), 0.42, _mat_cabinet, _mat_dark_wood,
		[Vector2(-7.7, -0.95), Vector2(-7.7, 0.95), Vector2(-2.6, -0.95), Vector2(-2.6, 0.95),
		 Vector2(2.6, -0.95), Vector2(2.6, 0.95), Vector2(7.7, -0.95), Vector2(7.7, 0.95)], Vector2(0.32, 0.32))
	_add_static_box("NorthCounterTop", Vector3(16.2, 0.14, 2.55), Vector3(-1.5, 2.69, -10.55), _mat_countertop)
	# Stove burners + range hood
	for bx in [-2.3, -0.9]:
		for bz in [-11.0, -10.1]:
			_add_static_cyl("Burner", 0.34, 0.34, 0.08, Vector3(bx, 2.78, bz), _mat_dark_wood)
	_add_static_box("RangeHood", Vector3(3.2, 0.65, 2.0), Vector3(-1.6, 5.2, -10.8), _mat_metal)

	# 3. Giant Refrigerator (NE corner with 0.80m behind-fridge rat gap & 0.42m under-fridge gap)
	_add_raised_block("Fridge", Vector3(2.2, 4.7, 2.2), Vector3(12.1, 0.42, -9.9), 0.42, _mat_fridge, _mat_metal,
		[Vector2(-0.85, -0.85), Vector2(0.85, -0.85), Vector2(-0.85, 0.85), Vector2(0.85, 0.85)], Vector2(0.28, 0.28))
	# Fridge handle
	_add_static_box("FridgeHandle", Vector3(0.14, 1.4, 0.14), Vector3(11.3, 3.1, -8.72), _mat_metal)

	# 4. Center Kitchen Island (solid LOS blocker with 0.42m cross-tunnels underneath)
	_add_raised_block("CenterIsland", Vector3(4.4, 2.05, 2.8), Vector3(-1.5, 0.42, 0.0), 0.42, _mat_wood, _mat_dark_wood,
		[Vector2(-1.75, -1.0), Vector2(1.75, -1.0), Vector2(-1.75, 1.0), Vector2(1.75, 1.0)], Vector2(0.62, 0.62))
	_add_static_box("IslandTop", Vector3(4.7, 0.18, 3.1), Vector3(-1.5, 2.56, 0.0), _mat_countertop)
	# Island props: fruit bowl + cutting board
	_add_static_box("CuttingBoard", Vector3(1.1, 0.08, 0.8), Vector3(-2.4, 2.69, 0.2), _mat_wood)
	_add_static_cyl("FruitBowl", 0.48, 0.34, 0.26, Vector3(-0.6, 2.78, -0.2), _mat_plastic_red)

	# 5. Dining Table (Cat CAN go under) & 4 Dining Chairs (0.42m under-chair rat-only pockets)
	_add_raised_block("DiningTable", Vector3(4.0, 0.22, 2.4), Vector3(3.8, 2.15, 6.2), 2.15, _mat_wood, _mat_dark_wood,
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
		_build_dining_chair("Chair_%d" % idx, cp, back_z_sign)

	# 6. South Pantry Shelf (under-shelf 0.42m safe pocket)
	_add_raised_block("SouthPantry", Vector3(4.6, 4.2, 1.8), Vector3(-6.0, 0.42, 10.6), 0.42, _mat_dark_wood, _mat_dark_wood,
		[Vector2(-2.0, -0.68), Vector2(2.0, -0.68), Vector2(-2.0, 0.68), Vector2(2.0, 0.68)], Vector2(0.28, 0.28))

	# 7. SE Trash Bin (narrow 0.88m gap behind bin to South/East walls)
	_add_static_cyl("TrashBin", 0.92, 0.84, 2.15, Vector3(12.2, 1.075, 10.2), _mat_metal)
	_add_static_cyl("TrashLid", 0.98, 0.96, 0.22, Vector3(12.2, 2.24, 10.2), _mat_dark_wood)

	# 8. Mid-Room Step-Stool Cover (low 0.42m rat crawl tunnel on the North-East approach)
	_add_raised_block("StepStool", Vector3(2.0, 0.85, 1.5), Vector3(6.2, 0.42, -5.0), 0.42, _mat_wood, _mat_dark_wood,
		[Vector2(-0.82, -0.58), Vector2(0.82, -0.58), Vector2(-0.82, 0.58), Vector2(0.82, 0.58)], Vector2(0.22, 0.22))


func _build_dining_chair(chair_name: String, base_pos: Vector3, back_z_sign: float) -> void:
	_add_raised_block(chair_name, Vector3(1.0, 0.14, 1.0), Vector3(base_pos.x, 0.42, base_pos.z), 0.42, _mat_wood, _mat_dark_wood,
		[Vector2(-0.42, -0.42), Vector2(0.42, -0.42), Vector2(-0.42, 0.42), Vector2(0.42, 0.42)], Vector2(0.12, 0.12))
	_add_static_box(chair_name + "_Back", Vector3(1.0, 1.1, 0.14),
		Vector3(base_pos.x, 1.11, base_pos.z + back_z_sign * 0.43), _mat_wood)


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
	# Cat uses default world 3D navigation map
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

	# Rat uses a dedicated navigation map that fits under 0.42m furniture gaps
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
