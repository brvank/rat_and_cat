class_name ClutterProp
extends RigidBody3D

signal clutter_bumped(world_pos: Vector3, radius: float)

enum PropKind { CUP, MARBLE, UTENSIL, BOOK, BALL }

@export var prop_kind: PropKind = PropKind.CUP
@export var prop_tint: Color = Color(1.0, 1.0, 1.0, 1.0)

var _cooldown: float = 0.0
var _prop_kind: PropKind = PropKind.CUP
var _bump_sensor: Area3D


func _ready() -> void:
	if has_node("BumpSensor"):
		_prop_kind = prop_kind
		_bump_sensor = $BumpSensor as Area3D
		if not _bump_sensor.body_entered.is_connected(_on_sensor_body_entered):
			_bump_sensor.body_entered.connect(_on_sensor_body_entered)
		if prop_tint != Color(1.0, 1.0, 1.0, 1.0):
			_apply_scene_tint()


func _apply_scene_tint() -> void:
	for node_name in ["PrimaryMesh", "CoverTop", "CoverBottom", "Spine"]:
		var mi := get_node_or_null(node_name) as MeshInstance3D
		if mi != null and mi.material_override is StandardMaterial3D:
			var m := (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.albedo_color = prop_tint
			mi.material_override = m
	var band := get_node_or_null("Band") as MeshInstance3D
	if band != null and band.material_override is StandardMaterial3D:
		var bm := (band.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		bm.albedo_color = prop_tint.lightened(0.45)
		band.material_override = bm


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
	mat.roughness = 0.34

	var visual_root := Node3D.new()
	var col := CollisionShape3D.new()
	var sensor_r := 0.28

	match kind:
		PropKind.CUP:
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.16
			cyl.bottom_radius = 0.12
			cyl.height = 0.34
			cyl.radial_segments = 24
			var cup_body := MeshInstance3D.new()
			cup_body.mesh = cyl
			cup_body.material_override = mat
			visual_root.add_child(cup_body)

			var rim := MeshInstance3D.new()
			var rtor := TorusMesh.new()
			rtor.inner_radius = 0.135
			rtor.outer_radius = 0.168
			rtor.rings = 24
			rtor.ring_segments = 10
			rim.mesh = rtor
			rim.position.y = 0.165
			rim.material_override = mat
			visual_root.add_child(rim)

			var handle := MeshInstance3D.new()
			var htor := TorusMesh.new()
			htor.inner_radius = 0.062
			htor.outer_radius = 0.095
			htor.rings = 18
			htor.ring_segments = 8
			handle.mesh = htor
			handle.rotation.z = PI * 0.5
			handle.position = Vector3(0.15, 0.02, 0.0)
			handle.material_override = mat
			visual_root.add_child(handle)

			var coffee := MeshInstance3D.new()
			var ccyl := CylinderMesh.new()
			ccyl.top_radius = 0.138
			ccyl.bottom_radius = 0.138
			ccyl.height = 0.02
			ccyl.radial_segments = 20
			coffee.mesh = ccyl
			coffee.position.y = 0.145
			var cmat := StandardMaterial3D.new()
			cmat.albedo_color = Color(0.18, 0.10, 0.06)
			cmat.roughness = 0.12
			coffee.material_override = cmat
			visual_root.add_child(coffee)

			var shape := CylinderShape3D.new()
			shape.radius = 0.16
			shape.height = 0.34
			col.shape = shape
			sensor_r = 0.30
		PropKind.MARBLE:
			mat.roughness = 0.08
			mat.metallic = 0.15
			var sph := SphereMesh.new()
			sph.radius = 0.13
			sph.height = 0.26
			sph.radial_segments = 24
			sph.rings = 14
			var outer := MeshInstance3D.new()
			outer.mesh = sph
			outer.material_override = mat
			visual_root.add_child(outer)

			var band := MeshInstance3D.new()
			var btor := TorusMesh.new()
			btor.inner_radius = 0.095
			btor.outer_radius = 0.133
			btor.rings = 22
			btor.ring_segments = 8
			band.mesh = btor
			band.rotation = Vector3(0.6, 0.4, 0.0)
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = tint.lightened(0.45)
			bmat.roughness = 0.10
			band.material_override = bmat
			visual_root.add_child(band)

			var shape := SphereShape3D.new()
			shape.radius = 0.13
			col.shape = shape
			mass = 0.12
			sensor_r = 0.25
		PropKind.UTENSIL:
			mat.metallic = 0.85
			mat.roughness = 0.18
			var shaft := MeshInstance3D.new()
			var sb := CylinderMesh.new()
			sb.top_radius = 0.022
			sb.bottom_radius = 0.030
			sb.height = 0.32
			sb.radial_segments = 14
			shaft.mesh = sb
			shaft.rotation.z = PI * 0.5
			shaft.scale = Vector3(1.0, 1.0, 0.48)
			shaft.position.x = -0.06
			shaft.material_override = mat
			visual_root.add_child(shaft)

			var spoon_head := MeshInstance3D.new()
			var ssph := SphereMesh.new()
			ssph.radius = 0.055
			ssph.height = 0.045
			ssph.radial_segments = 16
			ssph.rings = 8
			spoon_head.mesh = ssph
			spoon_head.scale = Vector3(1.45, 0.65, 1.0)
			spoon_head.position.x = 0.15
			spoon_head.material_override = mat
			visual_root.add_child(spoon_head)

			var shape := BoxShape3D.new()
			shape.size = Vector3(0.46, 0.06, 0.10)
			col.shape = shape
			sensor_r = 0.32
		PropKind.BOOK:
			mat.roughness = 0.65
			var pages := MeshInstance3D.new()
			var pbox := BoxMesh.new()
			pbox.size = Vector3(0.39, 0.075, 0.29)
			pages.mesh = pbox
			pages.position.x = 0.01
			var pmat := StandardMaterial3D.new()
			pmat.albedo_color = Color(0.92, 0.89, 0.80)
			pmat.roughness = 0.85
			pages.material_override = pmat
			visual_root.add_child(pages)

			for cy in [-0.042, 0.042]:
				var cover := MeshInstance3D.new()
				var cbox := BoxMesh.new()
				cbox.size = Vector3(0.42, 0.016, 0.32)
				cover.mesh = cbox
				cover.position.y = cy
				cover.material_override = mat
				visual_root.add_child(cover)

			var spine := MeshInstance3D.new()
			var sbox := BoxMesh.new()
			sbox.size = Vector3(0.03, 0.10, 0.32)
			spine.mesh = sbox
			spine.position.x = -0.195
			spine.material_override = mat
			visual_root.add_child(spine)

			var shape := BoxShape3D.new()
			shape.size = Vector3(0.42, 0.10, 0.32)
			col.shape = shape
			mass = 0.32
			sensor_r = 0.34
		PropKind.BALL:
			mat.roughness = 0.38
			var sph := SphereMesh.new()
			sph.radius = 0.22
			sph.height = 0.44
			sph.radial_segments = 24
			sph.rings = 14
			var ball := MeshInstance3D.new()
			ball.mesh = sph
			ball.material_override = mat
			visual_root.add_child(ball)

			var stripe := MeshInstance3D.new()
			var stor := TorusMesh.new()
			stor.inner_radius = 0.195
			stor.outer_radius = 0.224
			stor.rings = 24
			stor.ring_segments = 8
			stripe.mesh = stor
			var smat := StandardMaterial3D.new()
			smat.albedo_color = Color(0.96, 0.96, 0.98)
			smat.roughness = 0.42
			stripe.material_override = smat
			visual_root.add_child(stripe)

			var shape := SphereShape3D.new()
			shape.radius = 0.22
			col.shape = shape
			mass = 0.18
			sensor_r = 0.34

	var kind_key := ("clutter_" + str(PropKind.keys()[kind])).to_lower()
	var custom_prop := AssetLibrary.try_instantiate_prop(kind_key)
	if custom_prop != null:
		add_child(custom_prop)
	else:
		add_child(visual_root)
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
