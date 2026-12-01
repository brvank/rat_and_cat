class_name ClutterProp
extends RigidBody3D

signal clutter_bumped(world_pos: Vector3, radius: float)

enum PropKind { CUP, MARBLE, UTENSIL }

var _cooldown: float = 0.0
var _prop_kind: PropKind = PropKind.CUP


func setup(kind: PropKind, pos: Vector3, tint: Color) -> void:
	_prop_kind = kind
	position = pos
	collision_layer = 16 # Layer 5: Clutter
	collision_mask = 1 | 2 | 4 | 16 # World, Rat, Cat, Clutter
	mass = 0.25 if kind != PropKind.MARBLE else 0.12
	contact_monitor = true
	max_contacts_reported = 4
	linear_damp = 1.6
	angular_damp = 1.6

	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.45

	var mesh_inst := MeshInstance3D.new()
	var col := CollisionShape3D.new()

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
		PropKind.UTENSIL:
			var box := BoxMesh.new()
			box.size = Vector3(0.46, 0.06, 0.10)
			mesh_inst.mesh = box
			var shape := BoxShape3D.new()
			shape.size = Vector3(0.46, 0.06, 0.10)
			col.shape = shape

	mesh_inst.material_override = mat
	add_child(mesh_inst)
	add_child(col)


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta


func _on_body_entered(body: Node) -> void:
	if _cooldown > 0.0:
		return
	if body.is_in_group(&"rat") and body is CharacterBody3D:
		var rat_speed: float = (body as CharacterBody3D).velocity.length()
		if rat_speed > 1.2:
			_cooldown = 1.6
			clutter_bumped.emit(global_position, 7.2)
