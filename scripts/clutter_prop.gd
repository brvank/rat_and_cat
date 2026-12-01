class_name ClutterProp
extends RigidBody3D

signal clutter_bumped(world_pos: Vector3, radius: float)

enum PropKind { CUP, MARBLE, UTENSIL, BOOK, BALL }

var _cooldown: float = 0.0
var _prop_kind: PropKind = PropKind.CUP
var _bump_sensor: Area3D


func setup(kind: PropKind, pos: Vector3, tint: Color) -> void:
	_prop_kind = kind
	position = pos
	collision_layer = 16 # Layer 5: Clutter
	collision_mask = 1 | 16 # World and Clutter only (never blocks Rat or Cat)
	mass = 0.22 if kind != PropKind.MARBLE else 0.12
	linear_damp = 1.6
	angular_damp = 1.6

	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.48

	var mesh_inst := MeshInstance3D.new()
	var col := CollisionShape3D.new()
	var sensor_r := 0.28

	match kind:
		PropKind.CUP:
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.16
			cyl.bottom_radius = 0.12
			cyl.height = 0.34
			cyl.radial_segments = 12
			mesh_inst.mesh = cyl
			var shape := CylinderShape3D.new()
			shape.radius = 0.16
			shape.height = 0.34
			col.shape = shape
			sensor_r = 0.30
		PropKind.MARBLE:
			var sph := SphereMesh.new()
			sph.radius = 0.13
			sph.height = 0.26
			sph.radial_segments = 12
			sph.rings = 8
			mesh_inst.mesh = sph
			var shape := SphereShape3D.new()
			shape.radius = 0.13
			col.shape = shape
			mass = 0.12
			sensor_r = 0.25
		PropKind.UTENSIL:
			var box := BoxMesh.new()
			box.size = Vector3(0.46, 0.06, 0.10)
			mesh_inst.mesh = box
			var shape := BoxShape3D.new()
			shape.size = Vector3(0.46, 0.06, 0.10)
			col.shape = shape
			sensor_r = 0.32
		PropKind.BOOK:
			var box := BoxMesh.new()
			box.size = Vector3(0.42, 0.10, 0.32)
			mesh_inst.mesh = box
			var shape := BoxShape3D.new()
			shape.size = Vector3(0.42, 0.10, 0.32)
			col.shape = shape
			mass = 0.32
			sensor_r = 0.34
		PropKind.BALL:
			var sph := SphereMesh.new()
			sph.radius = 0.22
			sph.height = 0.44
			sph.radial_segments = 14
			sph.rings = 10
			mesh_inst.mesh = sph
			var shape := SphereShape3D.new()
			shape.radius = 0.22
			col.shape = shape
			mass = 0.18
			sensor_r = 0.34

	mesh_inst.material_override = mat
	var kind_key := ("clutter_" + str(PropKind.keys()[kind])).to_lower()
	var custom_prop := AssetLibrary.try_instantiate_prop(kind_key)
	if custom_prop != null:
		add_child(custom_prop)
	else:
		add_child(mesh_inst)
	add_child(col)

	_bump_sensor = Area3D.new()
	_bump_sensor.collision_layer = 32
	_bump_sensor.collision_mask = 2 | 4 # Detect Rat & Cat without blocking them
	var scol := CollisionShape3D.new()
	var sshape := SphereShape3D.new()
	sshape.radius = sensor_r
	scol.shape = sshape
	_bump_sensor.add_child(scol)
	_bump_sensor.body_entered.connect(_on_sensor_body_entered)
	add_child(_bump_sensor)


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta


func _on_sensor_body_entered(body: Node) -> void:
	if not (body is CharacterBody3D):
		return
	var cb := body as CharacterBody3D
	var speed := cb.velocity.length()
	if speed < 0.4:
		return

	# Scatter cleanly away from the moving character
	var push_dir := global_position - cb.global_position
	push_dir.y = 0.0
	if push_dir.length() < 0.05:
		push_dir = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	push_dir = push_dir.normalized()
	var impulse := (push_dir + Vector3(0.0, 0.48, 0.0)).normalized() * clampf(speed * 0.22 + 0.55, 0.5, 2.2) * mass * 4.0
	apply_central_impulse(impulse)
	apply_torque_impulse(Vector3(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4), randf_range(-0.4, 0.4)))

	if _cooldown <= 0.0 and body.is_in_group(&"rat") and speed > 1.2:
		_cooldown = 1.6
		clutter_bumped.emit(global_position, 7.2)
