class_name ExitVent
extends Node3D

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
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.22, 0.25, 0.29)
	frame_mat.metallic = 0.45
	frame_mat.roughness = 0.4

	# Outer frame bars (vent faces -X toward the kitchen interior)
	_add_box("TopBar", Vector3(0.24, 0.14, 1.85), Vector3(0.0, 1.25, 0.0), frame_mat)
	_add_box("LeftBar", Vector3(0.24, 1.30, 0.14), Vector3(0.0, 0.65, -0.86), frame_mat)
	_add_box("RightBar", Vector3(0.24, 1.30, 0.14), Vector3(0.0, 0.65, 0.86), frame_mat)

	# Glowing portal inside vent
	var portal := MeshInstance3D.new()
	var portal_box := BoxMesh.new()
	portal_box.size = Vector3(0.08, 1.16, 1.56)
	portal.mesh = portal_box
	portal.position = Vector3(0.06, 0.60, 0.0)
	_portal_mat = StandardMaterial3D.new()
	_portal_mat.emission_enabled = true
	_portal_mat.emission_energy_multiplier = 2.2
	portal.material_override = _portal_mat
	add_child(portal)

	# Chewable vent grate cover
	_cover_node = Node3D.new()
	_cover_node.name = "VentCover"
	add_child(_cover_node)

	var grate_mat := StandardMaterial3D.new()
	grate_mat.albedo_color = Color(0.55, 0.34, 0.18)
	grate_mat.roughness = 0.55

	for i in 4:
		var slat := MeshInstance3D.new()
		var slat_box := BoxMesh.new()
		slat_box.size = Vector3(0.08, 0.14, 1.56)
		slat.mesh = slat_box
		slat.position = Vector3(-0.08, 0.20 + float(i) * 0.28, 0.0)
		slat.material_override = grate_mat
		_cover_node.add_child(slat)

	for j in 3:
		var vbar := MeshInstance3D.new()
		var v_box := BoxMesh.new()
		v_box.size = Vector3(0.10, 1.15, 0.10)
		vbar.mesh = v_box
		vbar.position = Vector3(-0.08, 0.60, -0.45 + float(j) * 0.45)
		vbar.material_override = grate_mat
		_cover_node.add_child(vbar)

	# Overhead exit beacon light so both roles can orient toward the exit
	_beacon_light = OmniLight3D.new()
	_beacon_light.position = Vector3(-0.8, 1.8, 0.0)
	_beacon_light.omni_range = 6.0
	_beacon_light.light_energy = 1.6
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
