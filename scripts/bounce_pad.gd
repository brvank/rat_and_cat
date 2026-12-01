class_name BouncePad
extends Area3D

signal bounced(world_pos: Vector3, is_rat: bool)

var rat_launch_velocity: float = 13.6
var cat_launch_velocity: float = 11.0
var pad_label: String = "sponge"

var _visual_node: Node3D
var _cooldown_by_id: Dictionary = {}
var _anim_t: float = 0.0


func setup(p_size: Vector3, p_rat_vel: float, p_cat_vel: float, color: Color, p_label: String = "sponge") -> void:
	rat_launch_velocity = p_rat_vel
	cat_launch_velocity = p_cat_vel
	pad_label = p_label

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

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.72

	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = p_size
	mesh.mesh = bm
	mesh.position.y = p_size.y * 0.5
	mesh.material_override = mat
	_visual_node.add_child(mesh)

	# Glowing spring stripe on top
	var top_mat := StandardMaterial3D.new()
	top_mat.albedo_color = color.lightened(0.35)
	top_mat.emission_enabled = true
	top_mat.emission = color.lightened(0.25)
	top_mat.emission_energy_multiplier = 0.9
	var stripe := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(p_size.x * 0.82, 0.05, p_size.z * 0.82)
	stripe.mesh = sm
	stripe.position.y = p_size.y + 0.02
	stripe.material_override = top_mat
	_visual_node.add_child(stripe)


func _ready() -> void:
	body_entered.connect(_on_body_entered)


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
