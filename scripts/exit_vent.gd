class_name ExitVent
extends Node3D

const ProceduralMaterials := preload("res://scripts/procedural_materials.gd")

signal vent_unlocked(by_chewing: bool)
signal rat_escaped
signal chew_noise_emitted(world_pos: Vector3, radius: float)

const CHEW_DURATION := 4.5
const CHEW_PING_INTERVAL := 0.75

var vent_label: String = "Exit"
var is_open: bool = false
var chew_progress: float = 0.0
var rat_in_chew_zone: bool = false
var _rats_in_chew_zone: Array[Node] = []

var _chew_ping_timer: float = 0.0
var _cover_node: Node3D
var _portal_mat: StandardMaterial3D
var _beacon_light: OmniLight3D
var _escape_area: Area3D
var _chew_area: Area3D


func _ready() -> void:
	if has_node("VentCover") and has_node("Portal"):
		_cover_node = $VentCover as Node3D
		var portal := $Portal as MeshInstance3D
		if portal.material_override is StandardMaterial3D:
			_portal_mat = (portal.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		else:
			_portal_mat = StandardMaterial3D.new()
			_portal_mat.emission_enabled = true
			_portal_mat.emission_energy_multiplier = 2.4
		portal.material_override = _portal_mat
		_beacon_light = get_node_or_null("BeaconLight") as OmniLight3D
		_chew_area = get_node_or_null("ChewArea") as Area3D
		_escape_area = get_node_or_null("EscapeArea") as Area3D
		if _chew_area != null:
			if not _chew_area.body_entered.is_connected(_on_chew_body_entered):
				_chew_area.body_entered.connect(_on_chew_body_entered)
			if not _chew_area.body_exited.is_connected(_on_chew_body_exited):
				_chew_area.body_exited.connect(_on_chew_body_exited)
		if _escape_area != null and not _escape_area.body_entered.is_connected(_on_escape_body_entered):
			_escape_area.body_entered.connect(_on_escape_body_entered)
	else:
		_build_visuals()
		_build_areas()
	_update_visual_state()


func reset_vent() -> void:
	is_open = false
	chew_progress = 0.0
	_chew_ping_timer = 0.0
	rat_in_chew_zone = false
	_rats_in_chew_zone.clear()
	if _cover_node:
		_cover_node.visible = true
	_update_visual_state()


func get_chew_ratio() -> float:
	return clampf(chew_progress / CHEW_DURATION, 0.0, 1.0)


func get_interior_approach_pos() -> Vector3:
	return to_global(Vector3(-0.85, 0.0, 0.0))


func get_escape_target_pos() -> Vector3:
	return to_global(Vector3(-0.30, 0.0, 0.0))


func add_chew_progress(delta: float, emit_noise: bool = true) -> void:
	if is_open:
		return
	chew_progress = minf(chew_progress + delta, CHEW_DURATION)
	if emit_noise:
		_chew_ping_timer += delta
		if _chew_ping_timer >= CHEW_PING_INTERVAL:
			_chew_ping_timer = 0.0
			chew_noise_emitted.emit(to_global(Vector3(-0.7, 0.25, 0.0)), 9.5)

	if chew_progress >= CHEW_DURATION:
		unlock(emit_noise)


func unlock(by_chewing: bool) -> void:
	if is_open:
		return
	is_open = true
	chew_progress = CHEW_DURATION
	if _cover_node:
		_cover_node.visible = false
	_update_visual_state()
	vent_unlocked.emit(by_chewing)

	# If a free rat is already standing in the escape trigger when it opens, trigger escape immediately.
	if _escape_area:
		for body in _escape_area.get_overlapping_bodies():
			if body.is_in_group(&"rat") and not bool(body.get("is_trapped")):
				rat_escaped.emit()
				break


func is_rat_in_chew_zone(rat_node: Node) -> bool:
	return _rats_in_chew_zone.has(rat_node)


func apply_network_state(chew_ratio: float, open_state: bool) -> void:
	chew_progress = clampf(chew_ratio, 0.0, 1.0) * CHEW_DURATION
	if open_state != is_open:
		is_open = open_state
		if _cover_node:
			_cover_node.visible = not is_open
		_update_visual_state()


func _build_visuals() -> void:
	var frame_mat := ProceduralMaterials.make_metal_mat("vent_frame", Color(0.24, 0.27, 0.32), Color(0.18, 0.21, 0.26), 0.34, 0.65)
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.46, 0.50, 0.56)
	trim_mat.metallic = 0.78
	trim_mat.roughness = 0.28

	# Outer beveled frame bars & sill (vent faces -X toward the room interior)
	_add_box("TopBar", Vector3(0.28, 0.16, 1.94), Vector3(0.0, 1.26, 0.0), frame_mat)
	_add_box("TopHood", Vector3(0.36, 0.08, 1.98), Vector3(-0.08, 1.36, 0.0), trim_mat)
	_add_box("BottomSill", Vector3(0.26, 0.06, 1.92), Vector3(-0.02, 0.03, 0.0), frame_mat)
	_add_box("LeftBar", Vector3(0.28, 1.34, 0.16), Vector3(0.0, 0.67, -0.89), frame_mat)
	_add_box("RightBar", Vector3(0.28, 1.34, 0.16), Vector3(0.0, 0.67, 0.89), frame_mat)

	# Corner rivets/bolts
	for ry in [0.16, 1.20]:
		for rz in [-0.89, 0.89]:
			var bolt := MeshInstance3D.new()
			var bc := CylinderMesh.new()
			bc.top_radius = 0.028
			bc.bottom_radius = 0.028
			bc.height = 0.05
			bc.radial_segments = 10
			bolt.mesh = bc
			bolt.rotation.z = PI * 0.5
			bolt.position = Vector3(-0.145, ry, rz)
			bolt.material_override = trim_mat
			add_child(bolt)

	# Glowing portal inside vent + recessed duct tunnel ring
	var portal := MeshInstance3D.new()
	var portal_box := BoxMesh.new()
	portal_box.size = Vector3(0.08, 1.16, 1.62)
	portal.mesh = portal_box
	portal.position = Vector3(0.06, 0.62, 0.0)
	_portal_mat = StandardMaterial3D.new()
	_portal_mat.emission_enabled = true
	_portal_mat.emission_energy_multiplier = 2.4
	portal.material_override = _portal_mat
	add_child(portal)

	# Chewable vent grate cover (cylindrical jail/cage bars + cross brace)
	_cover_node = Node3D.new()
	_cover_node.name = "VentCover"
	add_child(_cover_node)

	var grate_mat := ProceduralMaterials.make_metal_mat("vent_grate", Color(0.56, 0.36, 0.20), Color(0.42, 0.26, 0.14), 0.44, 0.45)

	for i in 4:
		var slat := MeshInstance3D.new()
		var scyl := CylinderMesh.new()
		scyl.top_radius = 0.028
		scyl.bottom_radius = 0.028
		scyl.height = 1.62
		scyl.radial_segments = 12
		slat.mesh = scyl
		slat.rotation.x = PI * 0.5
		slat.position = Vector3(-0.08, 0.22 + float(i) * 0.28, 0.0)
		slat.material_override = grate_mat
		_cover_node.add_child(slat)

	for j in 5:
		var vbar := MeshInstance3D.new()
		var vcyl := CylinderMesh.new()
		vcyl.top_radius = 0.032
		vcyl.bottom_radius = 0.032
		vcyl.height = 1.18
		vcyl.radial_segments = 12
		vbar.mesh = vcyl
		vbar.position = Vector3(-0.08, 0.62, -0.60 + float(j) * 0.30)
		vbar.material_override = grate_mat
		_cover_node.add_child(vbar)

	# Beacon housing + overhead exit beacon light
	var lamp_hood := MeshInstance3D.new()
	var lc := CylinderMesh.new()
	lc.top_radius = 0.08
	lc.bottom_radius = 0.16
	lc.height = 0.12
	lc.radial_segments = 16
	lamp_hood.mesh = lc
	lamp_hood.position = Vector3(-0.18, 1.48, 0.0)
	lamp_hood.material_override = trim_mat
	add_child(lamp_hood)

	_beacon_light = OmniLight3D.new()
	_beacon_light.position = Vector3(-0.85, 1.85, 0.0)
	_beacon_light.omni_range = 7.5
	_beacon_light.light_energy = 1.8
	add_child(_beacon_light)


func _build_areas() -> void:
	_chew_area = Area3D.new()
	_chew_area.collision_layer = 32 # Layer 6: Interactable
	_chew_area.collision_mask = 2 # Layer 2: Rat
	_chew_area.position = Vector3(-0.85, 0.45, 0.0)
	var chew_col := CollisionShape3D.new()
	var chew_shape := SphereShape3D.new()
	chew_shape.radius = 1.75
	chew_col.shape = chew_shape
	_chew_area.add_child(chew_col)
	_chew_area.body_entered.connect(_on_chew_body_entered)
	_chew_area.body_exited.connect(_on_chew_body_exited)
	add_child(_chew_area)

	_escape_area = Area3D.new()
	_escape_area.collision_layer = 32
	_escape_area.collision_mask = 2
	_escape_area.position = Vector3(-0.42, 0.55, 0.0)
	var esc_col := CollisionShape3D.new()
	var esc_shape := BoxShape3D.new()
	esc_shape.size = Vector3(0.95, 1.1, 1.5)
	esc_col.shape = esc_shape
	_escape_area.add_child(esc_col)
	_escape_area.body_entered.connect(_on_escape_body_entered)
	add_child(_escape_area)


func _add_box(node_name: String, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	add_child(mi)


func _update_visual_state() -> void:
	if is_open:
		var green := Color(0.18, 0.95, 0.42)
		_portal_mat.albedo_color = green
		_portal_mat.emission = green
		_beacon_light.light_color = green
		_beacon_light.light_energy = 2.6
	else:
		var amber := Color(0.95, 0.32, 0.16)
		_portal_mat.albedo_color = amber
		_portal_mat.emission = amber
		_beacon_light.light_color = amber
		_beacon_light.light_energy = 1.5


func _on_chew_body_entered(body: Node) -> void:
	if body.is_in_group(&"rat"):
		if not _rats_in_chew_zone.has(body):
			_rats_in_chew_zone.append(body)
		rat_in_chew_zone = not _rats_in_chew_zone.is_empty()


func _on_chew_body_exited(body: Node) -> void:
	if body.is_in_group(&"rat"):
		_rats_in_chew_zone.erase(body)
		rat_in_chew_zone = not _rats_in_chew_zone.is_empty()


func _on_escape_body_entered(body: Node) -> void:
	if is_open and body.is_in_group(&"rat") and not bool(body.get("is_trapped")):
		rat_escaped.emit()
