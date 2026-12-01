class_name KitchenBuilder
extends Node3D

signal clutter_sound_ping(world_pos: Vector3, radius: float)
signal platform_sound_ping(world_pos: Vector3, radius: float, kind: String)

var exit_vent: ExitVent
var rat_spawn_points: Array[Vector3] = []
var cat_spawn_point: Vector3 = Vector3(2.2, 0.05, -0.8)
var cat_patrol_points: Array[Vector3] = []
var rat_cover_points: Array[Vector3] = []

var cat_nav_map: RID
var rat_nav_map: RID

var _nav_geo_root: Node3D
var _clutter_root: Node3D
var _platforms_root: Node3D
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

	_platforms_root = Node3D.new()
	_platforms_root.name = "PlatformsRoot"
	add_child(_platforms_root)

	_build_room_shell()
	_build_furniture()
	_build_vertical_platforms()
	_build_exit_vent()
	_define_waypoints()
	_spawn_clutter()
	_setup_navigation()
	_setup_nav_links()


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


func _build_vertical_platforms() -> void:
	var ramp_mat := _make_mat(Color(0.76, 0.58, 0.36), 0.58)
	var shelf_mat := _make_mat(Color(0.50, 0.36, 0.24), 0.62)
	var rope_mat := _make_mat(Color(0.84, 0.72, 0.46), 0.85)
	var curtain_mat := _make_mat(Color(0.78, 0.32, 0.28), 0.82)

	# --- A. ELEVATED JUMPABLE PLATFORMS ---
	# 1. Stepping Crates near Center Island (small hops for Rat: 0.0 -> 0.70 -> 1.40; Cat jumps straight over)
	_add_static_box("StepCrateA", Vector3(1.3, 0.70, 1.3), Vector3(-5.0, 0.35, -2.5), _mat_wood)
	_add_static_box("StepCrateB", Vector3(1.3, 1.40, 1.3), Vector3(-4.8, 0.70, -0.6), _mat_dark_wood)

	# 2. Mid-East Baker's Rack (open underneath on 4 slender legs, connects to Island via Seesaw Bridge)
	_add_raised_block("BakersRack", Vector3(2.2, 0.22, 2.2), Vector3(6.6, 2.33, 0.0), 2.33, shelf_mat, _mat_metal,
		[Vector2(-0.88, -0.88), Vector2(0.88, -0.88), Vector2(-0.88, 0.88), Vector2(0.88, 0.88)], Vector2(0.20, 0.20))

	# 3. Suspended Center Pot Rack above Center Island (y = 4.25m)
	_add_static_box("PotRack", Vector3(3.2, 0.20, 2.0), Vector3(-1.5, 4.15, 0.0), _mat_metal)
	for rx in [-2.8, -0.2]:
		for rz in [-0.75, 0.75]:
			_add_static_cyl("PotRackRod", 0.05, 0.05, 2.75, Vector3(rx, 5.62, rz), _mat_metal)

	# 4. Upper Wall Shelves (high vantage points for Cat jumps & Rat climbing/bouncing)
	_add_static_box("WestWindowSill", Vector3(1.6, 0.24, 3.2), Vector3(-13.1, 4.28, -9.8), shelf_mat)
	_add_static_box("NorthUpperShelf", Vector3(3.6, 0.24, 1.9), Vector3(8.5, 3.98, -10.8), shelf_mat)
	_add_static_box("NorthHighCabinetShelf", Vector3(3.2, 0.24, 1.8), Vector3(-6.0, 4.48, -10.9), shelf_mat)
	_add_static_box("EastUpperShelf", Vector3(1.8, 0.24, 4.2), Vector3(13.0, 3.60, 4.5), shelf_mat)

	# --- B. SLANTED RUNNABLE PLATFORMS (Walk/run up to tables & racks without jumping) ---
	# 1. Ramp up to Dining Table (y = 0.0 -> 2.37)
	_add_slanted_ramp("DiningTableRamp", Vector3(10.6, 0.0, 6.2), Vector3(5.8, 2.37, 6.2), 1.45, 0.16, ramp_mat)
	# 2. Ramp up to West Countertop (y = 0.0 -> 2.76)
	_add_slanted_ramp("WestCounterRamp", Vector3(-5.6, 0.0, 5.6), Vector3(-11.28, 2.76, 5.6), 1.45, 0.16, ramp_mat)
	# 3. Ramp from North Countertop (x=6.5, y=2.76) to North Upper Shelf (x=8.5, y=4.10)
	_add_slanted_ramp("NorthShelfRamp", Vector3(4.5, 2.76, -10.6), Vector3(6.8, 4.10, -10.6), 1.40, 0.14, ramp_mat)

	# --- C. CLIMBABLE PLATFORMS (Rat-only: Curtain, Rope, Furniture Stands) ---
	# 1. Hanging Kitchen Window Curtain in NW corner -> West Window Sill (4.40)
	_add_climbable_curtain("WindowCurtain", Vector3(-13.65, 0.0, -9.8), 4.40, Vector3(1.0, 0.0, 0.0), curtain_mat, _mat_metal)
	# 2. Hanging Rope on South side of Center Island -> Island (2.65) & Pot Rack (4.25)
	_add_climbable_rope("IslandRope", Vector3(-1.5, 0.0, 1.62), 4.25, Vector3(0.0, 0.0, -1.0), rope_mat)
	# 3. Furniture Stand (Ladder uprights on East end of South Pantry -> y = 4.62)
	_add_climbable_stand("PantryStand", Vector3(-3.58, 0.0, 10.6), 4.62, Vector3(-1.0, 0.0, 0.0), _mat_wood)
	# 4. Furniture Stand (NW Dining Table corner leg stand -> y = 2.37)
	_add_climbable_stand("TableLegStand", Vector3(1.62, 0.0, 4.82), 2.37, Vector3(1.0, 0.0, 1.0), curtain_mat)
	# 5. Furniture Stand (Fridge side rack -> Fridge top y = 5.12)
	_add_climbable_stand("FridgeStand", Vector3(10.86, 0.0, -9.9), 5.12, Vector3(1.0, 0.0, 0.0), _mat_metal)

	# --- D. CREATIVE PLATFORMS (Bounce Pads & Balanced Seesaw Bridge) ---
	# 1. Giant Dish Sponge Bounce Pad (launches Floor -> North Countertop)
	var sponge := BouncePad.new()
	sponge.name = "SpongeBouncePad"
	sponge.position = Vector3(2.4, 0.0, -7.8)
	sponge.setup(Vector3(1.45, 0.34, 1.45), 11.4, 10.4, Color(0.95, 0.84, 0.22), "sponge")
	sponge.bounced.connect(_on_bounce_triggered)
	_platforms_root.add_child(sponge)

	# 2. Pop-Up Toaster Bounce Pad on North Countertop (launches Countertop -> High Cabinet Shelf)
	var toaster := BouncePad.new()
	toaster.name = "ToasterBouncePad"
	toaster.position = Vector3(-6.0, 2.76, -10.3)
	toaster.setup(Vector3(1.15, 0.42, 0.90), 9.6, 8.8, Color(0.75, 0.78, 0.84), "toaster")
	toaster.bounced.connect(_on_bounce_triggered)
	_platforms_root.add_child(toaster)

	# 3. Balanced Serving Tray Seesaw Bridge (connects Center Island x=0.85 to Baker's Rack x=5.5 at y=2.60)
	var seesaw := SeesawBridge.new()
	seesaw.name = "SeesawTrayBridge"
	seesaw.position = Vector3(3.18, 2.60, 0.0)
	seesaw.setup(4.55, 1.35, Color(0.70, 0.74, 0.80))
	seesaw.cat_clattered.connect(_on_seesaw_clattered)
	_platforms_root.add_child(seesaw)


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

	# Curtain rod at top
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

	# Pleated fabric panels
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

	# Side rails & rungs (oriented facing -exit_dir)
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


func _setup_nav_links() -> void:
	# Cat high-jump NavigationLinks (bidirectional)
	_add_nav_link(cat_nav_map, Vector3(1.5, 0.0, 0.0), Vector3(0.2, 2.65, 0.0), "jump", true)
	_add_nav_link(cat_nav_map, Vector3(-1.5, 0.0, -7.8), Vector3(-1.5, 2.76, -10.2), "jump", true)
	_add_nav_link(cat_nav_map, Vector3(0.4, 2.65, 0.0), Vector3(6.2, 2.55, 0.0), "jump", true)
	_add_nav_link(cat_nav_map, Vector3(-1.5, 2.65, 0.0), Vector3(-1.5, 4.25, 0.0), "jump", true)
	_add_nav_link(cat_nav_map, Vector3(10.2, 0.0, 9.6), Vector3(12.2, 2.35, 10.2), "jump", true)
	_add_nav_link(cat_nav_map, Vector3(12.2, 2.35, 10.2), Vector3(12.8, 3.72, 5.5), "jump", true)

	# Rat climbable & small-hop NavigationLinks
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
