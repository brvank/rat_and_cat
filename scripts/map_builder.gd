class_name MapBuilder
extends Node3D

const ProceduralMaterials := preload("res://scripts/procedural_materials.gd")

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
const MAP_SCENES := {
	"kitchen": "res://scenes/maps/KitchenMap.tscn",
	"study": "res://scenes/maps/StudyMap.tscn",
	"garage": "res://scenes/maps/GarageMap.tscn",
	"garden": "res://scenes/maps/GardenMap.tscn",
	"rooftop": "res://scenes/maps/RooftopMap.tscn",
}

# Broadened 42m x 36m arena (2.25x area over original 28m x 24m)
const ARENA_HALF_W := 21.0
const ARENA_HALF_D := 18.0

@export var map_id: String = "kitchen"
var exit_vent: ExitVent
var exit_vents: Array[ExitVent] = []
var exit_world_pos: Vector3 = Vector3(20.92, 0.0, 0.0)
var exit_b_world_pos: Vector3 = Vector3(4.0, 0.0, 17.92)
var exit_b_rot_y: float = -PI * 0.5
var rat_spawn_points: Array[Vector3] = []
var cat_spawn_point: Vector3 = Vector3(4.0, 0.05, -1.2)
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
var _is_scene_map: bool = false
var _initial_clutter: Array[Dictionary] = []


func setup_map(p_map_id: String) -> void:
	map_id = p_map_id if MAP_IDS.has(p_map_id) else "kitchen"


func _ready() -> void:
	if has_node("NavGeometry"):
		_is_scene_map = true
		_bind_scene_map()
		_setup_navigation()
		_bind_scene_nav_links()
		return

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


func _bind_scene_map() -> void:
	_nav_geo_root = $NavGeometry as Node3D
	if not _nav_geo_root.is_in_group(&"kitchen_nav_geo"):
		_nav_geo_root.add_to_group(&"kitchen_nav_geo")

	_clutter_root = get_node_or_null("ClutterRoot") as Node3D
	if _clutter_root == null:
		_clutter_root = Node3D.new()
		_clutter_root.name = "ClutterRoot"
		add_child(_clutter_root)

	_platforms_root = get_node_or_null("PlatformsRoot") as Node3D
	_decor_root = get_node_or_null("DecorRoot") as Node3D

	# Exits
	exit_vents.clear()
	var exits_root := get_node_or_null("ExitsRoot")
	if exits_root != null:
		for ch in exits_root.get_children():
			if ch is ExitVent:
				exit_vents.append(ch as ExitVent)
	exit_vent = exit_vents[0] if not exit_vents.is_empty() else null
	if exit_vents.size() >= 1:
		exit_world_pos = exit_vents[0].position
	if exit_vents.size() >= 2:
		exit_b_world_pos = exit_vents[1].position
		exit_b_rot_y = exit_vents[1].rotation.y

	# Markers (CatSpawn, RatSpawns, CatPatrols, RatCovers)
	var markers := get_node_or_null("Markers")
	if markers != null:
		var cat_sp := markers.get_node_or_null("CatSpawn") as Node3D
		if cat_sp != null:
			cat_spawn_point = cat_sp.global_position
		rat_spawn_points.clear()
		var rat_sp_root := markers.get_node_or_null("RatSpawns")
		if rat_sp_root != null:
			for ch in rat_sp_root.get_children():
				if ch is Node3D:
					rat_spawn_points.append((ch as Node3D).position)
		cat_patrol_points.clear()
		var patrol_root := markers.get_node_or_null("CatPatrols")
		if patrol_root != null:
			for ch in patrol_root.get_children():
				if ch is Node3D:
					cat_patrol_points.append((ch as Node3D).position)
		rat_cover_points.clear()
		var cover_root := markers.get_node_or_null("RatCovers")
		if cover_root != null:
			for ch in cover_root.get_children():
				if ch is Node3D:
					rat_cover_points.append((ch as Node3D).position)

	# Connect interactive platforms
	if _platforms_root != null:
		for ch in _platforms_root.get_children():
			if ch is BouncePad:
				var bp := ch as BouncePad
				if not bp.bounced.is_connected(_on_bounce_triggered):
					bp.bounced.connect(_on_bounce_triggered)
			elif ch is SeesawBridge:
				var sb := ch as SeesawBridge
				if not sb.cat_clattered.is_connected(_on_seesaw_clattered):
					sb.cat_clattered.connect(_on_seesaw_clattered)

	# Connect & snapshot scene-authored clutter props for clean rematch reset
	_initial_clutter.clear()
	for ch in _clutter_root.get_children():
		if ch is ClutterProp:
			var cp := ch as ClutterProp
			if not cp.clutter_bumped.is_connected(_on_clutter_bumped):
				cp.clutter_bumped.connect(_on_clutter_bumped)
			_initial_clutter.append({
				"name": cp.name,
				"scene_path": cp.scene_file_path,
				"transform": cp.transform,
				"prop_tint": cp.prop_tint,
			})

	_apply_pbr_metadata(_nav_geo_root)
	if _decor_root != null:
		_apply_pbr_metadata(_decor_root)


func _bind_scene_nav_links() -> void:
	var nav_links := get_node_or_null("NavLinks")
	if nav_links == null:
		return
	var cat_links := nav_links.get_node_or_null("CatNavLinks")
	if cat_links != null:
		for ch in cat_links.get_children():
			if ch is NavigationLink3D:
				(ch as NavigationLink3D).set_navigation_map(cat_nav_map)
	var rat_links := nav_links.get_node_or_null("RatNavLinks")
	if rat_links != null:
		for ch in rat_links.get_children():
			if ch is NavigationLink3D:
				(ch as NavigationLink3D).set_navigation_map(rat_nav_map)


func _apply_pbr_metadata(root: Node) -> void:
	if root == null:
		return
	if root is MeshInstance3D and root.has_meta(&"pbr_preset"):
		var preset: String = str(root.get_meta(&"pbr_preset"))
		var mi := root as MeshInstance3D
		var mat := _resolve_pbr_preset(preset)
		if mat != null:
			mi.material_override = mat
	for ch in root.get_children():
		_apply_pbr_metadata(ch)


func _resolve_pbr_preset(preset: String) -> StandardMaterial3D:
	match preset:
		"kitchen_floor":
			return ProceduralMaterials.make_tile_floor("kitchen_floor", Color(0.90, 0.87, 0.81), Color(0.74, 0.80, 0.78), Color(0.45, 0.44, 0.42), 0.45, 0.40)
		"study_floor":
			return ProceduralMaterials.make_plank_floor("study_floor", Color(0.46, 0.30, 0.18), Color(0.38, 0.24, 0.14), Color(0.22, 0.13, 0.07), 0.32, 0.50)
		"garage_wall":
			return ProceduralMaterials.make_brick_mat("garage_wall", Color(0.58, 0.62, 0.66), Color(0.52, 0.56, 0.60), Color(0.42, 0.44, 0.47), 0.45)
		"s_brick":
			return ProceduralMaterials.make_brick_mat("s_brick", Color(0.56, 0.28, 0.22), Color(0.44, 0.22, 0.18), Color(0.68, 0.64, 0.58), 0.55)
		"gd_planter":
			return ProceduralMaterials.make_brick_mat("gd_planter", Color(0.64, 0.35, 0.23), Color(0.54, 0.29, 0.18), Color(0.68, 0.64, 0.58), 0.65)
		"gd_shed":
			return ProceduralMaterials.make_plank_floor("gd_shed", Color(0.46, 0.64, 0.42), Color(0.38, 0.56, 0.35), Color(0.25, 0.38, 0.24), 0.5, 0.68)
		"g_fence":
			return ProceduralMaterials.make_plank_floor("g_fence", Color(0.58, 0.40, 0.24), Color(0.48, 0.32, 0.18), Color(0.32, 0.20, 0.10), 0.4, 0.72)
		"k_ramp":
			return ProceduralMaterials.make_plank_floor("k_ramp", Color(0.78, 0.60, 0.38), Color(0.68, 0.50, 0.30), Color(0.46, 0.32, 0.18), 0.6, 0.55)
		"r_floor":
			return ProceduralMaterials.make_tile_floor("r_floor", Color(0.30, 0.33, 0.38), Color(0.26, 0.29, 0.34), Color(0.18, 0.20, 0.24), 0.42, 0.70)
		"r_deck":
			return ProceduralMaterials.make_plank_floor("r_deck", Color(0.50, 0.35, 0.22), Color(0.40, 0.27, 0.17), Color(0.24, 0.15, 0.09), 0.5, 0.62)
		"r_tank":
			return ProceduralMaterials.make_plank_floor("r_tank", Color(0.34, 0.52, 0.66), Color(0.28, 0.44, 0.58), Color(0.18, 0.28, 0.38), 0.55, 0.55)
	return null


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
	if _is_scene_map:
		for item in _initial_clutter:
			var path: String = str(item.get("scene_path", ""))
			if path.is_empty():
				continue
			var packed := load(path) as PackedScene
			if packed == null:
				continue
			var prop := packed.instantiate() as ClutterProp
			if prop == null:
				continue
			prop.name = str(item.get("name", "Clutter"))
			prop.transform = item.get("transform", Transform3D.IDENTITY)
			prop.prop_tint = item.get("prop_tint", Color(1.0, 1.0, 1.0, 1.0))
			prop.clutter_bumped.connect(_on_clutter_bumped)
			_clutter_root.add_child(prop)
	else:
		_spawn_clutter()


func get_exit_approach_positions() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for v in exit_vents:
		if is_instance_valid(v):
			pts.append(v.get_interior_approach_pos())
	return pts


func get_random_rat_spawn(exclude_idx: int = -1) -> Vector3:
	if rat_spawn_points.is_empty():
		return Vector3(-19.5, 0.05, 8.0)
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
# MAP 1: THE KITCHEN (Indoor — 42m x 36m)
# ==============================================================================
func _build_kitchen_map() -> void:
	_build_indoor_env(Color(0.14, 0.16, 0.21), Color(0.76, 0.78, 0.84), Color(1.0, 0.96, 0.88), 2.8)
	var floor_mat := ProceduralMaterials.make_tile_floor(
		"kitchen_floor", Color(0.90, 0.87, 0.81), Color(0.74, 0.80, 0.78), Color(0.45, 0.44, 0.42), 0.45, 0.40
	)
	var wall_mat := ProceduralMaterials.make_noise_pbr(
		"kitchen_wall", Color(0.88, 0.84, 0.76), Color(0.94, 0.90, 0.82), 0.82, 0.0, 0.08, Vector3(0.4, 0.4, 0.4), 1.5
	)
	var trim_mat := ProceduralMaterials.make_wood_pbr("kitchen_trim", Color(0.86, 0.84, 0.80), Color(0.78, 0.75, 0.70), 0.55)
	_build_indoor_shell(floor_mat, wall_mat, trim_mat)

	exit_world_pos = Vector3(20.92, 0.0, 0.0)
	exit_b_world_pos = Vector3(4.0, 0.0, 17.92)
	exit_b_rot_y = -PI * 0.5
	cat_spawn_point = Vector3(4.0, 0.05, -1.2)

	var cabinet_mat := ProceduralMaterials.make_wood_pbr("k_cab", Color(0.28, 0.42, 0.50), Color(0.36, 0.50, 0.58), 0.52)
	var counter_mat := ProceduralMaterials.make_noise_pbr("k_marble", Color(0.88, 0.87, 0.84), Color(0.74, 0.75, 0.76), 0.22, 0.04, 0.09, Vector3(0.5, 0.5, 0.5), 1.2)
	var wood_mat := ProceduralMaterials.make_wood_pbr("k_wood", Color(0.66, 0.45, 0.25), Color(0.54, 0.36, 0.19), 0.54)
	var dark_wood := ProceduralMaterials.make_wood_pbr("k_dwood", Color(0.38, 0.24, 0.14), Color(0.28, 0.17, 0.10), 0.58)
	var metal_mat := ProceduralMaterials.make_metal_mat("k_steel", Color(0.68, 0.72, 0.76), Color(0.56, 0.60, 0.65), 0.26, 0.72)
	var fridge_mat := ProceduralMaterials.make_metal_mat("k_fridge", Color(0.84, 0.88, 0.92), Color(0.76, 0.80, 0.86), 0.24, 0.48)
	var red_mat := ProceduralMaterials.make_noise_pbr("k_red", Color(0.84, 0.26, 0.20), Color(0.72, 0.20, 0.16), 0.56, 0.0, 0.15, Vector3(1.2, 1.2, 1.2), 2.0)
	var ramp_mat := ProceduralMaterials.make_plank_floor("k_ramp", Color(0.78, 0.60, 0.38), Color(0.68, 0.50, 0.30), Color(0.46, 0.32, 0.18), 0.6, 0.55)
	var shelf_mat := ProceduralMaterials.make_wood_pbr("k_shelf", Color(0.52, 0.37, 0.24), Color(0.42, 0.29, 0.18), 0.56)
	var rope_mat := ProceduralMaterials.make_noise_pbr("k_rope", Color(0.84, 0.72, 0.46), Color(0.68, 0.56, 0.34), 0.86, 0.0, 0.22, Vector3(2.2, 2.2, 2.2), 3.6)

	# Perimeter counters & Fridge
	_add_raised_block("WestCounter", Vector3(2.6, 2.2, 24.0), Vector3(-19.5, 0.42, 0.0), 0.42, cabinet_mat, dark_wood,
		[Vector2(-1.0, -11.6), Vector2(1.0, -11.6), Vector2(-1.0, -4.4), Vector2(1.0, -4.4),
		 Vector2(-1.0, 4.4), Vector2(1.0, 4.4), Vector2(-1.0, 11.6), Vector2(1.0, 11.6)], Vector2(0.32, 0.32), true)
	_add_static_box("WestCounterTop", Vector3(2.75, 0.14, 24.2), Vector3(-19.45, 2.69, 0.0), counter_mat)
	_add_static_box("SinkBasin", Vector3(1.3, 0.16, 2.8), Vector3(-19.45, 2.74, 0.0), metal_mat)
	_add_static_cyl("FaucetStem", 0.09, 0.09, 0.72, Vector3(-20.25, 3.08, 0.0), metal_mat)
	_add_visual_box("FaucetSpout", Vector3(0.42, 0.08, 0.08), Vector3(-20.04, 3.42, 0.0), metal_mat)
	# Cabinet door trims on WestCounter
	for cz in [-9.6, -6.2, -2.6, 2.6, 6.2, 9.6]:
		_add_visual_box("WestCabDoor", Vector3(0.06, 1.65, 2.6), Vector3(-18.17, 1.52, cz), trim_mat)
		_add_visual_box("WestCabHandle", Vector3(0.08, 0.34, 0.06), Vector3(-18.12, 1.85, cz + 0.95), metal_mat)

	_add_raised_block("NorthCounter", Vector3(22.0, 2.2, 2.6), Vector3(-2.5, 0.42, -16.5), 0.42, cabinet_mat, dark_wood,
		[Vector2(-10.5, -1.0), Vector2(-10.5, 1.0), Vector2(-3.6, -1.0), Vector2(-3.6, 1.0),
		 Vector2(3.6, -1.0), Vector2(3.6, 1.0), Vector2(10.5, -1.0), Vector2(10.5, 1.0)], Vector2(0.32, 0.32), true)
	_add_static_box("NorthCounterTop", Vector3(22.2, 0.14, 2.75), Vector3(-2.5, 2.69, -16.45), counter_mat)
	for cx in [-11.5, -7.8, -4.2, 1.8, 5.5]:
		_add_visual_box("NorthCabDoor", Vector3(2.8, 1.65, 0.06), Vector3(cx, 1.52, -15.17), trim_mat)
		_add_visual_box("NorthCabHandle", Vector3(0.34, 0.06, 0.08), Vector3(cx, 2.10, -15.12), metal_mat)
	for bx in [-3.2, -1.6]:
		for bz in [-16.9, -15.9]:
			_add_static_cyl("Burner", 0.38, 0.38, 0.08, Vector3(bx, 2.78, bz), dark_wood)
	_add_static_box("RangeHood", Vector3(3.8, 0.72, 2.2), Vector3(-2.4, 5.2, -16.7), metal_mat)
	# Glowing oven window on NorthCounter
	var oven_glow := _make_emissive_mat(Color(1.0, 0.56, 0.18), 1.4)
	_add_visual_box("OvenWindow", Vector3(2.0, 1.15, 0.08), Vector3(-2.4, 1.55, -15.16), oven_glow)

	_add_raised_block("Fridge", Vector3(2.6, 4.7, 2.6), Vector3(18.6, 0.42, -15.2), 0.42, fridge_mat, metal_mat,
		[Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0)], Vector2(0.28, 0.28), true)
	_add_static_box("FridgeHandle", Vector3(0.14, 1.5, 0.14), Vector3(17.7, 3.1, -13.82), metal_mat)
	_add_visual_box("FridgeSeam", Vector3(2.64, 0.05, 0.06), Vector3(18.6, 3.65, -13.88), metal_mat)

	# Center Kitchen Island
	_add_raised_block("CenterIsland", Vector3(5.8, 2.05, 3.4), Vector3(-2.2, 0.42, 0.0), 0.42, wood_mat, dark_wood,
		[Vector2(-2.35, -1.25), Vector2(2.35, -1.25), Vector2(-2.35, 1.25), Vector2(2.35, 1.25)], Vector2(0.62, 0.62), true)
	_add_static_box("IslandTop", Vector3(6.1, 0.18, 3.7), Vector3(-2.2, 2.56, 0.0), counter_mat)
	_add_static_box("CuttingBoard", Vector3(1.3, 0.08, 0.9), Vector3(-3.4, 2.69, 0.25), wood_mat)
	_add_static_cyl("FruitBowl", 0.54, 0.36, 0.28, Vector3(-0.8, 2.79, -0.25), red_mat)

	# Dining Table & 6 Chairs
	_add_raised_block("DiningTable", Vector3(5.2, 0.22, 3.0), Vector3(5.5, 2.15, 9.2), 2.15, wood_mat, dark_wood,
		[Vector2(-2.3, -1.2), Vector2(2.3, -1.2), Vector2(-2.3, 1.2), Vector2(2.3, 1.2)], Vector2(0.24, 0.24), true)
	for idx in 6:
		var cp: Vector3 = [
			Vector3(3.6, 0, 7.2), Vector3(5.5, 0, 7.2), Vector3(7.4, 0, 7.2),
			Vector3(3.6, 0, 11.2), Vector3(5.5, 0, 11.2), Vector3(7.4, 0, 11.2)
		][idx]
		_build_chair("KChair_%d" % idx, cp, -1.0 if cp.z < 9.2 else 1.0, wood_mat, dark_wood)

	# South Pantry, Trash Bin, Step Stool + Broadened Map Extra Cover (Espresso Bar & Rolling Cart)
	_add_raised_block("SouthPantry", Vector3(5.4, 4.2, 2.0), Vector3(-9.5, 0.42, 16.4), 0.42, dark_wood, dark_wood,
		[Vector2(-2.35, -0.75), Vector2(2.35, -0.75), Vector2(-2.35, 0.75), Vector2(2.35, 0.75)], Vector2(0.28, 0.28), true)
	_add_static_cyl("TrashBin", 1.05, 0.92, 2.15, Vector3(18.6, 1.075, 15.6), metal_mat)
	_add_static_cyl("TrashLid", 1.12, 1.08, 0.24, Vector3(18.6, 2.25, 15.6), dark_wood)
	_add_raised_block("StepStool", Vector3(2.4, 0.85, 1.7), Vector3(10.0, 0.42, -7.8), 0.42, wood_mat, dark_wood,
		[Vector2(-0.98, -0.66), Vector2(0.98, -0.66), Vector2(-0.98, 0.66), Vector2(0.98, 0.66)], Vector2(0.22, 0.22), true)
	_add_raised_block("EastEspressoBar", Vector3(2.4, 2.0, 4.2), Vector3(18.6, 0.42, 7.6), 0.42, cabinet_mat, dark_wood,
		[Vector2(-0.95, -1.75), Vector2(0.95, -1.75), Vector2(-0.95, 1.75), Vector2(0.95, 1.75)], Vector2(0.28, 0.28), true)
	_add_static_box("EspressoCounter", Vector3(2.6, 0.14, 4.4), Vector3(18.6, 2.49, 7.6), counter_mat)
	_add_raised_block("RollingPrepCart", Vector3(2.8, 1.5, 2.0), Vector3(-9.5, 0.42, -7.8), 0.42, metal_mat, dark_wood,
		[Vector2(-1.15, -0.78), Vector2(1.15, -0.78), Vector2(-1.15, 0.78), Vector2(1.15, 0.78)], Vector2(0.20, 0.20), true)

	# Elevated & vertical platforms
	_add_static_box("StepCrateA", Vector3(1.5, 0.70, 1.5), Vector3(-7.4, 0.35, -3.5), wood_mat)
	_add_static_box("StepCrateB", Vector3(1.5, 1.40, 1.5), Vector3(-7.2, 0.70, -1.2), dark_wood)
	_add_raised_block("BakersRack", Vector3(2.8, 0.22, 2.8), Vector3(6.0, 2.33, 0.0), 2.33, shelf_mat, metal_mat,
		[Vector2(-1.15, -1.15), Vector2(1.15, -1.15), Vector2(-1.15, 1.15), Vector2(1.15, 1.15)], Vector2(0.22, 0.22), true)
	_add_static_box("PotRack", Vector3(4.2, 0.20, 2.4), Vector3(-2.2, 4.15, 0.0), metal_mat)
	for rx in [-3.9, -0.5]:
		for rz in [-0.95, 0.95]:
			_add_static_cyl("PotRackRod", 0.06, 0.06, 2.75, Vector3(rx, 5.62, rz), metal_mat)
	_add_static_box("WestWindowSill", Vector3(1.8, 0.24, 4.0), Vector3(-19.9, 4.28, -15.0), shelf_mat)
	_add_static_box("NorthUpperShelf", Vector3(4.8, 0.24, 2.1), Vector3(13.2, 3.98, -16.6), shelf_mat)
	_add_static_box("NorthHighShelf", Vector3(4.2, 0.24, 2.0), Vector3(-9.5, 4.48, -16.6), shelf_mat)
	_add_static_box("EastUpperShelf", Vector3(2.0, 0.24, 5.2), Vector3(19.8, 3.60, 7.6), shelf_mat)

	# Framed Kitchen Window on West Wall
	_add_wall_window(Vector3(-20.96, 4.6, -15.0), Vector3(0.08, 2.2, 3.6), trim_mat, Color(0.75, 0.88, 1.0))

	_add_slanted_ramp("DiningRamp", Vector3(13.8, 0.0, 9.2), Vector3(8.05, 2.37, 9.2), 1.55, 0.16, ramp_mat)
	_add_slanted_ramp("WestRamp", Vector3(-12.2, 0.0, 8.2), Vector3(-18.08, 2.76, 8.2), 1.55, 0.16, ramp_mat)
	_add_slanted_ramp("NorthShelfRamp", Vector3(8.4, 2.76, -16.4), Vector3(11.0, 4.10, -16.4), 1.45, 0.14, ramp_mat)

	_add_climbable_curtain("Curtain", Vector3(-20.65, 0.0, -15.0), 4.40, Vector3(1.0, 0.0, 0.0), red_mat, metal_mat)
	_add_climbable_rope("IslandRope", Vector3(-2.2, 0.0, 2.02), 4.25, Vector3(0.0, 0.0, -1.0), rope_mat)
	_add_climbable_stand("PantryStand", Vector3(-6.66, 0.0, 16.4), 4.62, Vector3(-1.0, 0.0, 0.0), wood_mat)
	_add_climbable_stand("TableStand", Vector3(2.76, 0.0, 7.56), 2.37, Vector3(1.0, 0.0, 1.0), red_mat)
	_add_climbable_stand("FridgeStand", Vector3(17.16, 0.0, -15.2), 5.12, Vector3(1.0, 0.0, 0.0), metal_mat)

	_add_bounce_pad("SpongePad", Vector3(3.5, 0.0, -12.0), Vector3(1.6, 0.36, 1.6), 11.4, 10.4, Color(0.95, 0.84, 0.22))
	_add_bounce_pad("ToasterPad", Vector3(-9.5, 2.76, -16.2), Vector3(1.25, 0.42, 0.96), 9.6, 8.8, Color(0.75, 0.78, 0.84))
	_add_seesaw("SeesawTray", Vector3(2.72, 2.60, 0.0), 4.6, 1.45, Color(0.70, 0.74, 0.80))

	_add_pendant_lamps([Vector3(-2.2, 6.2, 0.0), Vector3(5.5, 6.2, 9.2), Vector3(11.0, 6.2, -7.5)], metal_mat, Color(1.0, 0.92, 0.76))

	rat_spawn_points.assign([
		Vector3(-19.5, 0.05, 9.5), Vector3(-19.5, 0.05, -9.5),
		Vector3(-9.5, 0.05, -16.5), Vector3(-9.5, 0.05, 16.4), Vector3(-19.5, 0.05, 0.0),
	])
	cat_patrol_points.assign([
		Vector3(14.0, 0.0, 0.0), Vector3(13.5, 0.0, -8.5), Vector3(13.5, 0.0, 8.5),
		Vector3(3.5, 0.0, -8.8), Vector3(0.0, 0.0, 9.2), Vector3(-9.8, 0.0, 8.0),
		Vector3(-9.8, 0.0, -8.0), Vector3(-14.5, 0.0, 0.0),
		Vector3(5.5, 2.37, 9.2), Vector3(-2.2, 2.65, 0.0), Vector3(-2.5, 2.76, -16.4),
	])
	rat_cover_points.assign([
		Vector3(-19.5, 0.0, -9.0), Vector3(-19.5, 0.0, 0.0), Vector3(-19.5, 0.0, 9.0),
		Vector3(-9.5, 0.0, -16.5), Vector3(-2.5, 0.0, -16.5), Vector3(18.6, 0.0, -15.2),
		Vector3(-2.2, 0.0, 0.0), Vector3(-9.5, 0.0, 16.4), Vector3(10.0, 0.0, -7.8),
		Vector3(18.6, 0.0, 7.6), Vector3(-2.2, 4.25, 0.0), Vector3(-9.5, 4.62, 16.4),
		Vector3(13.2, 4.10, -16.6),
	])


# ==============================================================================
# MAP 2: THE STUDY / LIBRARY (Indoor — 42m x 36m)
# ==============================================================================
func _build_study_map() -> void:
	_build_indoor_env(Color(0.12, 0.09, 0.09), Color(0.74, 0.65, 0.56), Color(1.0, 0.88, 0.66), 2.7)
	var floor_mat := ProceduralMaterials.make_plank_floor(
		"study_floor", Color(0.46, 0.30, 0.18), Color(0.38, 0.24, 0.14), Color(0.22, 0.13, 0.07), 0.32, 0.50
	)
	var wall_mat := ProceduralMaterials.make_noise_pbr(
		"study_wall", Color(0.74, 0.68, 0.58), Color(0.66, 0.60, 0.50), 0.84, 0.0, 0.07, Vector3(0.4, 0.4, 0.4), 1.6
	)
	var wainscot_mat := ProceduralMaterials.make_wood_pbr("study_wainscot", Color(0.32, 0.18, 0.11), Color(0.24, 0.13, 0.08), 0.54)
	_build_indoor_shell(floor_mat, wall_mat, wainscot_mat)

	exit_world_pos = Vector3(20.92, 0.0, 6.5)
	exit_b_world_pos = Vector3(0.0, 0.0, -17.92)
	exit_b_rot_y = PI * 0.5
	cat_spawn_point = Vector3(-1.0, 0.05, 2.8)

	var shelf_wood := ProceduralMaterials.make_wood_pbr("s_shelf", Color(0.40, 0.23, 0.14), Color(0.30, 0.17, 0.10), 0.56)
	var desk_green := ProceduralMaterials.make_noise_pbr("s_green", Color(0.20, 0.40, 0.25), Color(0.16, 0.32, 0.20), 0.58, 0.0, 0.14, Vector3(1.2, 1.2, 1.2), 1.6)
	var oak_mat := ProceduralMaterials.make_wood_pbr("s_oak", Color(0.58, 0.38, 0.22), Color(0.46, 0.30, 0.16), 0.52)
	var dark_oak := ProceduralMaterials.make_wood_pbr("s_doak", Color(0.28, 0.16, 0.10), Color(0.20, 0.11, 0.07), 0.58)
	var brass_mat := ProceduralMaterials.make_metal_mat("s_brass", Color(0.82, 0.66, 0.28), Color(0.68, 0.52, 0.20), 0.22, 0.82)
	var brick_mat := ProceduralMaterials.make_brick_mat("s_brick", Color(0.56, 0.28, 0.22), Color(0.44, 0.22, 0.18), Color(0.68, 0.64, 0.58), 0.55)
	var velvet_mat := ProceduralMaterials.make_noise_pbr("s_velvet", Color(0.58, 0.14, 0.22), Color(0.44, 0.10, 0.16), 0.84, 0.0, 0.18, Vector3(1.5, 1.5, 1.5), 2.2)
	var gold_mat := ProceduralMaterials.make_metal_mat("s_gold", Color(0.88, 0.74, 0.34), Color(0.74, 0.60, 0.26), 0.35, 0.65)

	# Velvet Lounge Rug with ornate border
	_add_visual_box("StudyRugBorder", Vector3(14.2, 0.016, 10.2), Vector3(3.0, 0.008, 8.8), gold_mat)
	_add_visual_box("StudyRug", Vector3(13.4, 0.022, 9.4), Vector3(3.0, 0.011, 8.8), velvet_mat)

	# Parallel Bookshelf Aisles + East Bookcase
	_add_raised_block("WestBookshelf", Vector3(2.0, 4.2, 16.0), Vector3(-15.5, 0.42, -4.8), 0.42, shelf_wood, dark_oak,
		[Vector2(-0.76, -7.5), Vector2(0.76, -7.5), Vector2(-0.76, 0.0), Vector2(0.76, 0.0),
		 Vector2(-0.76, 7.5), Vector2(0.76, 7.5)], Vector2(0.28, 0.28), true)
	_add_raised_block("MidBookshelf", Vector3(2.0, 4.2, 14.5), Vector3(-6.8, 0.42, -5.8), 0.42, shelf_wood, dark_oak,
		[Vector2(-0.76, -6.8), Vector2(0.76, -6.8), Vector2(-0.76, 0.0), Vector2(0.76, 0.0),
		 Vector2(-0.76, 6.8), Vector2(0.76, 6.8)], Vector2(0.28, 0.28), true)
	_add_raised_block("EastBookcase", Vector3(2.0, 3.6, 8.0), Vector3(16.5, 0.42, 0.5), 0.42, shelf_wood, dark_oak,
		[Vector2(-0.76, -3.5), Vector2(0.76, -3.5), Vector2(-0.76, 3.5), Vector2(0.76, 3.5)], Vector2(0.28, 0.28), true)
	_add_bookshelf_rows(Vector3(-15.5, 0.42, -4.8), 14.4, 2.04)
	_add_bookshelf_rows(Vector3(-6.8, 0.42, -5.8), 13.0, 2.04)
	_add_bookshelf_rows(Vector3(16.5, 0.42, 0.5), 6.8, 2.04)

	# Overhead bridge connecting West & Mid bookshelves at y = 4.62
	_add_static_box("AisleBookBridge", Vector3(7.2, 0.22, 2.6), Vector3(-11.15, 4.51, -5.8), oak_mat)

	# South-West Study Credenza
	_add_raised_block("SouthCredenza", Vector3(8.0, 2.15, 2.2), Vector3(-12.5, 0.42, 12.8), 0.42, oak_mat, dark_oak,
		[Vector2(-3.6, -0.85), Vector2(3.6, -0.85), Vector2(-3.6, 0.85), Vector2(3.6, 0.85)], Vector2(0.28, 0.28), true)
	_add_static_box("CredenzaTop", Vector3(8.2, 0.14, 2.4), Vector3(-12.5, 2.64, 12.8), desk_green)

	# North-East Executive Desk
	_add_raised_block("ExecDesk", Vector3(5.8, 1.95, 3.2), Vector3(7.2, 0.42, -11.0), 0.42, oak_mat, dark_oak,
		[Vector2(-2.4, -1.25), Vector2(2.4, -1.25), Vector2(-2.4, 1.25), Vector2(2.4, 1.25)], Vector2(0.55, 0.55), true)
	_add_static_box("DeskBlotter", Vector3(6.0, 0.16, 3.4), Vector3(7.2, 2.45, -11.0), desk_green)
	_add_static_cyl("BrassLamp", 0.34, 0.42, 0.85, Vector3(9.2, 2.95, -12.0), brass_mat)
	_add_visual_cyl("LampShade", 0.38, 0.56, 0.38, Vector3(9.2, 3.48, -12.0), _make_emissive_mat(Color(0.35, 0.92, 0.42), 1.2))

	# Brick Fireplace in NE Corner + Glowing Hearth
	_add_raised_block("Fireplace", Vector3(2.6, 5.2, 3.4), Vector3(18.6, 0.42, -13.8), 0.42, brick_mat, dark_oak,
		[Vector2(-1.0, -1.35), Vector2(1.0, -1.35), Vector2(-1.0, 1.35), Vector2(1.0, 1.35)], Vector2(0.32, 0.32), true)
	_add_static_box("MantelShelf", Vector3(3.2, 0.24, 3.6), Vector3(17.6, 3.30, -13.8), dark_oak)
	_add_visual_box("HearthEmbers", Vector3(0.25, 0.95, 1.8), Vector3(17.28, 1.10, -13.8), _make_emissive_mat(Color(1.0, 0.42, 0.12), 2.2))

	# Reading Lounge (Round Coffee Table, 2 Armchairs, Ottomans)
	_add_static_cyl("CoffeeTableTop", 1.80, 1.80, 0.18, Vector3(3.0, 1.75, 8.8), oak_mat)
	_add_static_cyl("CoffeeTableBase", 0.40, 0.65, 1.66, Vector3(3.0, 0.83, 8.8), dark_oak)
	_add_raised_block("ReadingChair", Vector3(2.2, 0.55, 2.2), Vector3(3.0, 0.42, 14.2), 0.42, velvet_mat, dark_oak,
		[Vector2(-0.88, -0.88), Vector2(0.88, -0.88), Vector2(-0.88, 0.88), Vector2(0.88, 0.88)], Vector2(0.22, 0.22), true)
	_add_static_box("ChairBack", Vector3(2.2, 1.5, 0.35), Vector3(3.0, 1.65, 15.12), velvet_mat)
	_add_raised_block("Ottoman", Vector3(1.6, 0.38, 1.6), Vector3(-2.0, 0.42, 9.2), 0.42, velvet_mat, dark_oak,
		[Vector2(-0.62, -0.62), Vector2(0.62, -0.62), Vector2(-0.62, 0.62), Vector2(0.62, 0.62)], Vector2(0.18, 0.18), true)

	# Elevated Brass Chandelier & East Reading Stand
	_add_static_box("ChandelierDeck", Vector3(3.8, 0.22, 3.0), Vector3(3.0, 4.15, 0.4), brass_mat)
	_add_static_cyl("ChandelierChain", 0.08, 0.08, 2.8, Vector3(3.0, 5.65, 0.4), brass_mat)
	_add_raised_block("EastLectern", Vector3(2.6, 0.20, 2.6), Vector3(10.2, 1.65, 8.8), 1.65, oak_mat, brass_mat,
		[Vector2(-1.05, -1.05), Vector2(1.05, -1.05), Vector2(-1.05, 1.05), Vector2(1.05, 1.05)], Vector2(0.22, 0.22), true)

	# Stepping Book Stacks
	_add_static_box("BookStep1", Vector3(1.4, 0.65, 1.4), Vector3(3.0, 0.325, -6.6), brick_mat)
	_add_static_box("BookStep2", Vector3(1.4, 1.35, 1.4), Vector3(4.5, 0.675, -8.0), velvet_mat)

	# Framed Wall Art
	_add_wall_painting(Vector3(-20.96, 4.2, 8.5), Vector3(0.10, 2.4, 3.4), gold_mat, Color(0.24, 0.42, 0.56))
	_add_wall_painting(Vector3(11.0, 4.4, -17.96), Vector3(3.6, 2.4, 0.10), gold_mat, Color(0.58, 0.32, 0.22))

	# Slanted Ramps
	_add_slanted_ramp("CredenzaRamp", Vector3(-2.5, 0.0, 12.8), Vector3(-8.5, 2.71, 12.8), 1.55, 0.16, oak_mat)
	_add_slanted_ramp("DeskRamp", Vector3(-1.0, 0.0, -11.0), Vector3(4.3, 2.53, -11.0), 1.55, 0.16, oak_mat)
	_add_slanted_ramp("MantelRamp", Vector3(10.0, 2.53, -11.2), Vector3(16.1, 3.42, -13.0), 1.45, 0.14, oak_mat)

	# Climbables (Rat-only)
	_add_climbable_curtain("SouthDrapes", Vector3(8.0, 0.0, 17.65), 3.80, Vector3(0.0, 0.0, -1.0), velvet_mat, brass_mat)
	_add_static_box("SouthWindowShelf", Vector3(4.0, 0.22, 1.8), Vector3(8.0, 3.69, 17.0), oak_mat)
	_add_climbable_rope("ChandelierRope", Vector3(3.0, 0.0, 2.1), 4.26, Vector3(0.0, 0.0, -1.0), gold_mat)
	_add_climbable_stand("MidShelfLadder", Vector3(-5.66, 0.0, -5.8), 4.62, Vector3(-1.0, 0.0, 0.0), oak_mat)
	_add_climbable_stand("WestShelfLadder", Vector3(-14.36, 0.0, -4.8), 4.62, Vector3(-1.0, 0.0, 0.0), oak_mat)
	_add_climbable_stand("FireplaceStand", Vector3(17.16, 0.0, -13.8), 5.62, Vector3(1.0, 0.0, 0.0), brass_mat)

	# Creative Platforms
	_add_bounce_pad("CushionPad", Vector3(3.0, 0.0, 4.4), Vector3(1.6, 0.36, 1.6), 12.8, 11.6, Color(0.72, 0.20, 0.28))
	_add_bounce_pad("BookSpringPad", Vector3(7.2, 2.53, -11.0), Vector3(1.25, 0.34, 1.25), 9.2, 8.5, Color(0.86, 0.74, 0.32))
	_add_static_box("HighStudyLoft", Vector3(4.2, 0.22, 2.2), Vector3(7.2, 4.45, -16.6), shelf_wood)
	_add_seesaw("RulerSeesaw", Vector3(6.6, 1.85, 8.8), 4.6, 1.35, Color(0.76, 0.62, 0.26))

	_add_pendant_lamps([Vector3(3.0, 6.2, 0.4), Vector3(-11.15, 6.2, -5.8), Vector3(11.0, 6.2, 9.0)], brass_mat, Color(1.0, 0.86, 0.62))

	rat_spawn_points.assign([
		Vector3(-15.5, 0.05, -9.0), Vector3(-6.8, 0.05, -9.5),
		Vector3(-14.0, 0.05, 12.8), Vector3(-2.0, 0.05, 9.2), Vector3(-15.5, 0.05, 0.5),
	])
	cat_patrol_points.assign([
		Vector3(14.0, 0.0, 6.5), Vector3(12.5, 0.0, -3.5), Vector3(1.5, 0.0, -2.5),
		Vector3(-11.0, 0.0, -5.8), Vector3(-11.0, 0.0, 5.2), Vector3(-1.5, 0.0, 13.5),
		Vector3(10.0, 0.0, 13.0), Vector3(7.2, 2.53, -11.0), Vector3(-12.5, 2.71, 12.8),
	])
	rat_cover_points.assign([
		Vector3(-15.5, 0.0, -9.0), Vector3(-15.5, 0.0, 0.5), Vector3(-6.8, 0.0, -9.5),
		Vector3(-6.8, 0.0, -1.5), Vector3(-12.5, 0.0, 12.8), Vector3(3.0, 0.0, 14.2),
		Vector3(-2.0, 0.0, 9.2), Vector3(7.2, 0.0, -11.0), Vector3(16.5, 0.0, 0.5),
		Vector3(-11.15, 4.62, -5.8), Vector3(3.0, 4.26, 0.4), Vector3(7.2, 4.56, -16.6),
	])


# ==============================================================================
# MAP 3: THE GARAGE / WORKSHOP (Indoor — 42m x 36m)
# ==============================================================================
func _build_garage_map() -> void:
	_build_indoor_env(Color(0.13, 0.15, 0.18), Color(0.70, 0.76, 0.84), Color(0.92, 0.96, 1.0), 2.9)
	var floor_mat := ProceduralMaterials.make_noise_pbr(
		"garage_floor", Color(0.42, 0.45, 0.49), Color(0.35, 0.38, 0.42), 0.74, 0.05, 0.08, Vector3(0.4, 0.4, 0.4), 2.4
	)
	var wall_mat := ProceduralMaterials.make_brick_mat(
		"garage_wall", Color(0.58, 0.62, 0.66), Color(0.52, 0.56, 0.60), Color(0.42, 0.44, 0.47), 0.45
	)
	var steel_trim := ProceduralMaterials.make_metal_mat("garage_trim", Color(0.28, 0.30, 0.34), Color(0.20, 0.22, 0.25), 0.42, 0.65)
	_build_indoor_shell(floor_mat, wall_mat, steel_trim)

	exit_world_pos = Vector3(20.92, 0.0, -6.5)
	exit_b_world_pos = Vector3(-3.0, 0.0, 17.92)
	exit_b_rot_y = -PI * 0.5
	cat_spawn_point = Vector3(4.8, 0.05, 1.8)

	var steel_blue := ProceduralMaterials.make_metal_mat("g_sblue", Color(0.22, 0.35, 0.50), Color(0.16, 0.26, 0.40), 0.36, 0.62)
	var metal_top := ProceduralMaterials.make_metal_mat("g_mtop", Color(0.62, 0.66, 0.72), Color(0.50, 0.54, 0.58), 0.26, 0.76)
	var car_red := ProceduralMaterials.make_metal_mat("g_redcar", Color(0.80, 0.18, 0.16), Color(0.68, 0.14, 0.12), 0.22, 0.52)
	var truck_blue := ProceduralMaterials.make_metal_mat("g_bluetruck", Color(0.20, 0.46, 0.78), Color(0.16, 0.38, 0.66), 0.26, 0.48)
	var tire_black := ProceduralMaterials.make_noise_pbr("g_tire", Color(0.14, 0.15, 0.17), Color(0.20, 0.21, 0.23), 0.88, 0.0, 0.18, Vector3(1.5, 1.5, 1.5), 3.0)
	var yellow_mat := ProceduralMaterials.make_noise_pbr("g_yellow", Color(0.92, 0.74, 0.18), Color(0.80, 0.62, 0.14), 0.44, 0.1, 0.12, Vector3(0.8, 0.8, 0.8), 1.6)
	var ply_mat := ProceduralMaterials.make_wood_pbr("g_ply", Color(0.70, 0.56, 0.36), Color(0.58, 0.44, 0.26), 0.68)
	var glass_mat := _make_mat(Color(0.22, 0.36, 0.46), 0.12, 0.35)

	_add_visual_box("CautionBay", Vector3(1.2, 0.02, 28.0), Vector3(16.2, 0.01, 0.0), yellow_mat)
	_add_visual_box("GarageFloorStripe", Vector3(26.0, 0.02, 0.6), Vector3(-2.0, 0.01, 3.0), yellow_mat)

	# Vehicle 1: Red Sedan in West-Center (0.42m crawl undercarriage!)
	_add_raised_block("RedCarBody", Vector3(5.8, 1.65, 3.0), Vector3(-9.4, 0.42, -3.0), 0.42, car_red, tire_black,
		[Vector2(-1.95, -1.28), Vector2(1.95, -1.28), Vector2(-1.95, 1.28), Vector2(1.95, 1.28)], Vector2(0.65, 0.38), true)
	_add_static_box("RedCarCabin", Vector3(2.8, 0.90, 2.5), Vector3(-9.6, 2.52, -3.0), car_red)
	_add_vehicle_details(Vector3(-9.4, 0.42, -3.0), 5.8, 3.0, tire_black, metal_top, glass_mat, true)

	# Vehicle 2: Blue Pickup Truck in South-East
	_add_raised_block("PickupChassis", Vector3(6.2, 1.75, 3.2), Vector3(7.5, 0.42, 11.4), 0.42, truck_blue, tire_black,
		[Vector2(-2.1, -1.35), Vector2(2.1, -1.35), Vector2(-2.1, 1.35), Vector2(2.1, 1.35)], Vector2(0.68, 0.40), true)
	_add_static_box("PickupCab", Vector3(2.4, 1.35, 2.8), Vector3(9.4, 2.84, 11.4), truck_blue)
	_add_vehicle_details(Vector3(7.5, 0.42, 11.4), 6.2, 3.2, tire_black, metal_top, glass_mat, false)

	# Hydraulic Car Lift in North-Center
	_add_raised_block("HydraulicLift", Vector3(5.2, 0.25, 3.2), Vector3(1.8, 2.55, -11.8), 2.55, steel_blue, yellow_mat,
		[Vector2(-1.4, 0.0), Vector2(1.4, 0.0)], Vector2(0.55, 0.55), true)
	_add_static_box("CraneBeam", Vector3(5.0, 0.22, 2.2), Vector3(1.8, 4.45, -11.8), yellow_mat)

	# Perimeter Tool Cabinets, Tire Stacks & Extra Parts Rack
	_add_raised_block("WestToolChest", Vector3(2.6, 2.8, 8.8), Vector3(-19.2, 0.42, -11.5), 0.42, car_red, tire_black,
		[Vector2(-0.98, -3.9), Vector2(0.98, -3.9), Vector2(-0.98, 3.9), Vector2(0.98, 3.9)], Vector2(0.30, 0.30), true)
	_add_static_box("WestLoft", Vector3(2.8, 0.22, 6.4), Vector3(-19.2, 3.33, -3.0), metal_top)
	_add_raised_block("SWRack", Vector3(5.6, 3.6, 2.2), Vector3(-16.2, 0.42, 14.8), 0.42, steel_blue, tire_black,
		[Vector2(-2.45, -0.82), Vector2(2.45, -0.82), Vector2(-2.45, 0.82), Vector2(2.45, 0.82)], Vector2(0.30, 0.30), true)
	_add_raised_block("EastPartsRack", Vector3(2.4, 2.8, 6.2), Vector3(16.8, 0.42, 4.2), 0.42, steel_blue, metal_top,
		[Vector2(-0.92, -2.7), Vector2(0.92, -2.7), Vector2(-0.92, 2.7), Vector2(0.92, 2.7)], Vector2(0.28, 0.28), true)

	# Tire Stacks & Oil Drums
	_add_static_cyl("TireStep1", 0.92, 0.92, 0.72, Vector3(-16.0, 0.36, 6.6), tire_black)
	_add_static_cyl("TireStep2", 0.92, 0.92, 1.44, Vector3(-13.6, 0.72, 9.4), tire_black)
	_add_static_cyl("OilDrum1", 0.82, 0.82, 2.20, Vector3(-2.4, 1.10, 10.2), yellow_mat)
	_add_static_cyl("OilDrum2", 0.82, 0.82, 2.20, Vector3(12.6, 1.10, -13.2), car_red)
	_add_static_cyl("OilDrum3", 0.82, 0.82, 2.20, Vector3(17.8, 1.10, 13.4), steel_blue)

	# Mid-Room Workbench Tower (connects to Red Car via Seesaw!)
	_add_raised_block("MidWorkbench", Vector3(2.8, 1.75, 2.8), Vector3(-1.6, 0.42, -3.0), 0.42, ply_mat, steel_blue,
		[Vector2(-1.1, -1.1), Vector2(1.1, -1.1), Vector2(-1.1, 1.1), Vector2(1.1, 1.1)], Vector2(0.26, 0.26), true)

	# Slanted Ramps
	_add_slanted_ramp("PickupRamp", Vector3(-1.6, 0.0, 11.4), Vector3(4.4, 2.17, 11.4), 1.60, 0.16, metal_top)
	_add_slanted_ramp("LiftRamp", Vector3(9.6, 0.0, -11.8), Vector3(4.4, 2.80, -11.8), 1.55, 0.16, ply_mat)
	_add_slanted_ramp("CarLoftRamp", Vector3(-12.3, 2.07, -3.0), Vector3(-17.8, 3.44, -3.0), 1.50, 0.14, ply_mat)

	# Climbables (Rat-only)
	_add_climbable_rope("ChainHoist", Vector3(1.8, 0.0, -9.9), 4.56, Vector3(0.0, 0.0, -1.0), yellow_mat)
	_add_climbable_curtain("HoseWall", Vector3(-20.6, 0.0, 2.8), 3.44, Vector3(1.0, 0.0, 0.0), steel_blue, metal_top)
	_add_climbable_stand("SWRackStand", Vector3(-13.26, 0.0, 14.8), 4.02, Vector3(-1.0, 0.0, 0.0), yellow_mat)
	_add_climbable_stand("CarFrontStand", Vector3(-6.36, 0.0, -3.0), 2.07, Vector3(-1.0, 0.0, 0.0), tire_black)

	# Creative Platforms
	_add_bounce_pad("SpareTirePad", Vector3(-4.75, 0.0, -3.0), Vector3(1.6, 0.36, 1.6), 11.2, 10.2, Color(0.18, 0.18, 0.22))
	_add_bounce_pad("AirJackPad", Vector3(1.8, 2.80, -11.8), Vector3(1.3, 0.34, 1.3), 9.4, 8.6, Color(0.92, 0.45, 0.16))
	_add_seesaw("CrowbarBridge", Vector3(-4.75, 2.12, -3.0), 3.9, 1.35, Color(0.75, 0.78, 0.84))

	# Shop strip lights
	var tube_mat := _make_emissive_mat(Color(0.88, 0.95, 1.0), 1.8)
	for lx in [-9.0, 4.0, 13.0]:
		for lz in [-8.0, 8.0]:
			_add_visual_box("ShopLamp", Vector3(4.2, 0.12, 0.45), Vector3(lx, 6.75, lz), tube_mat)

	rat_spawn_points.assign([
		Vector3(-9.4, 0.05, -3.0), Vector3(-19.2, 0.05, -11.5),
		Vector3(-16.2, 0.05, 14.8), Vector3(7.5, 0.05, 11.4), Vector3(-1.6, 0.05, -3.0),
	])
	cat_patrol_points.assign([
		Vector3(14.5, 0.0, -6.5), Vector3(14.5, 0.0, 4.0), Vector3(2.2, 0.0, 4.5),
		Vector3(-7.5, 0.0, 4.5), Vector3(-15.0, 0.0, 0.8), Vector3(-6.0, 0.0, -11.2),
		Vector3(8.5, 0.0, -7.5), Vector3(6.8, 2.17, 11.4), Vector3(-9.4, 2.07, -3.0),
	])
	rat_cover_points.assign([
		Vector3(-9.4, 0.0, -3.0), Vector3(-19.2, 0.0, -11.5), Vector3(-16.2, 0.0, 14.8),
		Vector3(7.5, 0.0, 11.4), Vector3(-1.6, 0.0, -3.0), Vector3(16.8, 0.0, 4.2),
		Vector3(19.0, 0.0, 13.8), Vector3(1.8, 2.80, -11.8), Vector3(1.8, 4.56, -11.8),
		Vector3(-19.2, 3.44, -3.0), Vector3(-16.2, 4.02, 14.8),
	])


# ==============================================================================
# MAP 4: BACKYARD GARDEN (Outdoor — 42m x 36m)
# ==============================================================================
func _build_garden_map() -> void:
	_build_outdoor_env(
		Color(0.32, 0.62, 0.94), Color(0.84, 0.92, 0.98),
		Color(0.76, 0.86, 0.98), Color(1.0, 0.96, 0.84), 1.45,
		Color(0.82, 0.88, 0.96), Color(0.76, 0.86, 0.96)
	)
	var fence_mat := ProceduralMaterials.make_plank_floor("g_fence", Color(0.58, 0.40, 0.24), Color(0.48, 0.32, 0.18), Color(0.32, 0.20, 0.10), 0.4, 0.72)
	var grass_mat := ProceduralMaterials.make_noise_pbr("g_grass", Color(0.24, 0.54, 0.22), Color(0.34, 0.64, 0.28), 0.88, 0.0, 0.12, Vector3(0.45, 0.45, 0.45), 3.4)
	_build_outdoor_shell(grass_mat, fence_mat, 4.6)

	exit_world_pos = Vector3(20.92, 0.0, 0.0)
	exit_b_world_pos = Vector3(-12.5, 0.0, -17.92)
	exit_b_rot_y = PI * 0.5
	cat_spawn_point = Vector3(-1.5, 0.05, -0.8)

	var planter_mat := ProceduralMaterials.make_brick_mat("gd_planter", Color(0.64, 0.35, 0.23), Color(0.54, 0.29, 0.18), Color(0.68, 0.64, 0.58), 0.65)
	var hedge_mat := ProceduralMaterials.make_noise_pbr("gd_hedge", Color(0.18, 0.46, 0.18), Color(0.28, 0.58, 0.24), 0.88, 0.0, 0.18, Vector3(0.9, 0.9, 0.9), 3.8, FastNoiseLite.TYPE_CELLULAR)
	var bark_mat := ProceduralMaterials.make_wood_pbr("gd_bark", Color(0.40, 0.26, 0.16), Color(0.28, 0.18, 0.11), 0.86)
	var dark_bark := ProceduralMaterials.make_wood_pbr("gd_dbark", Color(0.26, 0.17, 0.11), Color(0.18, 0.11, 0.07), 0.90)
	var stone_mat := ProceduralMaterials.make_noise_pbr("gd_stone", Color(0.68, 0.68, 0.66), Color(0.56, 0.56, 0.54), 0.78, 0.0, 0.10, Vector3(0.6, 0.6, 0.6), 2.8)
	var shed_mat := ProceduralMaterials.make_plank_floor("gd_shed", Color(0.46, 0.64, 0.42), Color(0.38, 0.56, 0.35), Color(0.25, 0.38, 0.24), 0.5, 0.68)
	var vine_mat := ProceduralMaterials.make_noise_pbr("gd_vine", Color(0.24, 0.60, 0.24), Color(0.34, 0.70, 0.30), 0.76, 0.0, 0.16, Vector3(1.1, 1.1, 1.1), 3.0)
	var water_mat := ProceduralMaterials.make_noise_pbr("gd_water", Color(0.18, 0.50, 0.74), Color(0.26, 0.62, 0.84), 0.14, 0.15, 0.08, Vector3(0.5, 0.5, 0.5), 1.6)

	for sx in [-7.0, 0.0, 7.0, 14.0]:
		_add_visual_box("GardenStone", Vector3(2.0, 0.04, 1.6), Vector3(sx, 0.02, 1.2), stone_mat)

	# Giant Oak Tree in NW Quarter + Lush Foliage Canopy
	_add_static_cyl("OakTrunk", 1.45, 1.75, 5.4, Vector3(-11.4, 2.7, -8.4), bark_mat)
	_add_static_box("OakLowBranch", Vector3(5.4, 0.24, 4.2), Vector3(-9.8, 2.45, -8.4), bark_mat)
	_add_static_box("OakHighCanopy", Vector3(5.4, 0.28, 4.8), Vector3(-11.4, 4.35, -8.4), hedge_mat)
	for fpos in [Vector3(-11.4, 6.2, -8.4), Vector3(-13.5, 5.6, -7.0), Vector3(-9.2, 5.7, -9.8), Vector3(-9.8, 5.5, -6.4)]:
		_add_visual_sphere("OakLeafCluster", 2.4, fpos, hedge_mat)

	# Hollow Log tunnel
	_add_raised_block("HollowLog", Vector3(5.2, 1.15, 2.0), Vector3(-11.4, 0.42, 1.0), 0.42, dark_bark, dark_bark,
		[Vector2(-2.15, -0.78), Vector2(2.15, -0.78), Vector2(-2.15, 0.78), Vector2(2.15, 0.78)], Vector2(0.32, 0.26), true)

	# Garden Gazebo in South-East
	_add_raised_block("GazeboDeck", Vector3(6.2, 0.28, 6.2), Vector3(9.5, 0.42, 9.5), 0.42, fence_mat, dark_bark,
		[Vector2(-2.6, -2.6), Vector2(2.6, -2.6), Vector2(-2.6, 2.6), Vector2(2.6, 2.6)], Vector2(0.36, 0.36), true)
	for px in [-2.6, 2.6]:
		for pz in [-2.6, 2.6]:
			_add_static_cyl("GazeboPost", 0.18, 0.18, 2.25, Vector3(9.5 + px, 1.82, 9.5 + pz), fence_mat)
	_add_static_box("GazeboRoof", Vector3(6.8, 0.26, 6.8), Vector3(9.5, 3.05, 9.5), planter_mat)
	_add_visual_cyl("GazeboCap", 0.15, 4.4, 1.4, Vector3(9.5, 3.85, 9.5), planter_mat)

	# Garden Shed in North-East + Extra Garden Bench
	_add_raised_block("GardenShed", Vector3(4.0, 2.2, 3.4), Vector3(14.2, 0.42, -12.2), 0.42, shed_mat, dark_bark,
		[Vector2(-1.65, -1.35), Vector2(1.65, -1.35), Vector2(-1.65, 1.35), Vector2(1.65, 1.35)], Vector2(0.32, 0.32), true)
	_add_raised_block("GardenBench", Vector3(2.2, 0.24, 4.4), Vector3(15.2, 0.42, -2.2), 0.42, fence_mat, stone_mat,
		[Vector2(-0.8, -1.8), Vector2(0.8, -1.8), Vector2(-0.8, 1.8), Vector2(0.8, 1.8)], Vector2(0.28, 0.28), true)

	# Birdbath & Stepping Lilypads in South-West
	_add_visual_box("PondWater", Vector3(7.6, 0.03, 6.4), Vector3(-11.2, 0.015, 10.8), water_mat)
	_add_static_cyl("Lilypad1", 0.85, 0.85, 0.55, Vector3(-13.6, 0.275, 9.4), vine_mat)
	_add_static_cyl("Lilypad2", 0.85, 0.85, 1.05, Vector3(-11.2, 0.525, 11.8), vine_mat)
	_add_static_cyl("BirdbathBasin", 1.40, 1.05, 0.28, Vector3(-8.4, 2.15, 10.0), stone_mat)
	_add_static_cyl("BirdbathPillar", 0.36, 0.50, 2.02, Vector3(-8.4, 1.01, 10.0), stone_mat)

	# Raised Planter Hedges
	_add_raised_block("WestPlanter", Vector3(2.2, 1.8, 9.5), Vector3(-19.2, 0.42, -5.2), 0.42, planter_mat, stone_mat,
		[Vector2(-0.82, -4.2), Vector2(0.82, -4.2), Vector2(-0.82, 4.2), Vector2(0.82, 4.2)], Vector2(0.30, 0.30), true)
	_add_static_box("WestHedgeTop", Vector3(2.3, 0.9, 9.5), Vector3(-19.2, 2.67, -5.2), hedge_mat)
	_add_raised_block("NorthPlanter", Vector3(8.5, 1.8, 2.2), Vector3(-0.8, 0.42, -16.2), 0.42, planter_mat, stone_mat,
		[Vector2(-3.8, -0.82), Vector2(3.8, -0.82), Vector2(-3.8, 0.82), Vector2(3.8, 0.82)], Vector2(0.30, 0.30), true)

	# Mid-North Pergola Tower for Seesaw connection to Oak Branch
	_add_raised_block("NorthArbor", Vector3(2.6, 0.24, 2.6), Vector3(-1.2, 2.33, -8.4), 2.33, fence_mat, bark_mat,
		[Vector2(-1.05, -1.05), Vector2(1.05, -1.05), Vector2(-1.05, 1.05), Vector2(1.05, 1.05)], Vector2(0.24, 0.24), true)

	# Slanted Ramps
	_add_slanted_ramp("OakRamp", Vector3(-1.6, 0.0, -8.4), Vector3(-7.1, 2.57, -8.4), 1.55, 0.16, bark_mat)
	_add_slanted_ramp("GazeboDeckRamp", Vector3(4.2, 0.0, 9.5), Vector3(6.4, 0.70, 9.5), 1.60, 0.14, fence_mat)
	_add_slanted_ramp("ShedRamp", Vector3(6.8, 0.0, -12.2), Vector3(12.2, 2.62, -12.2), 1.55, 0.16, fence_mat)

	# Climbables (Rat-only)
	_add_climbable_curtain("WestIvyWall", Vector3(-20.6, 0.0, 6.5), 3.60, Vector3(1.0, 0.0, 0.0), vine_mat, bark_mat)
	_add_static_box("WestFencePerch", Vector3(1.9, 0.22, 3.6), Vector3(-19.9, 3.49, 6.5), fence_mat)
	_add_climbable_rope("OakVineRope", Vector3(-11.4, 0.0, -6.1), 4.49, Vector3(0.0, 0.0, -1.0), vine_mat)
	_add_climbable_rope("GazeboFlowerRope", Vector3(9.5, 0.0, 6.1), 3.18, Vector3(0.0, 0.0, 1.0), _make_mat(Color(0.82, 0.74, 0.52), 0.85))
	_add_climbable_stand("ShedChainStand", Vector3(16.34, 0.0, -12.2), 2.62, Vector3(-1.0, 0.0, 0.0), stone_mat)

	# Creative Platforms
	_add_bounce_pad("MushroomPad", Vector3(-11.4, 0.0, 4.4), Vector3(1.6, 0.38, 1.6), 11.6, 10.4, Color(0.88, 0.24, 0.22))
	_add_bounce_pad("CompostPad", Vector3(9.5, 0.70, 9.5), Vector3(1.4, 0.34, 1.4), 9.6, 8.8, Color(0.76, 0.48, 0.24))
	_add_seesaw("DriftwoodBridge", Vector3(-4.8, 2.55, -8.4), 4.6, 1.40, Color(0.58, 0.40, 0.24))

	rat_spawn_points.assign([
		Vector3(-19.2, 0.05, -5.2), Vector3(-11.4, 0.05, 1.0),
		Vector3(-0.8, 0.05, -16.2), Vector3(9.5, 0.05, 9.5), Vector3(14.2, 0.05, -12.2),
	])
	cat_patrol_points.assign([
		Vector3(14.0, 0.0, 0.0), Vector3(9.5, 0.70, 9.5), Vector3(2.2, 0.0, 11.5),
		Vector3(-6.0, 0.0, 5.2), Vector3(-6.5, 0.0, -4.5), Vector3(4.5, 0.0, -6.8),
		Vector3(14.5, 0.0, -6.8), Vector3(-9.8, 2.57, -8.4), Vector3(14.2, 2.62, -12.2),
	])
	rat_cover_points.assign([
		Vector3(-19.2, 0.0, -5.2), Vector3(-11.4, 0.0, 1.0), Vector3(-0.8, 0.0, -16.2),
		Vector3(9.5, 0.0, 9.5), Vector3(14.2, 0.0, -12.2), Vector3(18.0, 0.0, -12.2),
		Vector3(15.2, 0.0, -2.2), Vector3(-11.4, 4.49, -8.4), Vector3(9.5, 3.18, 9.5),
		Vector3(-19.9, 3.60, 6.5), Vector3(14.2, 2.62, -12.2),
	])


# ==============================================================================
# MAP 5: ROOFTOP TERRACE (Outdoor Night — 42m x 36m)
# ==============================================================================
func _build_rooftop_map() -> void:
	_build_outdoor_env(
		Color(0.05, 0.08, 0.16), Color(0.16, 0.22, 0.38),
		Color(0.36, 0.42, 0.62), Color(0.76, 0.84, 1.0), 1.18,
		Color(0.46, 0.54, 0.76), Color(0.10, 0.14, 0.24)
	)
	var parapet_mat := ProceduralMaterials.make_noise_pbr("r_parapet", Color(0.44, 0.46, 0.50), Color(0.36, 0.38, 0.42), 0.78, 0.04, 0.09, Vector3(0.45, 0.45, 0.45), 2.4)
	var roof_floor := ProceduralMaterials.make_tile_floor("r_floor", Color(0.30, 0.33, 0.38), Color(0.26, 0.29, 0.34), Color(0.18, 0.20, 0.24), 0.42, 0.70)
	_build_outdoor_shell(roof_floor, parapet_mat, 3.2)

	exit_world_pos = Vector3(20.92, 0.0, -5.0)
	exit_b_world_pos = Vector3(2.5, 0.0, 17.92)
	exit_b_rot_y = -PI * 0.5
	cat_spawn_point = Vector3(-2.5, 0.05, 1.2)

	var hvac_mat := ProceduralMaterials.make_metal_mat("r_hvac", Color(0.58, 0.62, 0.67), Color(0.46, 0.50, 0.56), 0.34, 0.62)
	var deck_mat := ProceduralMaterials.make_plank_floor("r_deck", Color(0.50, 0.35, 0.22), Color(0.40, 0.27, 0.17), Color(0.24, 0.15, 0.09), 0.5, 0.62)
	var steel_dark := ProceduralMaterials.make_metal_mat("r_steel", Color(0.24, 0.26, 0.30), Color(0.18, 0.20, 0.24), 0.40, 0.68)
	var tank_mat := ProceduralMaterials.make_plank_floor("r_tank", Color(0.34, 0.52, 0.66), Color(0.28, 0.44, 0.58), Color(0.18, 0.28, 0.38), 0.55, 0.55)
	var awning_mat := ProceduralMaterials.make_noise_pbr("r_awning", Color(0.84, 0.42, 0.18), Color(0.72, 0.34, 0.14), 0.68, 0.0, 0.16, Vector3(1.2, 1.2, 1.2), 2.0)
	var glass_mat := _make_emissive_mat(Color(0.32, 0.68, 0.86), 0.65)

	# City Skyline Silhouettes outside broadened parapet with lit windows
	var skyline_mat := _make_mat(Color(0.09, 0.12, 0.20), 0.9)
	var win_glow := _make_emissive_mat(Color(1.0, 0.86, 0.54), 1.4)
	for t in [[Vector3(-34, 6, -26), Vector3(10, 26, 10)], [Vector3(34, 8, -28), Vector3(11, 32, 11)],
			  [Vector3(-35, 5, 24), Vector3(9, 22, 12)], [Vector3(35, 7, 26), Vector3(12, 28, 10)],
			  [Vector3(0, 6, -34), Vector3(14, 24, 9)]]:
		_add_visual_box("SkylineTower", t[1], t[0], skyline_mat)
		_add_visual_box("SkylineWin", Vector3(t[1].x * 0.65, 1.2, t[1].z * 0.65), t[0] + Vector3(0, t[1].y * 0.22, 0), win_glow)

	# Twin Water Tower in North-West
	_add_raised_block("WaterTowerDeck", Vector3(4.8, 0.24, 4.8), Vector3(-14.8, 2.61, -11.4), 2.61, deck_mat, steel_dark,
		[Vector2(-1.95, -1.95), Vector2(1.95, -1.95), Vector2(-1.95, 1.95), Vector2(1.95, 1.95)], Vector2(0.34, 0.34), true)
	_add_static_cyl("WaterTank", 1.65, 1.65, 2.40, Vector3(-14.8, 4.05, -11.4), tank_mat)
	_add_visual_cyl("TankRoof", 0.18, 1.85, 0.85, Vector3(-14.8, 5.65, -11.4), steel_dark)
	_add_raised_block("PumpBox", Vector3(2.4, 1.3, 2.4), Vector3(-14.8, 0.42, -11.4), 0.42, hvac_mat, steel_dark,
		[Vector2(-0.92, -0.92), Vector2(0.92, -0.92), Vector2(-0.92, 0.92), Vector2(0.92, 0.92)], Vector2(0.24, 0.24), true)

	# Stepped Terraced HVAC Ducts across South-West -> South-Center
	_add_raised_block("DuctLow", Vector3(6.4, 1.40, 2.6), Vector3(-15.2, 0.42, 10.8), 0.42, hvac_mat, steel_dark,
		[Vector2(-2.8, -1.0), Vector2(2.8, -1.0), Vector2(-2.8, 1.0), Vector2(2.8, 1.0)], Vector2(0.28, 0.28), true)
	_add_raised_block("DuctHigh", Vector3(6.4, 2.20, 2.6), Vector3(-6.2, 0.42, 10.8), 0.42, hvac_mat, steel_dark,
		[Vector2(-2.8, -1.0), Vector2(2.8, -1.0), Vector2(-2.8, 1.0), Vector2(2.8, 1.0)], Vector2(0.28, 0.28), true)
	_add_raised_block("EastACUnit", Vector3(2.4, 1.8, 4.4), Vector3(17.0, 0.42, 1.8), 0.42, hvac_mat, steel_dark,
		[Vector2(-0.92, -1.8), Vector2(0.92, -1.8), Vector2(-0.92, 1.8), Vector2(0.92, 1.8)], Vector2(0.26, 0.26), true)

	# Central Glass Skylight
	_add_static_box("SkylightBase", Vector3(4.4, 0.70, 3.6), Vector3(0.6, 0.35, -2.4), parapet_mat)
	_add_static_box("SkylightGlass", Vector3(3.6, 0.70, 2.8), Vector3(0.6, 1.05, -2.4), glass_mat)

	# North Solar Deck + East Comms Tower
	_add_raised_block("SolarArray", Vector3(4.2, 2.0, 2.8), Vector3(-2.5, 0.42, -10.8), 0.42, steel_dark, hvac_mat,
		[Vector2(-1.7, -1.1), Vector2(1.7, -1.1), Vector2(-1.7, 1.1), Vector2(1.7, 1.1)], Vector2(0.28, 0.28), true)
	_add_raised_block("CommsTower", Vector3(3.2, 3.2, 2.8), Vector3(12.6, 0.42, -12.2), 0.42, hvac_mat, steel_dark,
		[Vector2(-1.25, -1.1), Vector2(1.25, -1.1), Vector2(-1.25, 1.1), Vector2(1.25, 1.1)], Vector2(0.28, 0.28), true)
	_add_visual_cyl("CommsMast", 0.06, 0.14, 2.6, Vector3(12.6, 4.9, -12.2), steel_dark)
	_add_visual_sphere("CommsBeacon", 0.16, Vector3(12.6, 6.25, -12.2), _make_emissive_mat(Color(1.0, 0.22, 0.20), 2.4))

	_add_raised_block("MidBridgeStand", Vector3(2.6, 0.22, 2.6), Vector3(4.2, 2.20, -10.8), 2.20, hvac_mat, steel_dark,
		[Vector2(-1.05, -1.05), Vector2(1.05, -1.05), Vector2(-1.05, 1.05), Vector2(1.05, 1.05)], Vector2(0.22, 0.22), true)

	# South-East Pergola Patio
	_add_static_box("PergolaRoof", Vector3(6.0, 0.22, 5.4), Vector3(11.2, 3.10, 9.4), deck_mat)
	for px in [-2.6, 2.6]:
		for pz in [-2.3, 2.3]:
			_add_static_cyl("PergolaPost", 0.16, 0.16, 3.0, Vector3(11.2 + px, 1.5, 9.4 + pz), deck_mat)
	_add_raised_block("LoungerA", Vector3(2.5, 0.22, 1.2), Vector3(9.6, 0.42, 8.0), 0.42, awning_mat, steel_dark,
		[Vector2(-1.0, -0.45), Vector2(1.0, -0.45), Vector2(-1.0, 0.45), Vector2(1.0, 0.45)], Vector2(0.16, 0.16), true)
	_add_raised_block("LoungerB", Vector3(2.5, 0.22, 1.2), Vector3(9.6, 0.42, 10.8), 0.42, awning_mat, steel_dark,
		[Vector2(-1.0, -0.45), Vector2(1.0, -0.45), Vector2(-1.0, 0.45), Vector2(1.0, 0.45)], Vector2(0.16, 0.16), true)

	# Overhead Rooftop Beam
	_add_static_box("OverheadCrane", Vector3(4.0, 0.22, 2.6), Vector3(-6.2, 4.40, 6.4), steel_dark)

	# Slanted Ramps
	_add_slanted_ramp("DuctLowRamp", Vector3(-19.8, 0.0, 4.5), Vector3(-16.8, 1.82, 9.5), 1.55, 0.16, hvac_mat)
	_add_slanted_ramp("DuctStepRamp", Vector3(-12.0, 1.82, 10.8), Vector3(-9.4, 2.62, 10.8), 1.55, 0.14, hvac_mat)
	_add_slanted_ramp("PergolaRamp", Vector3(2.4, 0.0, 9.4), Vector3(8.2, 3.21, 9.4), 1.55, 0.16, deck_mat)

	# Climbables (Rat-only)
	_add_climbable_stand("WaterTowerLadder", Vector3(-12.26, 0.0, -11.4), 2.85, Vector3(-1.0, 0.0, 0.0), steel_dark)
	_add_climbable_rope("CommsGuyRope", Vector3(10.8, 0.0, -12.2), 3.62, Vector3(1.0, 0.0, 0.0), awning_mat)
	_add_climbable_curtain("PergolaLights", Vector3(11.2, 0.0, 6.55), 3.21, Vector3(0.0, 0.0, 1.0), awning_mat, steel_dark)
	_add_climbable_stand("SkylightPipe", Vector3(-1.74, 0.0, -2.4), 1.40, Vector3(1.0, 0.0, 0.0), hvac_mat)

	# Creative Platforms
	_add_bounce_pad("ExhaustUpdraftPad", Vector3(-6.2, 2.62, 10.8), Vector3(1.45, 0.34, 1.45), 9.6, 8.8, Color(0.24, 0.72, 0.86))
	_add_bounce_pad("PatioSpringPad", Vector3(6.6, 0.0, 2.4), Vector3(1.6, 0.36, 1.6), 11.4, 10.4, Color(0.92, 0.56, 0.22))
	_add_seesaw("ScaffoldingBridge", Vector3(1.25, 2.45, -10.8), 3.6, 1.35, Color(0.68, 0.72, 0.78))

	rat_spawn_points.assign([
		Vector3(-14.8, 0.05, -11.4), Vector3(-15.2, 0.05, 10.8),
		Vector3(-6.2, 0.05, 10.8), Vector3(-2.5, 0.05, -10.8), Vector3(9.6, 0.05, 8.0),
	])
	cat_patrol_points.assign([
		Vector3(15.0, 0.0, -5.0), Vector3(15.0, 0.0, 3.0), Vector3(5.2, 0.0, 3.8),
		Vector3(-6.8, 0.0, 3.8), Vector3(-16.5, 0.0, -3.0), Vector3(-6.8, 0.0, -6.8),
		Vector3(6.8, 0.0, -7.5), Vector3(-15.2, 1.82, 10.8), Vector3(11.2, 3.21, 9.4),
	])
	rat_cover_points.assign([
		Vector3(-14.8, 0.0, -11.4), Vector3(-15.2, 0.0, 10.8), Vector3(-6.2, 0.0, 10.8),
		Vector3(-2.5, 0.0, -10.8), Vector3(12.6, 0.0, -12.2), Vector3(9.6, 0.0, 8.0),
		Vector3(9.6, 0.0, 10.8), Vector3(17.0, 0.0, 1.8), Vector3(-14.8, 2.85, -11.4),
		Vector3(11.2, 3.21, 9.4), Vector3(12.6, 3.62, -12.2), Vector3(-6.2, 4.51, 6.4),
	])


# ==============================================================================
# SHARED BUILDERS, VISUAL DETAILS & PER-MAP CLUTTER / NAV LINKS
# ==============================================================================
func _make_emissive_mat(color: Color, energy: float = 1.4) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.25
	return m


func _build_chair(chair_name: String, base_pos: Vector3, back_z_sign: float, mat: Material, leg_mat: Material) -> void:
	_add_raised_block(chair_name, Vector3(1.05, 0.14, 1.05), Vector3(base_pos.x, 0.42, base_pos.z), 0.42, mat, leg_mat,
		[Vector2(-0.42, -0.42), Vector2(0.42, -0.42), Vector2(-0.42, 0.42), Vector2(0.42, 0.42)], Vector2(0.12, 0.12), true)
	_add_static_box(chair_name + "_Back", Vector3(1.05, 1.1, 0.14),
		Vector3(base_pos.x, 1.11, base_pos.z + back_z_sign * 0.44), mat)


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
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.18
	world_env.environment = env
	add_child(world_env)

	var light_positions := [
		Vector3(-11.0, 6.4, -8.5), Vector3(0.0, 6.4, -8.5), Vector3(11.0, 6.4, -8.5),
		Vector3(-11.0, 6.4, 8.5), Vector3(0.0, 6.4, 8.5), Vector3(11.0, 6.4, 8.5),
	]
	for i in light_positions.size():
		var light := OmniLight3D.new()
		light.position = light_positions[i]
		light.light_color = light_color
		light.light_energy = light_energy
		light.omni_range = 24.0
		light.omni_attenuation = 1.15
		light.shadow_enabled = (i == 0 or i == 4)
		add_child(light)


func _build_outdoor_env(
	sky_top: Color,
	sky_horizon: Color,
	ambient_color: Color,
	sun_color: Color,
	sun_energy: float,
	fill_color: Color,
	fog_color: Color
) -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = sky_top
	sky_mat.sky_horizon_color = sky_horizon
	sky_mat.ground_bottom_color = fog_color.darkened(0.4)
	sky_mat.ground_horizon_color = sky_horizon
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient_color
	env.ambient_light_energy = 0.76
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.48
	env.glow_bloom = 0.22
	env.fog_enabled = true
	env.fog_light_color = fog_color
	env.fog_density = 0.008
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.light_color = sun_color
	sun.light_energy = sun_energy
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 68.0
	sun.rotation_degrees = Vector3(-50.0, 34.0, 0.0)
	add_child(sun)

	var fill := OmniLight3D.new()
	fill.position = Vector3(0.0, 12.0, 0.0)
	fill.light_color = fill_color
	fill.light_energy = 1.15
	fill.omni_range = 44.0
	add_child(fill)


func _build_indoor_shell(floor_mat: Material, wall_mat: Material, trim_mat: Material) -> void:
	var w := ARENA_HALF_W * 2.0
	var d := ARENA_HALF_D * 2.0
	_add_static_box("Floor", Vector3(w + 0.4, 0.4, d + 0.4), Vector3(0.0, -0.2, 0.0), floor_mat)
	_add_static_box("WallNorth", Vector3(w + 1.2, 7.2, 0.6), Vector3(0.0, 3.6, -(ARENA_HALF_D + 0.3)), wall_mat)
	_add_static_box("WallSouth", Vector3(w + 1.2, 7.2, 0.6), Vector3(0.0, 3.6, ARENA_HALF_D + 0.3), wall_mat)
	_add_static_box("WallWest", Vector3(0.6, 7.2, d), Vector3(-(ARENA_HALF_W + 0.3), 3.6, 0.0), wall_mat)
	_add_static_box("WallEast", Vector3(0.6, 7.2, d), Vector3(ARENA_HALF_W + 0.3, 3.6, 0.0), wall_mat)

	# Visual baseboards & ceiling beams (non-colliding so navmesh stays clean)
	_add_visual_box("BaseNorth", Vector3(w, 0.28, 0.08), Vector3(0.0, 0.14, -ARENA_HALF_D + 0.04), trim_mat)
	_add_visual_box("BaseSouth", Vector3(w, 0.28, 0.08), Vector3(0.0, 0.14, ARENA_HALF_D - 0.04), trim_mat)
	_add_visual_box("BaseWest", Vector3(0.08, 0.28, d), Vector3(-ARENA_HALF_W + 0.04, 0.14, 0.0), trim_mat)
	_add_visual_box("BaseEast", Vector3(0.08, 0.28, d), Vector3(ARENA_HALF_W - 0.04, 0.14, 0.0), trim_mat)
	for bx in [-12.0, 0.0, 12.0]:
		_add_visual_box("CeilingBeam", Vector3(0.48, 0.42, d), Vector3(bx, 6.95, 0.0), trim_mat)

	var ceiling := _add_static_box("Ceiling", Vector3(w + 1.2, 0.4, d + 0.6), Vector3(0.0, 7.4, 0.0), wall_mat)
	for child in ceiling.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_outdoor_shell(floor_mat: Material, fence_mat: Material, wall_h: float) -> void:
	var w := ARENA_HALF_W * 2.0
	var d := ARENA_HALF_D * 2.0
	_add_static_box("Floor", Vector3(w + 0.4, 0.4, d + 0.4), Vector3(0.0, -0.2, 0.0), floor_mat)
	_add_static_box("WallNorth", Vector3(w + 1.2, wall_h, 0.6), Vector3(0.0, wall_h * 0.5, -(ARENA_HALF_D + 0.3)), fence_mat)
	_add_static_box("WallSouth", Vector3(w + 1.2, wall_h, 0.6), Vector3(0.0, wall_h * 0.5, ARENA_HALF_D + 0.3), fence_mat)
	_add_static_box("WallWest", Vector3(0.6, wall_h, d), Vector3(-(ARENA_HALF_W + 0.3), wall_h * 0.5, 0.0), fence_mat)
	_add_static_box("WallEast", Vector3(0.6, wall_h, d), Vector3(ARENA_HALF_W + 0.3, wall_h * 0.5, 0.0), fence_mat)

	_add_invisible_barrier(Vector3(w + 1.2, 6.0, 0.6), Vector3(0.0, wall_h + 3.0, -(ARENA_HALF_D + 0.3)))
	_add_invisible_barrier(Vector3(w + 1.2, 6.0, 0.6), Vector3(0.0, wall_h + 3.0, ARENA_HALF_D + 0.3))
	_add_invisible_barrier(Vector3(0.6, 6.0, d), Vector3(-(ARENA_HALF_W + 0.3), wall_h + 3.0, 0.0))
	_add_invisible_barrier(Vector3(0.6, 6.0, d), Vector3(ARENA_HALF_W + 0.3, wall_h + 3.0, 0.0))


func _add_pendant_lamps(positions: Array, metal_mat: Material, bulb_color: Color) -> void:
	var bulb_mat := _make_emissive_mat(bulb_color, 1.8)
	for p: Vector3 in positions:
		_add_visual_cyl("LampCord", 0.025, 0.025, 1.3, p + Vector3(0.0, 0.65, 0.0), metal_mat)
		_add_visual_cyl("LampShade", 0.22, 0.52, 0.34, p, metal_mat)
		_add_visual_sphere("LampBulb", 0.16, p + Vector3(0.0, -0.14, 0.0), bulb_mat)


func _add_wall_window(pos: Vector3, size: Vector3, frame_mat: Material, glow_color: Color) -> void:
	_add_visual_box("WinFrame", size + Vector3(0.04, 0.22, 0.22), pos, frame_mat)
	_add_visual_box("WinGlass", size, pos + Vector3(0.04, 0.0, 0.0), _make_emissive_mat(glow_color, 0.85))


func _add_wall_painting(pos: Vector3, size: Vector3, frame_mat: Material, art_color: Color) -> void:
	_add_visual_box("ArtFrame", size + Vector3(0.04, 0.22, 0.22), pos, frame_mat)
	_add_visual_box("ArtCanvas", size, pos, _make_mat(art_color, 0.72))


func _add_bookshelf_rows(base_pos: Vector3, length_z: float, start_y: float) -> void:
	var book_colors := [
		Color(0.64, 0.18, 0.16), Color(0.18, 0.36, 0.56), Color(0.24, 0.48, 0.26),
		Color(0.74, 0.56, 0.18), Color(0.46, 0.24, 0.42),
	]
	var mats: Array[StandardMaterial3D] = []
	for c in book_colors:
		mats.append(_make_mat(c, 0.68))
	for row_y in [start_y, start_y + 1.15]:
		var z := -length_z * 0.44
		var idx := 0
		while z < length_z * 0.44:
			_add_visual_box("ShelfBook", Vector3(2.08, 0.64, 0.44), Vector3(base_pos.x, row_y, base_pos.z + z), mats[idx % mats.size()])
			z += 0.56
			idx += 1


func _add_vehicle_details(base_pos: Vector3, length_x: float, width_z: float, tire_mat: Material, rim_mat: Material, glass_mat: Material, is_sedan: bool) -> void:
	for sx in [-length_x * 0.33, length_x * 0.33]:
		for sz in [-width_z * 0.49, width_z * 0.49]:
			var wheel_pos := Vector3(base_pos.x + sx, 0.54, base_pos.z + sz)
			var wmi := MeshInstance3D.new()
			var wcyl := CylinderMesh.new()
			wcyl.top_radius = 0.54
			wcyl.bottom_radius = 0.54
			wcyl.height = 0.32
			wcyl.radial_segments = 24
			wmi.mesh = wcyl
			wmi.rotation.x = PI * 0.5
			wmi.position = wheel_pos
			wmi.material_override = tire_mat
			_decor_root.add_child(wmi)

			var rmi := MeshInstance3D.new()
			var rcyl := CylinderMesh.new()
			rcyl.top_radius = 0.30
			rcyl.bottom_radius = 0.30
			rcyl.height = 0.34
			rcyl.radial_segments = 16
			rmi.mesh = rcyl
			rmi.rotation.x = PI * 0.5
			rmi.position = wheel_pos
			rmi.material_override = rim_mat
			_decor_root.add_child(rmi)

	var head_mat := _make_emissive_mat(Color(1.0, 0.94, 0.72), 1.6)
	var tail_mat := _make_emissive_mat(Color(0.95, 0.16, 0.14), 1.4)
	for sz in [-width_z * 0.34, width_z * 0.34]:
		_add_visual_box("Headlight", Vector3(0.08, 0.24, 0.36), Vector3(base_pos.x + length_x * 0.5 + 0.02, 1.25, base_pos.z + sz), head_mat)
		_add_visual_box("Taillight", Vector3(0.08, 0.24, 0.36), Vector3(base_pos.x - length_x * 0.5 - 0.02, 1.25, base_pos.z + sz), tail_mat)
	if is_sedan:
		_add_visual_box("SedanGlass", Vector3(2.86, 0.58, 2.25), Vector3(base_pos.x - 0.2, 2.54, base_pos.z), glass_mat)
	else:
		_add_visual_box("TruckGlass", Vector3(2.46, 0.72, 2.56), Vector3(base_pos.x + 1.9, 2.94, base_pos.z), glass_mat)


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


func _add_visual_cyl(node_name: String, top_r: float, bottom_r: float, height: float, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bottom_r
	cm.height = height
	cm.radial_segments = 24
	mi.mesh = cm
	mi.position = pos
	mi.material_override = mat
	_decor_root.add_child(mi)


func _add_visual_sphere(node_name: String, radius: float, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 20
	sm.rings = 12
	mi.mesh = sm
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
	leg_footprint: Vector2,
	round_legs: bool = false
) -> void:
	var body_center := Vector3(body_bottom_pos.x, body_bottom_pos.y + body_size.y * 0.5, body_bottom_pos.z)
	_add_static_box(block_name, body_size, body_center, body_mat)
	for i in leg_offsets.size():
		var off: Vector2 = leg_offsets[i]
		var leg_center := Vector3(body_bottom_pos.x + off.x, leg_height * 0.5, body_bottom_pos.z + off.y)
		if round_legs:
			var r := maxf(leg_footprint.x, leg_footprint.y) * 0.5
			_add_static_cyl("%s_Leg%d" % [block_name, i], r, r, leg_height, leg_center, leg_mat)
		else:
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
	cm.radial_segments = 28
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
	rc.radial_segments = 16
	rod.mesh = rc
	rod.rotation.z = PI * 0.5
	rod.position = Vector3(0.0, height + 0.15, 0.0)
	rod.material_override = rod_mat
	root.add_child(rod)

	for i in 5:
		var pleat := MeshInstance3D.new()
		var pc := CylinderMesh.new()
		pc.top_radius = 0.22
		pc.bottom_radius = 0.25
		pc.height = height
		pc.radial_segments = 14
		pleat.mesh = pc
		pleat.scale = Vector3(1.0, 1.0, 0.36)
		pleat.position = Vector3(-0.88 + float(i) * 0.44, height * 0.5, -0.05 if (i % 2 == 0) else 0.03)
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
	cyl.radial_segments = 16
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
		sph.radial_segments = 14
		sph.rings = 8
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
		rm.radial_segments = 14
		rail.mesh = rm
		rail.position = side_dir * s + Vector3(0.0, height * 0.5, 0.0)
		rail.material_override = mat
		root.add_child(rail)

	var rung_count := int(height / 0.45)
	for r in rung_count:
		var rung := MeshInstance3D.new()
		var rc := CylinderMesh.new()
		rc.top_radius = 0.032
		rc.bottom_radius = 0.032
		rc.height = 0.54
		rc.radial_segments = 12
		rung.mesh = rc
		rung.position = Vector3(0.0, 0.35 + float(r) * 0.45, 0.0)
		rung.rotation = Vector3(0.0, atan2(-face_dir.x, -face_dir.z), PI * 0.5)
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
				[ClutterProp.PropKind.BOOK, Vector3(13.5, 0.12, 3.8), Color(0.62, 0.22, 0.20)],
				[ClutterProp.PropKind.BOOK, Vector3(6.8, 0.12, 2.2), Color(0.22, 0.38, 0.64)],
				[ClutterProp.PropKind.CUP, Vector3(10.2, 0.22, -3.8), Color(0.76, 0.62, 0.26)],
				[ClutterProp.PropKind.MARBLE, Vector3(-10.2, 0.16, -1.8), Color(0.28, 0.72, 0.48)],
				[ClutterProp.PropKind.MARBLE, Vector3(-10.6, 0.16, -1.3), Color(0.88, 0.64, 0.22)],
				[ClutterProp.PropKind.BOOK, Vector3(-3.0, 0.12, 5.6), Color(0.36, 0.52, 0.30)],
				[ClutterProp.PropKind.CUP, Vector3(13.8, 0.22, 10.8), Color(0.42, 0.26, 0.18)],
				[ClutterProp.PropKind.BALL, Vector3(0.8, 0.26, -5.2), Color(0.68, 0.24, 0.28)],
				[ClutterProp.PropKind.BOOK, Vector3(12.2, 0.12, -7.2), Color(0.54, 0.20, 0.36)],
				[ClutterProp.PropKind.CUP, Vector3(-11.2, 0.22, 7.6), Color(0.84, 0.70, 0.32)],
			]
		"garage":
			clutter_defs = [
				[ClutterProp.PropKind.BALL, Vector3(12.8, 0.26, -3.0), Color(0.88, 0.76, 0.18)],
				[ClutterProp.PropKind.BALL, Vector3(4.8, 0.26, 6.4), Color(0.85, 0.32, 0.18)],
				[ClutterProp.PropKind.CUP, Vector3(14.0, 0.22, -9.2), Color(0.22, 0.38, 0.58)],
				[ClutterProp.PropKind.UTENSIL, Vector3(-3.8, 0.08, 4.2), Color(0.68, 0.72, 0.78)],
				[ClutterProp.PropKind.UTENSIL, Vector3(-12.2, 0.08, 2.8), Color(0.68, 0.72, 0.78)],
				[ClutterProp.PropKind.MARBLE, Vector3(7.5, 0.16, -5.2), Color(0.74, 0.76, 0.80)],
				[ClutterProp.PropKind.MARBLE, Vector3(8.1, 0.16, -4.8), Color(0.74, 0.76, 0.80)],
				[ClutterProp.PropKind.CUP, Vector3(0.8, 0.22, 13.8), Color(0.82, 0.24, 0.20)],
				[ClutterProp.PropKind.UTENSIL, Vector3(11.4, 0.08, 2.0), Color(0.70, 0.74, 0.78)],
				[ClutterProp.PropKind.BALL, Vector3(-9.0, 0.26, 12.2), Color(0.24, 0.58, 0.86)],
			]
		"garden":
			clutter_defs = [
				[ClutterProp.PropKind.BALL, Vector3(3.4, 0.26, 4.2), Color(0.88, 0.30, 0.24)],
				[ClutterProp.PropKind.BALL, Vector3(-4.5, 0.26, -2.8), Color(0.95, 0.78, 0.22)],
				[ClutterProp.PropKind.CUP, Vector3(12.8, 0.22, -3.4), Color(0.68, 0.36, 0.22)],
				[ClutterProp.PropKind.CUP, Vector3(2.2, 0.22, 13.2), Color(0.68, 0.36, 0.22)],
				[ClutterProp.PropKind.MARBLE, Vector3(7.8, 0.16, -3.0), Color(0.62, 0.65, 0.66)],
				[ClutterProp.PropKind.MARBLE, Vector3(8.4, 0.16, -2.6), Color(0.45, 0.68, 0.42)],
				[ClutterProp.PropKind.UTENSIL, Vector3(-5.8, 0.08, 6.8), Color(0.68, 0.48, 0.28)],
				[ClutterProp.PropKind.BALL, Vector3(14.0, 0.26, 3.8), Color(0.32, 0.78, 0.44)],
				[ClutterProp.PropKind.CUP, Vector3(-14.5, 0.22, -9.8), Color(0.78, 0.46, 0.28)],
			]
		"rooftop":
			clutter_defs = [
				[ClutterProp.PropKind.CUP, Vector3(14.2, 0.22, -2.2), Color(0.82, 0.22, 0.24)],
				[ClutterProp.PropKind.CUP, Vector3(6.4, 0.22, -3.8), Color(0.24, 0.56, 0.86)],
				[ClutterProp.PropKind.BALL, Vector3(3.8, 0.26, 5.6), Color(0.92, 0.60, 0.20)],
				[ClutterProp.PropKind.UTENSIL, Vector3(-9.4, 0.08, 3.6), Color(0.70, 0.74, 0.78)],
				[ClutterProp.PropKind.UTENSIL, Vector3(13.8, 0.08, 3.2), Color(0.70, 0.74, 0.78)],
				[ClutterProp.PropKind.MARBLE, Vector3(-6.8, 0.16, -6.8), Color(0.55, 0.78, 0.92)],
				[ClutterProp.PropKind.MARBLE, Vector3(-6.2, 0.16, -6.2), Color(0.92, 0.82, 0.32)],
				[ClutterProp.PropKind.CUP, Vector3(-14.2, 0.22, 2.0), Color(0.84, 0.42, 0.18)],
				[ClutterProp.PropKind.BALL, Vector3(6.8, 0.26, -14.2), Color(0.36, 0.72, 0.92)],
			]
		_:
			clutter_defs = [
				[ClutterProp.PropKind.CUP, Vector3(12.8, 0.22, -3.8), Color(0.85, 0.28, 0.22)],
				[ClutterProp.PropKind.CUP, Vector3(12.4, 0.22, 4.2), Color(0.24, 0.56, 0.84)],
				[ClutterProp.PropKind.MARBLE, Vector3(6.4, 0.16, -4.2), Color(0.25, 0.82, 0.55)],
				[ClutterProp.PropKind.MARBLE, Vector3(7.0, 0.16, -3.8), Color(0.95, 0.78, 0.22)],
				[ClutterProp.PropKind.MARBLE, Vector3(6.6, 0.16, -4.6), Color(0.78, 0.35, 0.88)],
				[ClutterProp.PropKind.UTENSIL, Vector3(1.8, 0.08, 5.4), Color(0.75, 0.78, 0.82)],
				[ClutterProp.PropKind.UTENSIL, Vector3(-7.8, 0.08, 3.6), Color(0.75, 0.78, 0.82)],
				[ClutterProp.PropKind.CUP, Vector3(-13.2, 0.22, -6.8), Color(0.92, 0.62, 0.20)],
				[ClutterProp.PropKind.MARBLE, Vector3(-4.5, 0.16, -9.8), Color(0.30, 0.75, 0.92)],
				[ClutterProp.PropKind.CUP, Vector3(15.6, 0.22, 9.2), Color(0.85, 0.28, 0.22)],
				[ClutterProp.PropKind.UTENSIL, Vector3(14.0, 0.08, -9.6), Color(0.75, 0.78, 0.82)],
				[ClutterProp.PropKind.MARBLE, Vector3(-14.2, 0.16, 11.2), Color(0.95, 0.78, 0.22)],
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
			_add_nav_link(cat_nav_map, Vector3(3.0, 0.0, 3.0), Vector3(3.0, 4.26, 0.4), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(3.0, 0.0, 11.4), Vector3(3.0, 1.84, 8.8), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(4.2, 1.84, 8.8), Vector3(10.2, 1.85, 8.8), "jump", true)
			_add_nav_link(rat_nav_map, Vector3(8.0, 0.0, 17.1), Vector3(8.0, 3.80, 16.9), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(3.0, 0.0, 2.3), Vector3(3.0, 4.26, 0.8), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-5.4, 0.0, -5.8), Vector3(-6.8, 4.62, -5.8), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-14.1, 0.0, -4.8), Vector3(-15.5, 4.62, -4.8), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(3.0, 0.0, -5.5), Vector3(3.0, 0.65, -6.6), "jump", true)
			_add_nav_link(rat_nav_map, Vector3(3.0, 0.65, -6.6), Vector3(4.5, 1.35, -8.0), "jump", true)
		"garage":
			_add_nav_link(cat_nav_map, Vector3(-9.4, 0.0, 0.2), Vector3(-9.4, 2.07, -3.0), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(-7.0, 2.07, -3.0), Vector3(-1.6, 2.17, -3.0), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(1.8, 2.80, -11.8), Vector3(1.8, 4.56, -11.8), "jump", true)
			_add_nav_link(rat_nav_map, Vector3(1.8, 0.0, -9.6), Vector3(1.8, 2.80, -11.4), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(1.8, 2.80, -10.5), Vector3(1.8, 4.56, -11.4), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-20.1, 0.0, 2.8), Vector3(-19.2, 3.44, 2.8), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-13.0, 0.0, 14.8), Vector3(-15.2, 4.02, 14.8), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-6.1, 0.0, -3.0), Vector3(-7.5, 2.07, -3.0), "climb", true)
		"garden":
			_add_nav_link(cat_nav_map, Vector3(9.5, 0.70, 9.5), Vector3(9.5, 3.18, 9.5), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(-8.2, 2.57, -8.4), Vector3(-1.2, 2.57, -8.4), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(-9.8, 2.57, -8.4), Vector3(-11.4, 4.49, -8.4), "jump", true)
			_add_nav_link(rat_nav_map, Vector3(-20.1, 0.0, 6.5), Vector3(-19.8, 3.60, 6.5), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-11.4, 0.0, -5.8), Vector3(-11.4, 4.49, -7.2), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(9.5, 0.0, 5.8), Vector3(9.5, 3.18, 8.2), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(16.6, 0.0, -12.2), Vector3(14.6, 2.62, -12.2), "climb", true)
		"rooftop":
			_add_nav_link(cat_nav_map, Vector3(-6.2, 2.62, 10.8), Vector3(-6.2, 4.51, 6.4), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(-2.5, 2.42, -10.8), Vector3(4.2, 2.42, -10.8), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(4.2, 2.42, -10.8), Vector3(12.6, 3.62, -12.2), "jump", true)
			_add_nav_link(rat_nav_map, Vector3(-12.0, 0.0, -11.4), Vector3(-14.0, 2.85, -11.4), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(10.5, 0.0, -12.2), Vector3(12.2, 3.62, -12.2), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(11.2, 0.0, 6.2), Vector3(11.2, 3.21, 8.2), "climb", true)
		_:
			_add_nav_link(cat_nav_map, Vector3(1.8, 0.0, 0.0), Vector3(0.2, 2.65, 0.0), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(-2.5, 0.0, -12.5), Vector3(-2.5, 2.76, -16.0), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(0.4, 2.65, 0.0), Vector3(5.6, 2.55, 0.0), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(-2.2, 2.65, 0.0), Vector3(-2.2, 4.25, 0.0), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(16.0, 0.0, 14.8), Vector3(18.6, 2.37, 15.6), "jump", true)
			_add_nav_link(cat_nav_map, Vector3(18.6, 2.37, 15.6), Vector3(19.4, 3.72, 9.0), "jump", true)

			_add_nav_link(rat_nav_map, Vector3(-20.1, 0.0, -15.0), Vector3(-19.8, 4.40, -15.0), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-2.2, 0.0, 2.3), Vector3(-2.2, 2.65, 1.2), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-2.2, 2.65, 1.6), Vector3(-2.2, 4.25, 0.6), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-6.4, 0.0, 16.4), Vector3(-8.0, 4.62, 16.4), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(2.4, 0.0, 7.2), Vector3(3.6, 2.37, 8.6), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(16.9, 0.0, -15.2), Vector3(18.6, 5.12, -15.2), "climb", true)
			_add_nav_link(rat_nav_map, Vector3(-8.4, 0.0, -3.5), Vector3(-7.4, 0.70, -3.5), "jump", true)
			_add_nav_link(rat_nav_map, Vector3(-7.4, 0.70, -3.5), Vector3(-7.2, 1.40, -1.2), "jump", true)


func _add_nav_link(nav_map: RID, start_pt: Vector3, end_pt: Vector3, link_type: String, bidir: bool) -> void:
	var link := NavigationLink3D.new()
	link.set_navigation_map(nav_map)
	link.start_position = start_pt
	link.end_position = end_pt
	link.bidirectional = bidir
	link.set_meta(&"link_type", link_type)
	add_child(link)
