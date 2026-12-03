class_name BouncePad
extends Area3D

const ProceduralMaterials := preload("res://scripts/procedural_materials.gd")

signal bounced(world_pos: Vector3, is_rat: bool)

@export var rat_launch_velocity: float = 13.6
@export var cat_launch_velocity: float = 11.0
@export var pad_label: String = "sponge"
@export var pad_color: Color = Color(0.95, 0.84, 0.22)
@export var pad_size: Vector3 = Vector3(1.6, 0.36, 1.6)

var _visual_node: Node3D
var _cooldown_by_id: Dictionary = {}
var _anim_t: float = 0.0


func setup(p_size: Vector3, p_rat_vel: float, p_cat_vel: float, color: Color, p_label: String = "sponge") -> void:
	pad_size = p_size
	rat_launch_velocity = p_rat_vel
	cat_launch_velocity = p_cat_vel
	pad_color = color
	pad_label = p_label

	if has_node("Visual"):
		_apply_scene_config()
		return

	collision_layer = 32
	collision_mask = 2 | 4 # Rat and Cat

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(p_size.x, p_size.y + 0.35, p_size.z)
	col.shape = shape
	col.position.y = p_size.y * 0.5 + 0.15
	add_child(col)

	_visual_node = Node3D.new()
	add_child(_visual_node)

	var mat := ProceduralMaterials.make_noise_pbr("pad_" + p_label, color.darkened(0.10), color.lightened(0.06), 0.58, 0.05, 0.09, Vector3(1.5, 1.5, 1.5), 2.0)

	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.24, 0.26, 0.30)
	base_mat.metallic = 0.65
	base_mat.roughness = 0.35

	var base_plate := MeshInstance3D.new()
	var bpc := CylinderMesh.new()
	bpc.top_radius = minf(p_size.x, p_size.z) * 0.48
	bpc.bottom_radius = minf(p_size.x, p_size.z) * 0.52
	bpc.height = p_size.y * 0.36
	bpc.radial_segments = 24
	base_plate.mesh = bpc
	base_plate.scale = Vector3(p_size.x / minf(p_size.x, p_size.z), 1.0, p_size.z / minf(p_size.x, p_size.z))
	base_plate.position.y = p_size.y * 0.18
	base_plate.material_override = base_mat
	_visual_node.add_child(base_plate)

	var coil := MeshInstance3D.new()
	var c_tor := TorusMesh.new()
	c_tor.inner_radius = minf(p_size.x, p_size.z) * 0.28
	c_tor.outer_radius = minf(p_size.x, p_size.z) * 0.38
	c_tor.rings = 24
	c_tor.ring_segments = 10
	coil.mesh = c_tor
	coil.position.y = p_size.y * 0.44
	coil.material_override = base_mat
	_visual_node.add_child(coil)

	var cushion := MeshInstance3D.new()
	var cap := CylinderMesh.new()
	cap.top_radius = minf(p_size.x, p_size.z) * 0.46
	cap.bottom_radius = minf(p_size.x, p_size.z) * 0.49
	cap.height = p_size.y * 0.56
	cap.radial_segments = 24
	cushion.mesh = cap
	cushion.scale = Vector3(p_size.x / minf(p_size.x, p_size.z), 1.0, p_size.z / minf(p_size.x, p_size.z))
	cushion.position.y = p_size.y * 0.72
	cushion.material_override = mat
	_visual_node.add_child(cushion)

	# Glowing spring ring on top
	var top_mat := StandardMaterial3D.new()
	top_mat.albedo_color = color.lightened(0.35)
	top_mat.emission_enabled = true
	top_mat.emission = color.lightened(0.25)
	top_mat.emission_energy_multiplier = 1.1
	var stripe := MeshInstance3D.new()
	var stor := TorusMesh.new()
	stor.inner_radius = minf(p_size.x, p_size.z) * 0.24
	stor.outer_radius = minf(p_size.x, p_size.z) * 0.34
	stor.rings = 24
	stor.ring_segments = 8
	stripe.mesh = stor
	stripe.position.y = p_size.y + 0.015
	stripe.material_override = top_mat
	_visual_node.add_child(stripe)


func _ready() -> void:
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if has_node("Visual"):
		_visual_node = $Visual as Node3D
		_apply_scene_config()


func _apply_scene_config() -> void:
	_visual_node = get_node_or_null("Visual") as Node3D
	if _visual_node == null:
		return
	var base_w := 1.6
	var base_h := 0.36
	var base_d := 1.6
	_visual_node.scale = Vector3(pad_size.x / base_w, pad_size.y / base_h, pad_size.z / base_d)
	var col := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col != null and col.shape is BoxShape3D:
		var bs := (col.shape as BoxShape3D).duplicate() as BoxShape3D
		bs.size = Vector3(pad_size.x, pad_size.y + 0.35, pad_size.z)
		col.shape = bs
		col.position.y = pad_size.y * 0.5 + 0.15
	var cushion := _visual_node.get_node_or_null("Cushion") as MeshInstance3D
	if cushion != null:
		cushion.material_override = ProceduralMaterials.make_noise_pbr("pad_" + pad_label, pad_color.darkened(0.10), pad_color.lightened(0.06), 0.58, 0.05, 0.09, Vector3(1.5, 1.5, 1.5), 2.0)
	var ring := _visual_node.get_node_or_null("GlowRing") as MeshInstance3D
	if ring != null:
		var top_mat := StandardMaterial3D.new()
		top_mat.albedo_color = pad_color.lightened(0.35)
		top_mat.emission_enabled = true
		top_mat.emission = pad_color.lightened(0.25)
		top_mat.emission_energy_multiplier = 1.1
		ring.material_override = top_mat


func _process(delta: float) -> void:
	for key in _cooldown_by_id.keys():
		_cooldown_by_id[key] = float(_cooldown_by_id[key]) - delta
		if _cooldown_by_id[key] <= 0.0:
			_cooldown_by_id.erase(key)

	if _anim_t > 0.0:
		_anim_t = maxf(_anim_t - delta * 4.5, 0.0)
		var squash := 1.0 + sin(_anim_t * PI) * 0.42
		if _visual_node:
			_visual_node.scale = Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash))


func _on_body_entered(body: Node) -> void:
	var id := body.get_instance_id()
	if _cooldown_by_id.has(id):
		return
	if body is CharacterBody3D and (body.is_in_group(&"rat") or body.is_in_group(&"cat")):
		_cooldown_by_id[id] = 0.35
		var is_rat := body.is_in_group(&"rat")
		var launch_y := rat_launch_velocity if is_rat else cat_launch_velocity
		var cb := body as CharacterBody3D
		cb.velocity.y = maxf(cb.velocity.y, launch_y)
		if is_rat and body.has_method("force_exit_climb"):
			body.force_exit_climb()
		_anim_t = 1.0
		bounced.emit(global_position, is_rat)
