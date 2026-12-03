class_name CatCharacter
extends CharacterBody3D

const ProceduralMaterials := preload("res://scripts/procedural_materials.gd")

signal rat_caught
signal rat_caught_target(rat: RatCharacter)
signal pounce_started
signal pounce_missed
signal active_sense_requested(cat_pos: Vector3)
signal stepped(world_pos: Vector3, is_running: bool)
signal jumped(world_pos: Vector3)
signal landed(world_pos: Vector3)

enum PounceState { READY, WINDUP, LUNGING, RECOVERY }

const PATROL_SPEED := 5.4
const CHASE_SPEED := 7.3
const POUNCE_SPEED := 14.5
const RECOVERY_SPEED := 1.4
const JUMP_VELOCITY := 10.6
const JUMP_LONG_BOOST := 1.24
const GRAVITY := 18.0

const POUNCE_WINDUP_TIME := 0.12
const POUNCE_LUNGE_TIME := 0.38
const POUNCE_RECOVERY_TIME := 0.95
const POUNCE_COOLDOWN := 2.6
const SENSE_COOLDOWN := 4.0

var is_player: bool = false
var is_remote_puppet: bool = false
var is_authoritative_server: bool = true
var player_slot: int = 1
var is_coop: bool = false
var match_active: bool = false
var is_chasing_ai: bool = false
var is_camp_exhausted: bool = false

@export_group("Character Model & Animation")
@export var custom_model_scene: PackedScene
@export var custom_model_path: String = ""
@export var animation_overrides: Dictionary = {}

var pounce_state: PounceState = PounceState.READY
var pounce_cooldown_left: float = 0.0
var sense_cooldown_left: float = 0.0
var camera_rig: ThirdPersonCamera
var touch_controls: TouchControls = null
var input_reader: PlayerInput = PlayerInput.new()
var animator: CharacterAnimator

var _state_timer: float = 0.0
var _pounce_dir: Vector3 = Vector3.FORWARD
var _facing_yaw: float = 0.0
var _queued_pounce: bool = false
var _queued_sense: bool = false
var _step_timer: float = 0.0
var _was_on_floor: bool = true
var _rat_refs: Array[RatCharacter] = []
var _visual_root: Node3D
var _body_node: Node3D
var _fur_mat: StandardMaterial3D
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_vel: Vector3 = Vector3.ZERO
var _net_target_yaw: float = 0.0
var _net_anim_state: String = "idle"
var _net_anim_params: Dictionary = {}
var _has_net_state: bool = false


func _ready() -> void:
	add_to_group(&"cat")
	collision_layer = 4
	collision_mask = 1 | 2 # World and Rat (clutter scatters via sensor without stopping Cat)
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.25

	if has_node("CollisionShape3D") and has_node("VisualRoot"):
		_visual_root = $VisualRoot as Node3D
		_body_node = _visual_root.get_node_or_null("BodyPose") as Node3D
		var custom_rig := AssetLibrary.instantiate_character_model("cat", custom_model_scene, custom_model_path)
		if custom_rig != null:
			if _body_node != null:
				_body_node.queue_free()
			custom_rig.name = "CustomCatModel"
			_visual_root.add_child(custom_rig)
			_body_node = custom_rig
		else:
			var torso_cap := _visual_root.get_node_or_null("BodyPose/Torso/TorsoCapsule") as MeshInstance3D
			if torso_cap != null and torso_cap.material_override is StandardMaterial3D:
				_fur_mat = (torso_cap.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
				var base_fur := ProceduralMaterials.make_fur_mat("cat_fur_tex", Color(0.84, 0.84, 0.86), Color(1.0, 1.0, 1.0), 0.68)
				_fur_mat.albedo_texture = base_fur.albedo_texture
				_fur_mat.normal_enabled = base_fur.normal_enabled
				_fur_mat.normal_texture = base_fur.normal_texture
				_fur_mat.normal_scale = base_fur.normal_scale
				_fur_mat.uv1_triplanar = true
				_fur_mat.uv1_scale = base_fur.uv1_scale
				_apply_fur_mat_recursive(_body_node, torso_cap.material_override, _fur_mat)
	else:
		var col := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.radius = 0.54
		shape.height = 1.16
		col.shape = shape
		col.position.y = 0.58
		add_child(col)

		_build_visual_mesh()

	animator = get_node_or_null("CharacterAnimator") as CharacterAnimator
	if animator == null:
		animator = CharacterAnimator.new()
		animator.name = "CharacterAnimator"
		add_child(animator)
	animator.walk_reference_speed = PATROL_SPEED
	animator.run_reference_speed = CHASE_SPEED
	animator.configure(_visual_root, _body_node, false, animation_overrides)

	camera_rig = get_node_or_null("CameraRig") as ThirdPersonCamera
	if camera_rig == null:
		camera_rig = ThirdPersonCamera.new()
		camera_rig.name = "CameraRig"
		add_child(camera_rig)
	camera_rig.base_height = 1.05
	camera_rig.spring_length = 4.2
	camera_rig.min_pitch_deg = -50.0
	camera_rig.max_pitch_deg = 25.0
	camera_rig.input_reader = input_reader
	camera_rig.set_active(is_player)


func _apply_fur_mat_recursive(node: Node, target_mat: Material, replacement: Material) -> void:
	if node == null:
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override == target_mat:
			mi.material_override = replacement
	for ch in node.get_children():
		_apply_fur_mat_recursive(ch, target_mat, replacement)


func configure(player_controlled: bool, spawn_pos: Vector3, rats: Array, p_slot: int = 1, p_coop: bool = false) -> void:
	is_player = player_controlled
	is_remote_puppet = false
	is_authoritative_server = true
	_has_net_state = false
	player_slot = p_slot
	is_coop = p_coop
	input_reader.player_slot = p_slot
	input_reader.is_coop = p_coop
	input_reader.reset()

	_rat_refs.assign(rats)
	global_position = spawn_pos
	velocity = Vector3.ZERO
	pounce_state = PounceState.READY
	pounce_cooldown_left = 0.0
	sense_cooldown_left = 0.0
	_state_timer = 0.0
	is_chasing_ai = false
	is_camp_exhausted = false
	_step_timer = 0.0
	_was_on_floor = true
	if _fur_mat:
		_fur_mat.albedo_color = Color(0.32, 0.36, 0.46) if p_slot == 2 else Color(0.86, 0.45, 0.16)

	_facing_yaw = PI * 0.5
	if _visual_root:
		_visual_root.rotation.y = _facing_yaw
	if camera_rig:
		camera_rig.set_active(is_player, not is_coop)
		camera_rig.reset_orientation(_facing_yaw, -0.26)


func is_in_recovery() -> bool:
	return pounce_state == PounceState.RECOVERY


func is_pouncing() -> bool:
	return pounce_state == PounceState.WINDUP or pounce_state == PounceState.LUNGING


func get_facing_direction() -> Vector3:
	return Vector3(-sin(_facing_yaw), 0.0, -cos(_facing_yaw)).normalized()


func get_facing_yaw() -> float:
	return _facing_yaw


func get_network_state() -> Dictionary:
	var lunge_phase := "lunge"
	if pounce_state == PounceState.WINDUP:
		lunge_phase = "windup"
	elif pounce_state == PounceState.RECOVERY:
		lunge_phase = "recovery"
	return {
		"pounce_state": int(pounce_state),
		"pounce_cd": pounce_cooldown_left,
		"sense_cd": sense_cooldown_left,
		"anim_state": animator.current_state_name if animator != null else "idle",
		"lunge_phase": lunge_phase,
	}


func apply_network_state(pos: Vector3, vel: Vector3, yaw: float, state: Dictionary) -> void:
	if not _has_net_state or global_position.distance_to(pos) > 4.0:
		global_position = pos
	_net_target_pos = pos
	_net_target_vel = vel
	_net_target_yaw = yaw
	_has_net_state = true

	pounce_state = int(state.get("pounce_state", int(PounceState.READY))) as PounceState
	pounce_cooldown_left = float(state.get("pounce_cd", pounce_cooldown_left))
	sense_cooldown_left = float(state.get("sense_cd", sense_cooldown_left))
	_net_anim_state = str(state.get("anim_state", "idle"))
	_net_anim_params = {
		"horiz_speed": Vector2(vel.x, vel.z).length(),
		"lunge_phase": str(state.get("lunge_phase", "lunge")),
	}


func _unhandled_input(event: InputEvent) -> void:
	if not is_player or not match_active:
		return
	if not input_reader.uses_mouse_look():
		return
	if event is InputEventMouseButton:
		if event.device == InputEvent.DEVICE_ID_EMULATION or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_queued_pounce = true
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				_queued_sense = true


func _physics_process(delta: float) -> void:
	if not match_active:
		return
	if is_remote_puppet:
		if _has_net_state:
			global_position = global_position.lerp(_net_target_pos, clampf(delta * 20.0, 0.0, 1.0))
			velocity = _net_target_vel
			_facing_yaw = lerp_angle(_facing_yaw, _net_target_yaw, clampf(delta * 20.0, 0.0, 1.0))
			if _visual_root:
				_visual_root.rotation.y = _facing_yaw
		if animator:
			animator.update_animation(delta, _net_anim_state, _net_anim_params)
		if is_authoritative_server:
			_check_rat_catch()
		return
	if not is_player:
		return

	var touch_ref := touch_controls if player_slot == 1 else null
	var input_vec := input_reader.get_move_vector(touch_ref)
	var basis := camera_rig.get_planar_basis()
	var move_dir := basis * Vector3(input_vec.x, 0.0, input_vec.y)
	move_dir.y = 0.0
	var mag := clampf(input_vec.length(), 0.0, 1.0)
	if move_dir.length() > 0.001:
		move_dir = move_dir.normalized() * mag

	var wants_pounce := _queued_pounce or input_reader.is_just_pressed("pounce") or (touch_ref != null and touch_ref.visible and touch_ref.consume_pounce())
	var wants_sense := _queued_sense or input_reader.is_just_pressed("sound_ping") or (touch_ref != null and touch_ref.visible and touch_ref.consume_ping())
	var wants_jump := input_reader.is_just_pressed("jump") or (touch_ref != null and touch_ref.visible and touch_ref.consume_jump())
	_queued_pounce = false
	_queued_sense = false
	var pounce_aim := camera_rig.get_look_direction()

	drive_input(move_dir, wants_pounce, pounce_aim, wants_sense, delta, wants_jump)


func drive_input(
	move_dir: Vector3,
	wants_pounce: bool,
	pounce_aim: Vector3,
	wants_sense: bool,
	delta: float,
	wants_jump: bool = false
) -> void:
	if pounce_cooldown_left > 0.0:
		pounce_cooldown_left = maxf(pounce_cooldown_left - delta, 0.0)
	if sense_cooldown_left > 0.0:
		sense_cooldown_left = maxf(sense_cooldown_left - delta, 0.0)

	# Active Sound Ping Sense
	if wants_sense and sense_cooldown_left <= 0.0:
		sense_cooldown_left = SENSE_COOLDOWN
		active_sense_requested.emit(global_position)

	# Trigger Pounce
	if wants_pounce and pounce_state == PounceState.READY and pounce_cooldown_left <= 0.0:
		pounce_state = PounceState.WINDUP
		_state_timer = POUNCE_WINDUP_TIME
		pounce_cooldown_left = POUNCE_COOLDOWN
		var aim := Vector3(pounce_aim.x, 0.0, pounce_aim.z)
		if aim.length() > 0.05:
			_pounce_dir = aim.normalized()
		else:
			_pounce_dir = Vector3(-sin(_facing_yaw), 0.0, -cos(_facing_yaw)).normalized()
		_facing_yaw = atan2(-_pounce_dir.x, -_pounce_dir.z)
		pounce_started.emit()

	# State machine for movement & pounce
	var horiz_vel := Vector3.ZERO
	match pounce_state:
		PounceState.READY:
			var speed := CHASE_SPEED if (is_player or is_chasing_ai) else PATROL_SPEED
			if is_camp_exhausted:
				speed *= 0.68
			horiz_vel = move_dir * speed
		PounceState.WINDUP:
			_state_timer -= delta
			horiz_vel = Vector3.ZERO
			if _state_timer <= 0.0:
				pounce_state = PounceState.LUNGING
				_state_timer = POUNCE_LUNGE_TIME
		PounceState.LUNGING:
			_state_timer -= delta
			horiz_vel = _pounce_dir * POUNCE_SPEED
			if _state_timer <= 0.0:
				pounce_state = PounceState.RECOVERY
				_state_timer = POUNCE_RECOVERY_TIME
				pounce_missed.emit()
		PounceState.RECOVERY:
			_state_timer -= delta
			horiz_vel = move_dir * RECOVERY_SPEED
			if _state_timer <= 0.0:
				pounce_state = PounceState.READY

	var speed_mult := 1.0 if is_on_floor() else JUMP_LONG_BOOST
	var accel := 22.0 if pounce_state == PounceState.LUNGING else (14.0 if is_on_floor() else 6.5)
	velocity.x = lerpf(velocity.x, horiz_vel.x * speed_mult, clampf(delta * accel, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, horiz_vel.z * speed_mult, clampf(delta * accel, 0.0, 1.0))

	var was_on_floor_pre := is_on_floor()
	var did_jump := false
	if was_on_floor_pre:
		if velocity.y < 0.0:
			velocity.y = 0.0
		if wants_jump and pounce_state == PounceState.READY:
			velocity.y = JUMP_VELOCITY
			did_jump = true
	else:
		velocity.y -= GRAVITY * delta

	floor_snap_length = 0.25 if velocity.y <= 0.05 else 0.0
	move_and_slide()

	if did_jump:
		jumped.emit(global_position)
	elif not _was_on_floor and is_on_floor():
		landed.emit(global_position)
	_was_on_floor = is_on_floor()

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var is_running := (is_player or is_chasing_ai) and horiz_speed > 5.0
	if is_on_floor() and pounce_state == PounceState.READY and horiz_speed > 0.65:
		var step_interval := 0.22 if is_running else 0.34
		_step_timer += delta
		if _step_timer >= step_interval:
			_step_timer = 0.0
			stepped.emit(global_position, is_running)
	else:
		_step_timer = 0.14

	# Visual orientation & character animation
	if pounce_state == PounceState.READY or pounce_state == PounceState.RECOVERY:
		if move_dir.length() > 0.05:
			var target_yaw := atan2(-move_dir.x, -move_dir.z)
			_facing_yaw = lerp_angle(_facing_yaw, target_yaw, clampf(delta * 11.0, 0.0, 1.0))

	if _visual_root:
		_visual_root.rotation.y = _facing_yaw
	if animator:
		var anim_state := "idle"
		var lunge_phase := "lunge"
		if pounce_state != PounceState.READY:
			anim_state = "lunge"
			match pounce_state:
				PounceState.WINDUP:
					lunge_phase = "windup"
				PounceState.RECOVERY:
					lunge_phase = "recovery"
				_:
					lunge_phase = "lunge"
		elif not is_on_floor():
			anim_state = "jumping"
		elif is_running:
			anim_state = "running"
		elif horiz_speed > 0.4:
			anim_state = "walking"
		animator.update_animation(delta, anim_state, {
			"horiz_speed": horiz_speed,
			"lunge_phase": lunge_phase,
		})

	if is_authoritative_server:
		_check_rat_catch()


func _check_rat_catch() -> void:
	var catch_radius := 1.18 if pounce_state == PounceState.LUNGING else 0.84
	var space := get_world_3d().direct_space_state
	var from_pt := global_position + Vector3(0.0, 0.30, 0.0)

	for r in _rat_refs:
		if r == null or not is_instance_valid(r) or r.is_trapped:
			continue
		var rat_pos := r.global_position
		var flat_dist := Vector2(global_position.x - rat_pos.x, global_position.z - rat_pos.z).length()
		if flat_dist > catch_radius or absf(global_position.y - rat_pos.y) > 1.2:
			continue
		var to_pt := rat_pos + Vector3(0.0, 0.20, 0.0)
		var query := PhysicsRayQueryParameters3D.create(from_pt, to_pt, 1)
		if space.intersect_ray(query).is_empty():
			rat_caught_target.emit(r)
			rat_caught.emit()
			return


func _build_visual_mesh() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var custom_rig := AssetLibrary.instantiate_character_model("cat", custom_model_scene, custom_model_path)
	if custom_rig != null:
		custom_rig.name = "CustomCatModel"
		_visual_root.add_child(custom_rig)
		_body_node = custom_rig
		return

	_body_node = Node3D.new()
	_body_node.name = "BodyPose"
	_visual_root.add_child(_body_node)

	var base_fur := ProceduralMaterials.make_fur_mat("cat_fur_tex", Color(0.84, 0.84, 0.86), Color(1.0, 1.0, 1.0), 0.68)
	_fur_mat = base_fur.duplicate() as StandardMaterial3D
	_fur_mat.albedo_color = Color(0.86, 0.45, 0.16)

	var stripe_mat := ProceduralMaterials.make_fur_mat("cat_stripe_tex", Color(0.28, 0.14, 0.06), Color(0.38, 0.20, 0.08), 0.72)

	var belly_mat := ProceduralMaterials.make_fur_mat("cat_belly_tex", Color(0.92, 0.80, 0.64), Color(0.98, 0.90, 0.78), 0.74)

	var collar_mat := StandardMaterial3D.new()
	collar_mat.albedo_color = Color(0.86, 0.14, 0.20)
	collar_mat.roughness = 0.35

	var bell_mat := StandardMaterial3D.new()
	bell_mat.albedo_color = Color(0.96, 0.80, 0.26)
	bell_mat.metallic = 0.88
	bell_mat.roughness = 0.22

	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.75, 0.98, 0.25)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(0.65, 0.95, 0.15)
	eye_mat.emission_energy_multiplier = 1.65

	var pupil_mat := StandardMaterial3D.new()
	pupil_mat.albedo_color = Color(0.04, 0.04, 0.05)
	pupil_mat.roughness = 0.1

	var ear_pink_mat := StandardMaterial3D.new()
	ear_pink_mat.albedo_color = Color(0.92, 0.64, 0.68)
	ear_pink_mat.roughness = 0.58

	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = Color(0.26, 0.12, 0.14)
	nose_mat.roughness = 0.25

	var whisker_mat := StandardMaterial3D.new()
	whisker_mat.albedo_color = Color(0.95, 0.94, 0.92)
	whisker_mat.roughness = 0.4

	# Sculpted Feline Torso (Node3D pivot named "Torso" for CharacterAnimator)
	var torso_grp := Node3D.new()
	torso_grp.name = "Torso"
	torso_grp.position = Vector3(0.0, 0.52, 0.08)
	_body_node.add_child(torso_grp)

	var torso_cap := MeshInstance3D.new()
	var tcap := CapsuleMesh.new()
	tcap.radius = 0.24
	tcap.height = 1.02
	tcap.radial_segments = 24
	tcap.rings = 10
	torso_cap.mesh = tcap
	torso_cap.rotation.x = PI * 0.5
	torso_cap.scale = Vector3(1.12, 1.0, 0.92)
	torso_cap.material_override = _fur_mat
	torso_grp.add_child(torso_cap)

	var hip_sph := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.25
	hs.height = 0.48
	hs.radial_segments = 24
	hs.rings = 12
	hip_sph.mesh = hs
	hip_sph.scale = Vector3(1.06, 0.94, 1.12)
	hip_sph.position = Vector3(0.0, 0.01, 0.22)
	hip_sph.material_override = _fur_mat
	torso_grp.add_child(hip_sph)

	var belly_under := MeshInstance3D.new()
	var bsph := SphereMesh.new()
	bsph.radius = 0.20
	bsph.height = 0.36
	bsph.radial_segments = 20
	bsph.rings = 10
	belly_under.mesh = bsph
	belly_under.scale = Vector3(0.95, 0.65, 1.85)
	belly_under.position = Vector3(0.0, -0.09, -0.02)
	belly_under.material_override = belly_mat
	torso_grp.add_child(belly_under)

	# Tabby dorsal stripes
	for sz in [-0.14, 0.08, 0.28]:
		var stripe := MeshInstance3D.new()
		var st_torus := CylinderMesh.new()
		st_torus.top_radius = 0.246
		st_torus.bottom_radius = 0.246
		st_torus.height = 0.075
		st_torus.radial_segments = 24
		stripe.mesh = st_torus
		stripe.rotation.x = PI * 0.5
		stripe.scale = Vector3(1.08, 1.0, 0.94)
		stripe.position = Vector3(0.0, 0.04, sz)
		stripe.material_override = stripe_mat
		torso_grp.add_child(stripe)

	# Chest ruff
	var chest := MeshInstance3D.new()
	var chest_sph := SphereMesh.new()
	chest_sph.radius = 0.22
	chest_sph.height = 0.44
	chest_sph.radial_segments = 22
	chest_sph.rings = 12
	chest.mesh = chest_sph
	chest.scale = Vector3(1.0, 1.05, 0.95)
	chest.position = Vector3(0.0, 0.49, -0.34)
	chest.material_override = belly_mat
	_body_node.add_child(chest)

	# 4 Articulated Legs (upper limb + tapered foreleg + cream paw mitten)
	var leg_offsets := [
		Vector3(-0.20, 0.20, -0.26),
		Vector3(0.20, 0.20, -0.26),
		Vector3(-0.20, 0.20, 0.40),
		Vector3(0.20, 0.20, 0.40),
	]
	for i in leg_offsets.size():
		var leg_grp := Node3D.new()
		leg_grp.name = "Leg%d" % i
		leg_grp.position = leg_offsets[i]
		_body_node.add_child(leg_grp)

		var thigh := MeshInstance3D.new()
		var tsph := SphereMesh.new()
		tsph.radius = 0.115 if i >= 2 else 0.10
		tsph.height = 0.26
		tsph.radial_segments = 18
		tsph.rings = 10
		thigh.mesh = tsph
		thigh.position = Vector3(0.0, 0.12, 0.02 if i >= 2 else 0.0)
		thigh.material_override = _fur_mat
		leg_grp.add_child(thigh)

		var shin := MeshInstance3D.new()
		var leg_cyl := CylinderMesh.new()
		leg_cyl.top_radius = 0.080
		leg_cyl.bottom_radius = 0.064
		leg_cyl.height = 0.28
		leg_cyl.radial_segments = 16
		shin.mesh = leg_cyl
		shin.position = Vector3(0.0, -0.02, 0.0)
		shin.material_override = _fur_mat
		leg_grp.add_child(shin)

		var paw := MeshInstance3D.new()
		var psph := SphereMesh.new()
		psph.radius = 0.078
		psph.height = 0.11
		psph.radial_segments = 16
		psph.rings = 8
		paw.mesh = psph
		paw.scale = Vector3(1.0, 0.65, 1.32)
		paw.position = Vector3(0.0, -0.155, -0.03)
		paw.material_override = belly_mat
		leg_grp.add_child(paw)

	# Collar + Golden Bell
	var collar := MeshInstance3D.new()
	var collar_torus := TorusMesh.new()
	collar_torus.inner_radius = 0.19
	collar_torus.outer_radius = 0.255
	collar_torus.rings = 24
	collar_torus.ring_segments = 12
	collar.mesh = collar_torus
	collar.position = Vector3(0.0, 0.67, -0.37)
	collar.rotation.x = deg_to_rad(30.0)
	collar.material_override = collar_mat
	_body_node.add_child(collar)

	var bell := MeshInstance3D.new()
	var bell_sph := SphereMesh.new()
	bell_sph.radius = 0.055
	bell_sph.height = 0.11
	bell_sph.radial_segments = 16
	bell_sph.rings = 10
	bell.mesh = bell_sph
	bell.position = Vector3(0.0, 0.56, -0.52)
	bell.material_override = bell_mat
	_body_node.add_child(bell)

	# Head group (Cranium + Cheek Puffs + Muzzle + Nose + Whiskers + Inner/Outer Ears + Slit-Pupil Eyes)
	var head_grp := Node3D.new()
	head_grp.name = "Head"
	head_grp.position = Vector3(0.0, 0.80, -0.48)
	_body_node.add_child(head_grp)

	var head := MeshInstance3D.new()
	var head_sph := SphereMesh.new()
	head_sph.radius = 0.27
	head_sph.height = 0.50
	head_sph.radial_segments = 28
	head_sph.rings = 16
	head.mesh = head_sph
	head.scale = Vector3(1.06, 0.96, 1.02)
	head.material_override = _fur_mat
	head_grp.add_child(head)

	# Chin
	var chin := MeshInstance3D.new()
	var chin_sph := SphereMesh.new()
	chin_sph.radius = 0.085
	chin_sph.height = 0.12
	chin_sph.radial_segments = 16
	chin_sph.rings = 8
	chin.mesh = chin_sph
	chin.position = Vector3(0.0, -0.13, -0.20)
	chin.material_override = belly_mat
	head_grp.add_child(chin)

	# Nose
	var nose := MeshInstance3D.new()
	var nose_sph := SphereMesh.new()
	nose_sph.radius = 0.044
	nose_sph.height = 0.075
	nose_sph.radial_segments = 16
	nose_sph.rings = 10
	nose.mesh = nose_sph
	nose.scale = Vector3(1.15, 0.85, 0.85)
	nose.position = Vector3(0.0, -0.028, -0.278)
	nose.material_override = nose_mat
	head_grp.add_child(nose)

	# Ears (outer + pink inner), Cheek Muzzle Pads, Eyes (iris + slit pupil), Whiskers
	for side in [-1.0, 1.0]:
		var muzzle := MeshInstance3D.new()
		var msph := SphereMesh.new()
		msph.radius = 0.088
		msph.height = 0.14
		msph.radial_segments = 18
		msph.rings = 10
		muzzle.mesh = msph
		muzzle.position = Vector3(side * 0.068, -0.068, -0.225)
		muzzle.material_override = belly_mat
		head_grp.add_child(muzzle)

		var cheek_tuft := MeshInstance3D.new()
		var cts := SphereMesh.new()
		cts.radius = 0.115
		cts.height = 0.18
		cts.radial_segments = 18
		cts.rings = 10
		cheek_tuft.mesh = cts
		cheek_tuft.scale = Vector3(1.1, 0.78, 0.85)
		cheek_tuft.position = Vector3(side * 0.17, -0.05, -0.04)
		cheek_tuft.material_override = _fur_mat
		head_grp.add_child(cheek_tuft)

		var ear := MeshInstance3D.new()
		var ear_cone := CylinderMesh.new()
		ear_cone.top_radius = 0.014
		ear_cone.bottom_radius = 0.118
		ear_cone.height = 0.25
		ear_cone.radial_segments = 18
		ear.mesh = ear_cone
		ear.scale = Vector3(1.0, 1.0, 0.72)
		ear.position = Vector3(side * 0.165, 0.275, 0.02)
		ear.rotation.z = -side * 0.18
		ear.material_override = _fur_mat
		head_grp.add_child(ear)

		var ear_in := MeshInstance3D.new()
		var eic := CylinderMesh.new()
		eic.top_radius = 0.008
		eic.bottom_radius = 0.075
		eic.height = 0.18
		eic.radial_segments = 14
		ear_in.mesh = eic
		ear_in.scale = Vector3(1.0, 1.0, 0.45)
		ear_in.position = Vector3(side * 0.162, 0.258, -0.015)
		ear_in.rotation.z = -side * 0.18
		ear_in.material_override = ear_pink_mat
		head_grp.add_child(ear_in)

		var eye := MeshInstance3D.new()
		var eye_sph := SphereMesh.new()
		eye_sph.radius = 0.052
		eye_sph.height = 0.095
		eye_sph.radial_segments = 18
		eye_sph.rings = 10
		eye.mesh = eye_sph
		eye.scale = Vector3(1.0, 1.0, 0.65)
		eye.position = Vector3(side * 0.115, 0.045, -0.228)
		eye.material_override = eye_mat
		head_grp.add_child(eye)

		var pupil := MeshInstance3D.new()
		var ps := SphereMesh.new()
		ps.radius = 0.028
		ps.height = 0.078
		ps.radial_segments = 12
		ps.rings = 8
		pupil.mesh = ps
		pupil.scale = Vector3(0.45, 1.0, 0.5)
		pupil.position = Vector3(side * 0.117, 0.045, -0.256)
		pupil.material_override = pupil_mat
		head_grp.add_child(pupil)

		for wi in 3:
			var whisk := MeshInstance3D.new()
			var wc := CylinderMesh.new()
			wc.top_radius = 0.003
			wc.bottom_radius = 0.005
			wc.height = 0.24
			wc.radial_segments = 6
			whisk.mesh = wc
			whisk.position = Vector3(side * 0.16, -0.068 + float(wi - 1) * 0.022, -0.225)
			whisk.rotation = Vector3(0.0, side * 0.22, side * (PI * 0.5 + float(wi - 1) * 0.14))
			whisk.material_override = whisker_mat
			head_grp.add_child(whisk)

	# Curved multi-segment Tail with cream tip (Node3D pivot named "Tail" for CharacterAnimator)
	var tail_grp := Node3D.new()
	tail_grp.name = "Tail"
	tail_grp.position = Vector3(0.0, 0.58, 0.50)
	tail_grp.rotation.x = deg_to_rad(-34.0)
	_body_node.add_child(tail_grp)

	var tr := [0.072, 0.062, 0.052, 0.042]
	var ty := 0.10
	var tz := 0.0
	var tpitch := 0.0
	for si in 4:
		var seg := MeshInstance3D.new()
		var scyl := CylinderMesh.new()
		scyl.top_radius = tr[si] * 0.86
		scyl.bottom_radius = tr[si]
		scyl.height = 0.22
		scyl.radial_segments = 16
		seg.mesh = scyl
		seg.position = Vector3(0.0, ty, tz)
		seg.rotation.x = tpitch
		seg.material_override = belly_mat if si == 3 else _fur_mat
		tail_grp.add_child(seg)
		tpitch -= 0.18
		ty += 0.185 * cos(tpitch)
		tz += 0.185 * sin(tpitch)
