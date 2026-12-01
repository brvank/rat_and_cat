class_name SeesawBridge
extends Node3D

signal cat_clattered(world_pos: Vector3, radius: float)

var _plank_body: AnimatableBody3D
var _left_area: Area3D
var _right_area: Area3D
var _target_angle_z: float = 0.0
var _current_angle_z: float = 0.0
var _clatter_cooldown: float = 0.0
var _length: float = 4.2


func setup(p_length: float, p_width: float, plank_color: Color) -> void:
	_length = p_length

	# Fulcrum cylinder under center
	var fulcrum_mat := StandardMaterial3D.new()
	fulcrum_mat.albedo_color = Color(0.35, 0.38, 0.42)
	fulcrum_mat.metallic = 0.4
	var fulcrum := MeshInstance3D.new()
	var fcyl := CylinderMesh.new()
	fcyl.top_radius = 0.16
	fcyl.bottom_radius = 0.16
	fcyl.height = p_width + 0.16
	fulcrum.mesh = fcyl
	fulcrum.rotation.x = PI * 0.5
	fulcrum.position.y = -0.18
	fulcrum.material_override = fulcrum_mat
	add_child(fulcrum)

	_plank_body = AnimatableBody3D.new()
	_plank_body.collision_layer = 1
	_plank_body.collision_mask = 0
	_plank_body.sync_to_physics = false
	add_child(_plank_body)

	var plank_mat := StandardMaterial3D.new()
	plank_mat.albedo_color = plank_color
	plank_mat.roughness = 0.48
	plank_mat.metallic = 0.25

	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(p_length, 0.14, p_width)
	mesh.mesh = bm
	mesh.material_override = plank_mat
	_plank_body.add_child(mesh)

	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(p_length, 0.14, p_width)
	col.shape = bs
	_plank_body.add_child(col)

	_left_area = _make_side_detector(-p_length * 0.25, p_length * 0.48, p_width)
	_right_area = _make_side_detector(p_length * 0.25, p_length * 0.48, p_width)
	_plank_body.add_child(_left_area)
	_plank_body.add_child(_right_area)


func _make_side_detector(offset_x: float, half_len: float, width: float) -> Area3D:
	var area := Area3D.new()
	area.collision_layer = 32
	area.collision_mask = 2 | 4
	area.position = Vector3(offset_x, 0.35, 0.0)
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(half_len, 0.6, width)
	col.shape = bs
	area.add_child(col)
	return area


func _physics_process(delta: float) -> void:
	if _plank_body == null:
		return
	if _clatter_cooldown > 0.0:
		_clatter_cooldown -= delta

	var left_weight := _compute_weight(_left_area)
	var right_weight := _compute_weight(_right_area)
	var diff := left_weight - right_weight # positive = left heavier -> tilt +Z

	if absf(diff) < 0.1:
		_target_angle_z = 0.0
	else:
		# Rat gives gentle ~5 deg tilt; Cat gives steep ~20 deg tilt
		var max_deg := 20.0 if maxf(left_weight, right_weight) >= 3.0 else 5.5
		_target_angle_z = deg_to_rad(clampf(diff * 4.5, -max_deg, max_deg))

	if maxf(left_weight, right_weight) >= 3.0 and _clatter_cooldown <= 0.0 and absf(_current_angle_z - _target_angle_z) > 0.08:
		_clatter_cooldown = 1.6
		cat_clattered.emit(global_position, 6.5)

	_current_angle_z = lerpf(_current_angle_z, _target_angle_z, clampf(delta * 4.5, 0.0, 1.0))
	_plank_body.rotation.z = _current_angle_z


func _compute_weight(area: Area3D) -> float:
	if area == null:
		return 0.0
	var total := 0.0
	for b in area.get_overlapping_bodies():
		if b.is_in_group(&"cat"):
			total += 4.5
		elif b.is_in_group(&"rat"):
			total += 1.0
	return total
