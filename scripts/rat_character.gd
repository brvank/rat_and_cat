class_name RatCharacter
extends CharacterBody3D

const ProceduralMaterials := preload("res://scripts/procedural_materials.gd")

signal sound_ping_emitted(world_pos: Vector3, radius: float, intensity: float, source_tag: String)
signal partner_rescued(rescued_rat: RatCharacter)
signal stepped(world_pos: Vector3, is_sprinting: bool)
signal jumped(world_pos: Vector3)
signal landed(world_pos: Vector3)
signal squeeze_changed(squeezed: bool)
signal climb_stepped(world_pos: Vector3)

const WALK_SPEED := 4.6
const SQUEEZE_SPEED := 3.6
const SPRINT_SPEED := 7.6
const CLIMB_SPEED := 3.8
const JUMP_VELOCITY := 5.5
const GRAVITY := 18.0

const MAX_STAMINA := 100.0
const STAMINA_DRAIN := 28.0
const STAMINA_REGEN := 18.0
const STAMINA_REGEN_DELAY := 0.65
const SPRINT_PING_INTERVAL := 0.60
const RESCUE_DURATION := 1.4

var is_player: bool = false
var is_remote_puppet: bool = false
var is_authoritative_server: bool = true
var player_slot: int = 1
var is_coop: bool = false
var match_active: bool = false
var wants_chew_input: bool = false

var stamina: float = MAX_STAMINA
var is_sprinting: bool = false
var is_squeezed: bool = false
var is_chewing: bool = false
var is_climbing: bool = false
var is_trapped: bool = false
var is_rescuing: bool = false
var rescue_progress: float = 0.0

@export_group("Character Model & Animation")
@export var custom_model_scene: PackedScene
@export var custom_model_path: String = ""
@export var animation_overrides: Dictionary = {}

var exit_vent: ExitVent = null
var exit_vents: Array[ExitVent] = []
var partner_rat: RatCharacter = null
var camera_rig: ThirdPersonCamera
var touch_controls: TouchControls = null
var input_reader: PlayerInput = PlayerInput.new()
var animator: CharacterAnimator

var _squeeze_toggled: bool = false
var _stamina_regen_wait: float = 0.0
var _sprint_ping_timer: float = 0.0
var _sprint_locked: bool = false
var _chew_wiggle_time: float = 0.0
var _step_timer: float = 0.0
var _climb_step_timer: float = 0.0
var _was_on_floor: bool = true
var _overlapping_climbables: Array[ClimbableSurface] = []
var _climb_timer: float = 0.0
var _climb_regrab_cooldown: float = 0.0

var _col_shape: CollisionShape3D
var _stand_shape: CapsuleShape3D
var _squeeze_shape: CapsuleShape3D
var _ceiling_check_shape: SphereShape3D

var _visual_root: Node3D
var _body_node: Node3D
var _fur_mat: StandardMaterial3D
var _cage_node: Node3D
var _facing_yaw: float = 0.0
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_vel: Vector3 = Vector3.ZERO
var _net_target_yaw: float = 0.0
var _net_anim_state: String = "idle"
var _net_anim_params: Dictionary = {}
var _has_net_state: bool = false


func _ready() -> void:
	add_to_group(&"rat")
	collision_layer = 2
	collision_mask = 1 | 4 # World and Cat (clutter scatters via sensor without snagging Rat)
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.25

	_squeeze_shape = CapsuleShape3D.new()
	_squeeze_shape.radius = 0.14
	_squeeze_shape.height = 0.28

	_ceiling_check_shape = SphereShape3D.new()
	_ceiling_check_shape.radius = 0.17

	if has_node("CollisionShape3D") and has_node("VisualRoot"):
		_col_shape = $CollisionShape3D as CollisionShape3D
		_stand_shape = _col_shape.shape as CapsuleShape3D
		if _stand_shape == null:
			_stand_shape = CapsuleShape3D.new()
			_stand_shape.radius = 0.19
			_stand_shape.height = 0.48
			_col_shape.shape = _stand_shape
		_visual_root = $VisualRoot as Node3D
		_body_node = _visual_root.get_node_or_null("BodyPose") as Node3D
		var custom_rig := AssetLibrary.instantiate_character_model("rat", custom_model_scene, custom_model_path)
		if custom_rig != null:
			if _body_node != null:
				_body_node.queue_free()
			custom_rig.name = "CustomRatModel"
			_visual_root.add_child(custom_rig)
			_body_node = custom_rig
		else:
			var torso_cap := _visual_root.get_node_or_null("BodyPose/Torso/BodyCapsule") as MeshInstance3D
			if torso_cap != null and torso_cap.material_override is StandardMaterial3D:
				_fur_mat = (torso_cap.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
				var base_fur := ProceduralMaterials.make_fur_mat("rat_fur_tex", Color(0.84, 0.84, 0.86), Color(1.0, 1.0, 1.0), 0.78)
				_fur_mat.albedo_texture = base_fur.albedo_texture
				_fur_mat.normal_enabled = base_fur.normal_enabled
				_fur_mat.normal_texture = base_fur.normal_texture
				_fur_mat.normal_scale = base_fur.normal_scale
				_fur_mat.uv1_triplanar = true
				_fur_mat.uv1_scale = base_fur.uv1_scale
				_apply_fur_mat_recursive(_body_node, torso_cap.material_override, _fur_mat)
		_cage_node = get_node_or_null("TrappedCage") as Node3D
	else:
		_stand_shape = CapsuleShape3D.new()
		_stand_shape.radius = 0.19
		_stand_shape.height = 0.48

		_col_shape = CollisionShape3D.new()
		_col_shape.shape = _stand_shape
		_col_shape.position.y = 0.24
		add_child(_col_shape)

		_build_visual_mesh()

	animator = get_node_or_null("CharacterAnimator") as CharacterAnimator
	if animator == null:
		animator = CharacterAnimator.new()
		animator.name = "CharacterAnimator"
		add_child(animator)
	animator.walk_reference_speed = WALK_SPEED
	animator.run_reference_speed = SPRINT_SPEED
	animator.climb_reference_speed = CLIMB_SPEED
	animator.configure(_visual_root, _body_node, true, animation_overrides)

	camera_rig = get_node_or_null("CameraRig") as ThirdPersonCamera
	if camera_rig == null:
		camera_rig = ThirdPersonCamera.new()
		camera_rig.name = "CameraRig"
		add_child(camera_rig)
	camera_rig.base_height = 0.46
	camera_rig.spring_length = 2.5
	camera_rig.min_pitch_deg = -45.0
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


func configure(player_controlled: bool, spawn_pos: Vector3, vents: Array, p_slot: int = 1, p_coop: bool = false) -> void:
	is_player = player_controlled
	is_remote_puppet = false
	is_authoritative_server = true
	wants_chew_input = false
	_has_net_state = false
	player_slot = p_slot
	is_coop = p_coop
	input_reader.player_slot = p_slot
	input_reader.is_coop = p_coop
	input_reader.reset()

	exit_vents.assign(vents)
	exit_vent = exit_vents[0] if not exit_vents.is_empty() else null
	global_position = spawn_pos
	velocity = Vector3.ZERO
	stamina = MAX_STAMINA
	is_sprinting = false
	is_squeezed = false
	_squeeze_toggled = false
	is_chewing = false
	is_climbing = false
	is_trapped = false
	is_rescuing = false
	rescue_progress = 0.0
	if _cage_node:
		_cage_node.visible = false
	if _fur_mat:
		_fur_mat.albedo_color = Color(0.64, 0.45, 0.30) if p_slot == 2 else Color(0.46, 0.48, 0.53)

	_overlapping_climbables.clear()
	_climb_timer = 0.0
	_climb_regrab_cooldown = 0.0
	_sprint_locked = false
	_stamina_regen_wait = 0.0
	_sprint_ping_timer = 0.0
	_step_timer = 0.0
	_climb_step_timer = 0.0
	_was_on_floor = true
	var under_cover := has_low_ceiling()
	_squeeze_toggled = under_cover
	_apply_squeeze_state(under_cover)

	# Face roughly toward the center of the room
	var to_center := Vector3(0.0, 0.0, 0.0) - Vector3(spawn_pos.x, 0.0, spawn_pos.z)
	if to_center.length() > 0.1:
		_facing_yaw = atan2(-to_center.x, -to_center.z)
		if _visual_root:
			_visual_root.rotation.y = _facing_yaw
	if camera_rig:
		camera_rig.set_active(is_player, not is_coop)
		camera_rig.reset_orientation(_facing_yaw, -0.24)


func get_noise_level() -> float:
	if is_chewing:
		return 1.0
	if is_sprinting and velocity.length() > 2.0:
		return 0.85
	if velocity.length() > 1.2 and not is_squeezed:
		return 0.35
	return 0.08


func is_sprint_locked() -> bool:
	return _sprint_locked


func can_climb() -> bool:
	return not _overlapping_climbables.is_empty()


func get_facing_yaw() -> float:
	return _facing_yaw


func get_network_state() -> Dictionary:
	return {
		"stamina": stamina,
		"is_sprinting": is_sprinting,
		"is_squeezed": is_squeezed,
		"is_chewing": is_chewing,
		"is_climbing": is_climbing,
		"wants_chew": wants_chew_input,
		"anim_state": animator.current_state_name if animator != null else "idle",
	}


func apply_network_state(pos: Vector3, vel: Vector3, yaw: float, state: Dictionary) -> void:
	if not _has_net_state or global_position.distance_to(pos) > 4.0:
		global_position = pos
	_net_target_pos = pos
	_net_target_vel = vel
	_net_target_yaw = yaw
	_has_net_state = true

	stamina = float(state.get("stamina", stamina))
	is_sprinting = bool(state.get("is_sprinting", false))
	is_chewing = bool(state.get("is_chewing", false))
	is_climbing = bool(state.get("is_climbing", false))
	wants_chew_input = bool(state.get("wants_chew", false))
	var next_sq := bool(state.get("is_squeezed", false))
	if next_sq != is_squeezed:
		_apply_squeeze_state(next_sq)
	_net_anim_state = str(state.get("anim_state", "idle"))
	_net_anim_params = {
		"horiz_speed": Vector2(vel.x, vel.z).length(),
		"climb_speed": vel.y,
		"is_squeezed": is_squeezed,
		"is_chewing": is_chewing,
	}


func get_active_chew_vent() -> ExitVent:
	for v in exit_vents:
		if v != null and is_instance_valid(v) and not v.is_open and v.is_rat_in_chew_zone(self):
			return v
	return null


func can_chew_vent() -> bool:
	return get_active_chew_vent() != null


func is_near_trapped_partner() -> bool:
	return partner_rat != null and is_instance_valid(partner_rat) and partner_rat.is_trapped and global_position.distance_to(partner_rat.global_position) <= 1.85


func set_trapped(trapped: bool) -> void:
	is_trapped = trapped
	rescue_progress = 0.0
	if trapped:
		is_sprinting = false
		is_chewing = false
		is_climbing = false
		velocity = Vector3.ZERO
	if _cage_node:
		_cage_node.visible = trapped


func add_rescue_progress(delta: float) -> void:
	if not is_trapped:
		return
	rescue_progress = minf(rescue_progress + delta, RESCUE_DURATION)
	if rescue_progress >= RESCUE_DURATION:
		set_trapped(false)
		sound_ping_emitted.emit(global_position, 5.5, 0.65, "rescue")
		partner_rescued.emit(self)


func register_climbable(climbable: ClimbableSurface, entered: bool) -> void:
	if entered:
		if not _overlapping_climbables.has(climbable):
			_overlapping_climbables.append(climbable)
	else:
		_overlapping_climbables.erase(climbable)
		if _overlapping_climbables.is_empty():
			is_climbing = false


func force_exit_climb() -> void:
	is_climbing = false
	_climb_regrab_cooldown = 0.35


func has_low_ceiling() -> bool:
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _ceiling_check_shape
	query.collision_mask = 1 # World
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, 0.36, 0.0))
	return not space.intersect_shape(query, 1).is_empty()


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
		return
	if not is_player:
		return

	var touch_ref := touch_controls if player_slot == 1 else null
	if input_reader.is_just_pressed("squeeze") or (touch_ref != null and touch_ref.visible and touch_ref.consume_squeeze()):
		_squeeze_toggled = not _squeeze_toggled

	var input_vec := input_reader.get_move_vector(touch_ref)
	var basis := camera_rig.get_planar_basis()
	var move_dir := (basis * Vector3(input_vec.x, 0.0, input_vec.y))
	move_dir.y = 0.0
	var mag := clampf(input_vec.length(), 0.0, 1.0)
	if move_dir.length() > 0.001:
		move_dir = move_dir.normalized() * mag

	var wants_sprint := input_reader.is_pressed("sprint") or (touch_ref != null and touch_ref.visible and touch_ref.sprint_held)
	var wants_chew := input_reader.is_pressed("interact") or (touch_ref != null and touch_ref.visible and touch_ref.chew_held)
	var wants_jump := input_reader.is_just_pressed("jump") or (touch_ref != null and touch_ref.visible and touch_ref.consume_jump())
	var climb_dir_y := clampf(-input_vec.y, -1.0, 1.0)

	var ceiling_clear := not has_low_ceiling()
	var will_chew := wants_chew and (is_near_trapped_partner() or get_active_chew_vent() != null)
	var sprinting_now := wants_sprint and move_dir.length() > 0.05 and not _sprint_locked and stamina > 0.5 and not will_chew

	# Auto-stand when jumping from squeeze (outside of sprint) if ceiling is clear
	if wants_jump and not sprinting_now and _squeeze_toggled and ceiling_clear:
		_squeeze_toggled = false

	# Temporarily stand up while sprinting, climbing, or airborne mid-sprint-jump, preserving _squeeze_toggled
	var effective_squeeze := _squeeze_toggled
	if effective_squeeze and ceiling_clear:
		if is_climbing or sprinting_now or (not is_on_floor() and not is_squeezed):
			effective_squeeze = false

	drive_input(move_dir, wants_sprint, effective_squeeze, wants_chew, delta, wants_jump, climb_dir_y)


func drive_input(
	move_dir: Vector3,
	wants_sprint: bool,
	wants_squeeze: bool,
	wants_chew: bool,
	delta: float,
	wants_jump: bool = false,
	climb_dir_y: float = 0.0
) -> void:
	if is_trapped:
		is_sprinting = false
		is_chewing = false
		is_climbing = false
		is_rescuing = false
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = 0.0
		move_and_slide()
		return

	if _climb_regrab_cooldown > 0.0:
		_climb_regrab_cooldown = maxf(_climb_regrab_cooldown - delta, 0.0)

	# 1. Handle Squeeze & ceiling clearance check
	var next_squeeze := wants_squeeze
	if not next_squeeze and is_squeezed and has_low_ceiling():
		next_squeeze = true
	if next_squeeze != is_squeezed:
		_apply_squeeze_state(next_squeeze)
		squeeze_changed.emit(next_squeeze)

	# 2. Handle Partner Rescue & Vent Chewing
	is_chewing = false
	is_rescuing = false
	wants_chew_input = wants_chew
	var active_chew_vent := get_active_chew_vent()
	if wants_chew and is_near_trapped_partner():
		is_rescuing = true
		is_climbing = false
		if is_authoritative_server:
			partner_rat.add_rescue_progress(delta)
		_chew_wiggle_time += delta * 24.0
		move_dir = Vector3.ZERO
	elif wants_chew and active_chew_vent != null:
		exit_vent = active_chew_vent
		is_chewing = true
		is_climbing = false
		if is_authoritative_server:
			active_chew_vent.add_chew_progress(delta)
		_chew_wiggle_time += delta * 24.0
		move_dir = Vector3.ZERO

	# 3. Handle Climbable engagement / traversal
	var active_climb: ClimbableSurface = _overlapping_climbables[0] if not _overlapping_climbables.is_empty() else null
	if active_climb == null or is_chewing or is_squeezed:
		is_climbing = false
	elif not is_climbing and _climb_regrab_cooldown <= 0.0:
		if wants_jump or climb_dir_y > 0.25 or (not is_on_floor() and move_dir.length() > 0.15):
			is_climbing = true
			_climb_timer = 0.0
			wants_jump = false # Consumed by grabbing the climbable

	# 4. Handle Stamina & Sprint
	var is_moving := move_dir.length() > 0.05
	if stamina <= 0.5:
		_sprint_locked = true
	elif stamina >= 15.0:
		_sprint_locked = false

	var can_sprint := wants_sprint and is_moving and not is_squeezed and not is_chewing and not is_climbing and not _sprint_locked
	is_sprinting = can_sprint

	if is_sprinting:
		stamina = maxf(stamina - STAMINA_DRAIN * delta, 0.0)
		_stamina_regen_wait = STAMINA_REGEN_DELAY
		_sprint_ping_timer += delta
		if _sprint_ping_timer >= SPRINT_PING_INTERVAL:
			_sprint_ping_timer = 0.0
			sound_ping_emitted.emit(global_position, 6.8, 0.72, "sprint")
	else:
		_sprint_ping_timer = 0.25
		if _stamina_regen_wait > 0.0:
			_stamina_regen_wait -= delta
		else:
			stamina = minf(stamina + STAMINA_REGEN * delta, MAX_STAMINA)

	# 5. Velocity & Vertical Platforming
	var was_on_floor_pre := is_on_floor()
	var did_jump := false
	if is_climbing and active_climb != null:
		_climb_timer += delta
		floor_snap_length = 0.0
		velocity.x = lerpf(velocity.x, move_dir.x * 2.2, clampf(delta * 12.0, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, move_dir.z * 2.2, clampf(delta * 12.0, 0.0, 1.0))
		velocity.y = climb_dir_y * CLIMB_SPEED
		if absf(climb_dir_y) > 0.15:
			_climb_step_timer += delta
			if _climb_step_timer >= 0.24:
				_climb_step_timer = 0.0
				climb_stepped.emit(global_position)

		if wants_jump and _climb_timer > 0.20:
			is_climbing = false
			_climb_regrab_cooldown = 0.35
			velocity.y = JUMP_VELOCITY * 0.90
			did_jump = true
		elif global_position.y >= active_climb.top_y - 0.14 and climb_dir_y > 0.05:
			var exit_dir := active_climb.ledge_exit_dir
			if exit_dir.length() < 0.05:
				exit_dir = Vector3(-sin(_facing_yaw), 0.0, -cos(_facing_yaw)).normalized()
			is_climbing = false
			_climb_regrab_cooldown = 0.35
			global_position = Vector3(global_position.x, active_climb.top_y + 0.10, global_position.z) + exit_dir * 0.65
			velocity = Vector3.ZERO
		elif climb_dir_y < -0.15 and is_on_floor():
			is_climbing = false
			_climb_regrab_cooldown = 0.25
	else:
		var target_speed := WALK_SPEED
		if is_sprinting:
			target_speed = SPRINT_SPEED
		elif is_squeezed:
			target_speed = SQUEEZE_SPEED

		var horiz := move_dir * target_speed
		velocity.x = lerpf(velocity.x, horiz.x, clampf(delta * 16.0, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, horiz.z, clampf(delta * 16.0, 0.0, 1.0))

		if was_on_floor_pre:
			if velocity.y < 0.0:
				velocity.y = 0.0
			if wants_jump and not is_squeezed and not is_chewing and not has_low_ceiling():
				velocity.y = JUMP_VELOCITY
				did_jump = true
		else:
			velocity.y -= GRAVITY * delta

		floor_snap_length = 0.25 if velocity.y <= 0.05 else 0.0

	move_and_slide()

	if did_jump:
		jumped.emit(global_position)
	elif not _was_on_floor and is_on_floor() and not is_climbing:
		landed.emit(global_position)
	_was_on_floor = is_on_floor()

	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and not is_climbing and not is_chewing and horiz_speed > 0.6:
		var step_interval := 0.17 if is_sprinting else (0.36 if is_squeezed else 0.26)
		_step_timer += delta
		if _step_timer >= step_interval:
			_step_timer = 0.0
			stepped.emit(global_position, is_sprinting)
	else:
		_step_timer = 0.12

	# Push light clutter bodies gently
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		if collider is RigidBody3D:
			var rb := collider as RigidBody3D
			var push_dir := -col.get_normal()
			push_dir.y = 0.15
			rb.apply_central_impulse(push_dir.normalized() * 0.45)

	# 6. Visual orientation & character animation
	if is_moving:
		var target_yaw := atan2(-move_dir.x, -move_dir.z)
		_facing_yaw = lerp_angle(_facing_yaw, target_yaw, clampf(delta * 14.0, 0.0, 1.0))
	elif is_chewing and exit_vent != null:
		var to_vent := exit_vent.global_position - global_position
		_facing_yaw = lerp_angle(_facing_yaw, atan2(-to_vent.x, -to_vent.z), clampf(delta * 12.0, 0.0, 1.0))

	if _visual_root:
		_visual_root.rotation.y = _facing_yaw
	if animator:
		var anim_state := "idle"
		if is_climbing:
			anim_state = "climbing"
		elif not is_on_floor():
			anim_state = "jumping"
		elif is_sprinting and horiz_speed > 0.6:
			anim_state = "running"
		elif horiz_speed > 0.35:
			anim_state = "walking"
		animator.update_animation(delta, anim_state, {
			"horiz_speed": horiz_speed,
			"climb_speed": velocity.y,
			"is_squeezed": is_squeezed,
			"is_chewing": is_chewing or is_rescuing,
		})


func _apply_squeeze_state(squeezed: bool) -> void:
	is_squeezed = squeezed
	if _col_shape:
		if squeezed:
			_col_shape.shape = _squeeze_shape
			_col_shape.position.y = 0.14
		else:
			_col_shape.shape = _stand_shape
			_col_shape.position.y = 0.24
	if camera_rig:
		if squeezed:
			camera_rig.set_rig_profile(0.24, 1.85)
		else:
			camera_rig.set_rig_profile(0.46, 2.5)


func _build_visual_mesh() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	var custom_rig := AssetLibrary.instantiate_character_model("rat", custom_model_scene, custom_model_path)
	if custom_rig != null:
		custom_rig.name = "CustomRatModel"
		_visual_root.add_child(custom_rig)
		_body_node = custom_rig
	else:
		_body_node = Node3D.new()
		_body_node.name = "BodyPose"
		_visual_root.add_child(_body_node)

		var base_fur := ProceduralMaterials.make_fur_mat("rat_fur_tex", Color(0.84, 0.84, 0.86), Color(1.0, 1.0, 1.0), 0.78)
		_fur_mat = base_fur.duplicate() as StandardMaterial3D
		_fur_mat.albedo_color = Color(0.46, 0.48, 0.53)

		var belly_mat := _fur_mat.duplicate() as StandardMaterial3D
		belly_mat.albedo_color = Color(0.76, 0.76, 0.79)

		var pink_mat := StandardMaterial3D.new()
		pink_mat.albedo_color = Color(0.92, 0.62, 0.66)
		pink_mat.roughness = 0.52

		var nose_mat := StandardMaterial3D.new()
		nose_mat.albedo_color = Color(0.95, 0.50, 0.58)
		nose_mat.roughness = 0.22

		var eye_mat := StandardMaterial3D.new()
		eye_mat.albedo_color = Color(0.05, 0.05, 0.07)
		eye_mat.roughness = 0.08
		eye_mat.metallic = 0.15

		var glint_mat := StandardMaterial3D.new()
		glint_mat.albedo_color = Color.WHITE
		glint_mat.emission_enabled = true
		glint_mat.emission = Color.WHITE
		glint_mat.emission_energy_multiplier = 1.2

		var whisker_mat := StandardMaterial3D.new()
		whisker_mat.albedo_color = Color(0.88, 0.88, 0.90)
		whisker_mat.roughness = 0.45

		# Sculpted Torso assembly (Node3D pivot named "Torso" for CharacterAnimator)
		var torso_grp := Node3D.new()
		torso_grp.name = "Torso"
		torso_grp.position = Vector3(0.0, 0.16, 0.04)
		_body_node.add_child(torso_grp)

		var body := MeshInstance3D.new()
		var body_cap := CapsuleMesh.new()
		body_cap.radius = 0.145
		body_cap.height = 0.48
		body_cap.radial_segments = 24
		body_cap.rings = 10
		body.mesh = body_cap
		body.rotation.x = PI * 0.5
		body.scale = Vector3(1.06, 1.0, 0.92)
		body.material_override = _fur_mat
		torso_grp.add_child(body)

		var haunch := MeshInstance3D.new()
		var haunch_sph := SphereMesh.new()
		haunch_sph.radius = 0.16
		haunch_sph.height = 0.30
		haunch_sph.radial_segments = 24
		haunch_sph.rings = 12
		haunch.mesh = haunch_sph
		haunch.scale = Vector3(1.02, 0.92, 1.15)
		haunch.position = Vector3(0.0, 0.01, 0.10)
		haunch.material_override = _fur_mat
		torso_grp.add_child(haunch)

		var belly := MeshInstance3D.new()
		var belly_sph := SphereMesh.new()
		belly_sph.radius = 0.125
		belly_sph.height = 0.25
		belly_sph.radial_segments = 20
		belly_sph.rings = 10
		belly.mesh = belly_sph
		belly.scale = Vector3(0.94, 0.65, 1.65)
		belly.position = Vector3(0.0, -0.055, -0.01)
		belly.material_override = belly_mat
		torso_grp.add_child(belly)

		# 4 articulated paws (upper furred limb + lower pink ankle + sculpted paw)
		var leg_offsets := [
			Vector3(-0.095, 0.06, -0.11),
			Vector3(0.095, 0.06, -0.11),
			Vector3(-0.10, 0.06, 0.15),
			Vector3(0.10, 0.06, 0.15),
		]
		for i in leg_offsets.size():
			var leg_grp := Node3D.new()
			leg_grp.name = "Leg%d" % i
			leg_grp.position = leg_offsets[i]
			_body_node.add_child(leg_grp)

			var thigh := MeshInstance3D.new()
			var thigh_sph := SphereMesh.new()
			thigh_sph.radius = 0.044 if i >= 2 else 0.036
			thigh_sph.height = 0.095
			thigh_sph.radial_segments = 16
			thigh_sph.rings = 8
			thigh.mesh = thigh_sph
			thigh.position = Vector3(0.0, 0.035, 0.0)
			thigh.material_override = _fur_mat
			leg_grp.add_child(thigh)

			var shin := MeshInstance3D.new()
			var shin_cyl := CylinderMesh.new()
			shin_cyl.top_radius = 0.026
			shin_cyl.bottom_radius = 0.020
			shin_cyl.height = 0.075
			shin_cyl.radial_segments = 14
			shin.mesh = shin_cyl
			shin.position = Vector3(0.0, -0.015, 0.0)
			shin.material_override = pink_mat
			leg_grp.add_child(shin)

			var paw := MeshInstance3D.new()
			var paw_sph := SphereMesh.new()
			paw_sph.radius = 0.028
			paw_sph.height = 0.04
			paw_sph.radial_segments = 14
			paw_sph.rings = 8
			paw.mesh = paw_sph
			paw.scale = Vector3(0.95, 0.55, 1.45)
			paw.position = Vector3(0.0, -0.048, -0.018)
			paw.material_override = pink_mat
			leg_grp.add_child(paw)

		# Head group (Cranium + Cheeks + Tapered Snout + Nose + Whiskers + Detailed Ears + Glossy Eyes)
		var head_grp := Node3D.new()
		head_grp.name = "Head"
		head_grp.position = Vector3(0.0, 0.195, -0.20)
		_body_node.add_child(head_grp)

		var head := MeshInstance3D.new()
		var head_sph := SphereMesh.new()
		head_sph.radius = 0.115
		head_sph.height = 0.22
		head_sph.radial_segments = 24
		head_sph.rings = 14
		head.mesh = head_sph
		head.scale = Vector3(1.0, 0.94, 1.12)
		head.material_override = _fur_mat
		head_grp.add_child(head)

		# Tapered Snout (capsule + cone blend along -Z)
		var snout := MeshInstance3D.new()
		var snout_cone := CylinderMesh.new()
		snout_cone.top_radius = 0.028
		snout_cone.bottom_radius = 0.080
		snout_cone.height = 0.15
		snout_cone.radial_segments = 20
		snout.mesh = snout_cone
		snout.rotation.x = -PI * 0.5
		snout.position = Vector3(0.0, -0.012, -0.125)
		snout.material_override = _fur_mat
		head_grp.add_child(snout)

		# Glossy Pink Nose
		var nose := MeshInstance3D.new()
		var nose_sph := SphereMesh.new()
		nose_sph.radius = 0.026
		nose_sph.height = 0.048
		nose_sph.radial_segments = 16
		nose_sph.rings = 10
		nose.mesh = nose_sph
		nose.position = Vector3(0.0, -0.008, -0.202)
		nose.material_override = nose_mat
		head_grp.add_child(nose)

		# Ears, Eyes (with catchlight glint), Cheeks & Whiskers
		for side in [-1.0, 1.0]:
			var cheek := MeshInstance3D.new()
			var cheek_sph := SphereMesh.new()
			cheek_sph.radius = 0.048
			cheek_sph.height = 0.088
			cheek_sph.radial_segments = 14
			cheek_sph.rings = 8
			cheek.mesh = cheek_sph
			cheek.position = Vector3(side * 0.055, -0.025, -0.065)
			cheek.material_override = _fur_mat
			head_grp.add_child(cheek)

			var ear_outer := MeshInstance3D.new()
			var ear_sph := SphereMesh.new()
			ear_sph.radius = 0.078
			ear_sph.height = 0.155
			ear_sph.radial_segments = 20
			ear_sph.rings = 10
			ear_outer.mesh = ear_sph
			ear_outer.scale = Vector3(0.95, 1.05, 0.28)
			ear_outer.position = Vector3(side * 0.092, 0.102, 0.038)
			ear_outer.rotation = Vector3(0.18, -side * 0.25, -side * 0.22)
			ear_outer.material_override = _fur_mat
			head_grp.add_child(ear_outer)

			var ear_inner := MeshInstance3D.new()
			var ear_in_sph := SphereMesh.new()
			ear_in_sph.radius = 0.056
			ear_in_sph.height = 0.115
			ear_in_sph.radial_segments = 18
			ear_in_sph.rings = 8
			ear_inner.mesh = ear_in_sph
			ear_inner.scale = Vector3(0.92, 1.0, 0.22)
			ear_inner.position = Vector3(side * 0.090, 0.100, 0.028)
			ear_inner.rotation = Vector3(0.18, -side * 0.25, -side * 0.22)
			ear_inner.material_override = pink_mat
			head_grp.add_child(ear_inner)

			var eye := MeshInstance3D.new()
			var eye_sph := SphereMesh.new()
			eye_sph.radius = 0.024
			eye_sph.height = 0.048
			eye_sph.radial_segments = 16
			eye_sph.rings = 10
			eye.mesh = eye_sph
			eye.position = Vector3(side * 0.062, 0.030, -0.088)
			eye.material_override = eye_mat
			head_grp.add_child(eye)

			var glint := MeshInstance3D.new()
			var glint_sph := SphereMesh.new()
			glint_sph.radius = 0.008
			glint_sph.height = 0.016
			glint_sph.radial_segments = 10
			glint_sph.rings = 6
			glint.mesh = glint_sph
			glint.position = Vector3(side * 0.066, 0.038, -0.106)
			glint.material_override = glint_mat
			head_grp.add_child(glint)

			for wi in 2:
				var whisk := MeshInstance3D.new()
				var wc := CylinderMesh.new()
				wc.top_radius = 0.0025
				wc.bottom_radius = 0.004
				wc.height = 0.14
				wc.radial_segments = 6
				whisk.mesh = wc
				whisk.position = Vector3(side * 0.085, -0.014 + float(wi) * 0.018, -0.155)
				whisk.rotation = Vector3(0.0, side * 0.28, side * (PI * 0.5 + (0.14 if wi == 0 else -0.12)))
				whisk.material_override = whisker_mat
				head_grp.add_child(whisk)

		# Curved multi-segment Tail (Node3D pivot named "Tail" for CharacterAnimator)
		var tail_grp := Node3D.new()
		tail_grp.name = "Tail"
		tail_grp.position = Vector3(0.0, 0.13, 0.23)
		tail_grp.rotation.x = deg_to_rad(-76.0)
		_body_node.add_child(tail_grp)

		var seg_r := [0.030, 0.023, 0.017, 0.011]
		var seg_y := 0.065
		var seg_z := 0.0
		var seg_pitch := 0.0
		for si in 4:
			var seg := MeshInstance3D.new()
			var scyl := CylinderMesh.new()
			scyl.top_radius = seg_r[si] * 0.78
			scyl.bottom_radius = seg_r[si]
			scyl.height = 0.135
			scyl.radial_segments = 12
			seg.mesh = scyl
			seg.position = Vector3(0.0, seg_y, seg_z)
			seg.rotation.x = seg_pitch
			seg.material_override = pink_mat
			tail_grp.add_child(seg)
			seg_pitch += 0.12
			seg_y += 0.115 * cos(seg_pitch)
			seg_z += 0.115 * sin(seg_pitch)

	# 3D Barred Rescue Cage shown when trapped in Co-op
	_cage_node = Node3D.new()
	_cage_node.name = "TrappedCage"
	_cage_node.visible = false
	add_child(_cage_node)

	var cage_bar_mat := StandardMaterial3D.new()
	cage_bar_mat.albedo_color = Color(0.95, 0.34, 0.24)
	cage_bar_mat.metallic = 0.55
	cage_bar_mat.roughness = 0.32
	cage_bar_mat.emission_enabled = true
	cage_bar_mat.emission = Color(1.0, 0.26, 0.18)
	cage_bar_mat.emission_energy_multiplier = 1.15

	var cw := 0.34
	var cd := 0.42
	var ch := 0.62
	for sx in [-cw, cw]:
		for sz in [-cd, cd]:
			var post := MeshInstance3D.new()
			var pc := CylinderMesh.new()
			pc.top_radius = 0.022
			pc.bottom_radius = 0.022
			pc.height = ch
			pc.radial_segments = 10
			post.mesh = pc
			post.position = Vector3(sx, ch * 0.5, sz)
			post.material_override = cage_bar_mat
			_cage_node.add_child(post)

	for bx in [-0.17, 0.0, 0.17]:
		for sz in [-cd, cd]:
			var bar := MeshInstance3D.new()
			var bc := CylinderMesh.new()
			bc.top_radius = 0.012
			bc.bottom_radius = 0.012
			bc.height = ch
			bc.radial_segments = 8
			bar.mesh = bc
			bar.position = Vector3(bx, ch * 0.5, sz)
			bar.material_override = cage_bar_mat
			_cage_node.add_child(bar)

	for bz in [-0.21, 0.0, 0.21]:
		for sx in [-cw, cw]:
			var bar := MeshInstance3D.new()
			var bc := CylinderMesh.new()
			bc.top_radius = 0.012
			bc.bottom_radius = 0.012
			bc.height = ch
			bc.radial_segments = 8
			bar.mesh = bc
			bar.position = Vector3(sx, ch * 0.5, bz)
			bar.material_override = cage_bar_mat
			_cage_node.add_child(bar)

	for ry in [0.03, ch]:
		for sz in [-cd, cd]:
			var rim_x := MeshInstance3D.new()
			var rbm := BoxMesh.new()
			rbm.size = Vector3(cw * 2.0 + 0.04, 0.035, 0.035)
			rim_x.mesh = rbm
			rim_x.position = Vector3(0.0, ry, sz)
			rim_x.material_override = cage_bar_mat
			_cage_node.add_child(rim_x)
		for sx in [-cw, cw]:
			var rim_z := MeshInstance3D.new()
			var rbm := BoxMesh.new()
			rbm.size = Vector3(0.035, 0.035, cd * 2.0 + 0.04)
			rim_z.mesh = rbm
			rim_z.position = Vector3(sx, ry, 0.0)
			rim_z.material_override = cage_bar_mat
			_cage_node.add_child(rim_z)
