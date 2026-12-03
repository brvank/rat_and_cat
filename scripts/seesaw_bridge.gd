class_name SeesawBridge
extends Node3D

const ProceduralMaterials := preload("res://scripts/procedural_materials.gd")

signal cat_clattered(world_pos: Vector3, radius: float)

@export var plank_length: float = 4.2
@export var plank_width: float = 1.35
@export var plank_color: Color = Color(0.70, 0.74, 0.80)

var _plank_body: AnimatableBody3D
var _left_area: Area3D
var _right_area: Area3D
var _target_angle_z: float = 0.0
var _current_angle_z: float = 0.0
var _clatter_cooldown: float = 0.0
var _length: float = 4.2


func _ready() -> void:
	if has_node("PlankBody"):
		_length = plank_length
		_plank_body = $PlankBody as AnimatableBody3D
		_left_area = _plank_body.get_node_or_null("LeftDetector") as Area3D
		_right_area = _plank_body.get_node_or_null("RightDetector") as Area3D
		_apply_scene_config()


func _apply_scene_config() -> void:
	var fulcrum := get_node_or_null("Fulcrum") as MeshInstance3D
	if fulcrum != null and fulcrum.mesh is CylinderMesh:
		var fc := (fulcrum.mesh as CylinderMesh).duplicate() as CylinderMesh
		fc.height = plank_width + 0.24
		fulcrum.mesh = fc
	if _plank_body == null:
		return
	var pm := _plank_body.get_node_or_null("PlankMesh") as MeshInstance3D
	if pm != null:
		if pm.mesh is BoxMesh:
			var bm := (pm.mesh as BoxMesh).duplicate() as BoxMesh
			bm.size = Vector3(plank_length, 0.14, plank_width)
			pm.mesh = bm
		pm.material_override = ProceduralMaterials.make_noise_pbr("seesaw_" + str(plank_color.to_html(false)), plank_color.darkened(0.08), plank_color.lightened(0.08), 0.46, 0.28, 0.07, Vector3(0.7, 0.7, 0.7), 1.8)
	var col := _plank_body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col != null and col.shape is BoxShape3D:
		var bs := (col.shape as BoxShape3D).duplicate() as BoxShape3D
		bs.size = Vector3(plank_length, 0.14, plank_width)
		col.shape = bs
	for rn in ["RailNorth", "RailSouth"]:
		var r := _plank_body.get_node_or_null(rn) as MeshInstance3D
		if r != null and r.mesh is BoxMesh:
			var rbm := (r.mesh as BoxMesh).duplicate() as BoxMesh
			rbm.size = Vector3(plank_length, 0.18, 0.06)
			r.mesh = rbm
			r.position.z = (-plank_width * 0.48) if rn == "RailNorth" else (plank_width * 0.48)
	var br := _plank_body.get_node_or_null("CenterBracket") as MeshInstance3D
	if br != null and br.mesh is BoxMesh:
		var brbm := (br.mesh as BoxMesh).duplicate() as BoxMesh
		brbm.size = Vector3(0.42, 0.18, plank_width + 0.08)
		br.mesh = brbm
	for side_pair in [[_left_area, -plank_length * 0.25], [_right_area, plank_length * 0.25]]:
		var area: Area3D = side_pair[0]
		if area == null:
			continue
		area.position.x = float(side_pair[1])
		var acol := area.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if acol != null and acol.shape is BoxShape3D:
			var abs_shape := (acol.shape as BoxShape3D).duplicate() as BoxShape3D
			abs_shape.size = Vector3(plank_length * 0.48, 0.6, plank_width)
			acol.shape = abs_shape


func setup(p_length: float, p_width: float, p_color: Color) -> void:
	plank_length = p_length
	plank_width = p_width
	plank_color = p_color
	_length = p_length
	if has_node("PlankBody"):
		_plank_body = $PlankBody as AnimatableBody3D
		_left_area = _plank_body.get_node_or_null("LeftDetector") as Area3D
		_right_area = _plank_body.get_node_or_null("RightDetector") as Area3D
		_apply_scene_config()
		return

	# Fulcrum cylinder under center + side axle caps
	var fulcrum_mat := ProceduralMaterials.make_metal_mat("seesaw_fulcrum", Color(0.32, 0.35, 0.40), Color(0.22, 0.25, 0.30), 0.35, 0.65)
	var fulcrum := MeshInstance3D.new()
	var fcyl := CylinderMesh.new()
	fcyl.top_radius = 0.16
	fcyl.bottom_radius = 0.16
	fcyl.height = p_width + 0.24
	fcyl.radial_segments = 20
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

	var plank_mat := ProceduralMaterials.make_noise_pbr("seesaw_" + str(plank_color.to_html(false)), plank_color.darkened(0.08), plank_color.lightened(0.08), 0.46, 0.28, 0.07, Vector3(0.7, 0.7, 0.7), 1.8)

	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(p_length, 0.14, p_width)
	mesh.mesh = bm
	mesh.material_override = plank_mat
	_plank_body.add_child(mesh)

	# Side trim rails & center bracket
	for sz in [-p_width * 0.48, p_width * 0.48]:
		var rail := MeshInstance3D.new()
		var rbm := BoxMesh.new()
		rbm.size = Vector3(p_length, 0.18, 0.06)
		rail.mesh = rbm
		rail.position = Vector3(0.0, 0.02, sz)
		rail.material_override = fulcrum_mat
		_plank_body.add_child(rail)

	var bracket := MeshInstance3D.new()
	var brbm := BoxMesh.new()
	brbm.size = Vector3(0.42, 0.18, p_width + 0.08)
	bracket.mesh = brbm
	bracket.position.y = -0.02
	bracket.material_override = fulcrum_mat
	_plank_body.add_child(bracket)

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
