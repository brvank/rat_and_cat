class_name SoundPingVFX
extends Node3D

var _max_radius: float = 6.0
var _duration: float = 1.6
var _elapsed: float = 0.0
var _ring_mesh: MeshInstance3D
var _beacon_mesh: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _beacon_mat: StandardMaterial3D
var _base_color: Color = Color(1.0, 0.45, 0.15, 0.85)


func setup(max_radius: float, color: Color, duration: float = 1.6) -> void:
	_max_radius = maxf(max_radius, 1.0)
	_base_color = color
	_duration = maxf(duration, 0.4)


func _ready() -> void:
	_ring_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.88
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 8
	_ring_mesh.mesh = torus
	_ring_mesh.position.y = 0.08
	_ring_mesh.scale = Vector3(0.25, 0.35, 0.25)

	_ring_mat = StandardMaterial3D.new()
	_ring_mat.albedo_color = _base_color
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color(_base_color.r, _base_color.g, _base_color.b)
	_ring_mat.emission_energy_multiplier = 2.0
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mesh.material_override = _ring_mat
	add_child(_ring_mesh)

	_beacon_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.06
	cyl.bottom_radius = 0.18
	cyl.height = 2.4
	cyl.radial_segments = 12
	_beacon_mesh.mesh = cyl
	_beacon_mesh.position.y = 1.2

	_beacon_mat = StandardMaterial3D.new()
	_beacon_mat.albedo_color = Color(_base_color.r, _base_color.g, _base_color.b, _base_color.a * 0.45)
	_beacon_mat.emission_enabled = true
	_beacon_mat.emission = Color(_base_color.r, _base_color.g, _base_color.b)
	_beacon_mat.emission_energy_multiplier = 1.5
	_beacon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beacon_mesh.material_override = _beacon_mat
	add_child(_beacon_mesh)


func _process(delta: float) -> void:
	_elapsed += delta
	var t := clampf(_elapsed / _duration, 0.0, 1.0)
	if t >= 1.0:
		queue_free()
		return

	var ease_out := 1.0 - pow(1.0 - t, 2.2)
	var current_r := lerpf(0.35, _max_radius, ease_out)
	_ring_mesh.scale = Vector3(current_r, 0.35, current_r)

	var alpha := (1.0 - t) * _base_color.a
	_ring_mat.albedo_color.a = alpha
	_beacon_mat.albedo_color.a = alpha * 0.45
	_beacon_mesh.scale = Vector3(1.0 - t * 0.5, 1.0, 1.0 - t * 0.5)
