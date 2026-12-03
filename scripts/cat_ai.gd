class_name CatAI
extends Node

enum State { PATROL, INVESTIGATE_PING, CHASE }

var cat: CatCharacter
var rat: RatCharacter
var rats: Array[RatCharacter] = []
var patrol_points: Array[Vector3] = []
var exit_pos: Vector3 = Vector3(20.1, 0.0, 0.0)
var exit_positions: Array[Vector3] = []
var exit_is_open: bool = false

var _state: State = State.PATROL
var _agent: NavigationAgent3D
var _patrol_idx: int = 0
var _target_pos: Vector3 = Vector3.ZERO
var _last_seen_pos: Vector3 = Vector3.ZERO
var _lose_sight_timer: float = 0.0
var _investigate_wait: float = 0.0
var _sense_timer: float = 4.5
var _repath_timer: float = 0.0
var _stuck_timer: float = 0.0
var _last_progress_pos: Vector3 = Vector3.ZERO
var _nav_ready: bool = false
var _jump_link_timer: float = 0.0
var _jump_exit_pos: Vector3 = Vector3.ZERO
var _needs_jump_trigger: bool = false
var _post_catch_roam_timer: float = 0.0
var _last_exit_idx: int = -1
var _exit_camp_timer: float = 0.0


func setup(p_cat: CatCharacter, p_rats: Array, p_patrol_points: Array[Vector3], p_nav_map: RID) -> void:
	cat = p_cat
	rats.assign(p_rats)
	rat = rats[0] if not rats.is_empty() else null
	patrol_points.assign(p_patrol_points)

	_agent = NavigationAgent3D.new()
	_agent.path_desired_distance = 0.65
	_agent.target_desired_distance = 0.95
	_agent.radius = 0.55
	if p_nav_map.is_valid():
		_agent.set_navigation_map(p_nav_map)
	_agent.link_reached.connect(_on_link_reached)
	cat.add_child(_agent)

	_last_progress_pos = cat.global_position
	if not patrol_points.is_empty():
		_patrol_idx = randi() % patrol_points.size()
		_set_nav_target(patrol_points[_patrol_idx])

	await get_tree().physics_frame
	if not is_inside_tree():
		return
	_nav_ready = true


func trigger_post_catch_roam() -> void:
	_post_catch_roam_timer = 2.6
	_state = State.PATROL
	_pick_next_patrol()


func on_sound_ping(world_pos: Vector3, _radius: float, _intensity: float) -> void:
	if _state == State.CHASE or _post_catch_roam_timer > 0.0:
		return
	var snapped := _snap_to_cat_nav(world_pos)
	_state = State.INVESTIGATE_PING
	_investigate_wait = 2.4
	_set_nav_target(snapped)


func _physics_process(delta: float) -> void:
	if cat == null or rats.is_empty() or not cat.match_active or cat.is_player:
		return
	if not _nav_ready:
		return

	_repath_timer -= delta
	_sense_timer -= delta
	if _post_catch_roam_timer > 0.0:
		_post_catch_roam_timer = maxf(_post_catch_roam_timer - delta, 0.0)

	var seen_rat := _find_visible_rat() if _post_catch_roam_timer <= 0.0 else null
	var can_see_rat := seen_rat != null
	if can_see_rat:
		rat = seen_rat
		_state = State.CHASE
		_last_seen_pos = _snap_to_cat_nav(rat.global_position)
		_lose_sight_timer = 3.5
	elif rat != null and rat.is_trapped:
		_state = State.PATROL
		_pick_next_patrol()

	cat.is_chasing_ai = (_state == State.CHASE)

	var wants_pounce := false
	var wants_sense := false
	var wants_jump := _needs_jump_trigger
	_needs_jump_trigger = false
	var pounce_aim := Vector3.ZERO
	var move_dir := Vector3.ZERO

	if _jump_link_timer > 0.0:
		_jump_link_timer -= delta
		var to_exit := _jump_exit_pos - cat.global_position
		to_exit.y = 0.0
		if to_exit.length() < 0.7 and absf(_jump_exit_pos.y - cat.global_position.y) < 0.8:
			_jump_link_timer = 0.0
		else:
			move_dir = to_exit.normalized() if to_exit.length() > 0.05 else Vector3.ZERO

	match _state:
		State.PATROL:
			if _sense_timer <= 0.0 and cat.sense_cooldown_left <= 0.0:
				_sense_timer = randf_range(5.5, 8.5)
				wants_sense = true

			var near_any_exit := false
			if exit_positions.is_empty():
				if Vector2(cat.global_position.x - exit_pos.x, cat.global_position.z - exit_pos.z).length() < 3.6:
					near_any_exit = true
			else:
				for ex: Vector3 in exit_positions:
					if Vector2(cat.global_position.x - ex.x, cat.global_position.z - ex.z).length() < 3.6:
						near_any_exit = true
						break
			if near_any_exit:
				_exit_camp_timer += delta
			else:
				_exit_camp_timer = 0.0

			if _jump_link_timer <= 0.0:
				if _exit_camp_timer > 3.2:
					_exit_camp_timer = 0.0
					_pick_next_patrol(true)
				elif _is_near_target(1.25) or _agent.is_navigation_finished():
					_pick_next_patrol(false)
				move_dir = _compute_move_dir(delta)

		State.INVESTIGATE_PING:
			if _jump_link_timer <= 0.0:
				if _is_near_target(1.35) or _agent.is_navigation_finished():
					_investigate_wait -= delta
					move_dir = Vector3.ZERO
					if _investigate_wait <= 0.0:
						_state = State.PATROL
						_pick_next_patrol()
				else:
					move_dir = _compute_move_dir(delta)

		State.CHASE:
			if can_see_rat:
				if _repath_timer <= 0.0:
					_repath_timer = 0.20
					_set_nav_target(_last_seen_pos)

				var to_rat := rat.global_position - cat.global_position
				to_rat.y = 0.0
				var dist := to_rat.length()
				var y_diff := rat.global_position.y - cat.global_position.y

				if _jump_link_timer <= 0.0:
					# Direct steering if clear straight line on same elevation
					if dist < 5.5 and absf(y_diff) < 0.75 and _has_clear_ground_ray(cat.global_position, rat.global_position):
						move_dir = to_rat.normalized()
					else:
						move_dir = _compute_move_dir(delta)

					# Jump up if Rat is directly above on a jumpable ledge
					if y_diff > 0.6 and y_diff < 2.9 and dist < 3.8 and cat.is_on_floor():
						wants_jump = true
						move_dir = to_rat.normalized() if dist > 0.1 else move_dir

				# Pounce if in range on similar elevation and Rat isn't deep under an unreachable low cabinet
				if dist >= 1.9 and dist <= 5.4 and absf(y_diff) < 0.9 and cat.pounce_cooldown_left <= 0.0 and not cat.is_in_recovery():
					if not rat.is_squeezed or _has_clear_ground_ray(cat.global_position, rat.global_position):
						wants_pounce = true
						var predicted := rat.global_position + rat.velocity * 0.22
						pounce_aim = (predicted - cat.global_position)
						pounce_aim.y = 0.0
			else:
				_lose_sight_timer -= delta
				if _lose_sight_timer <= 0.0 or _is_near_target(1.2):
					_state = State.PATROL
					_pick_next_patrol()
				elif _jump_link_timer <= 0.0:
					move_dir = _compute_move_dir(delta)

	_check_stuck(delta)
	cat.drive_input(move_dir, wants_pounce, pounce_aim, wants_sense, delta, wants_jump)


func _on_link_reached(details: Dictionary) -> void:
	var exit_pt: Vector3 = details.get("link_exit_position", cat.global_position)
	_jump_exit_pos = exit_pt
	_jump_link_timer = 1.05
	if exit_pt.y > cat.global_position.y + 0.35:
		_needs_jump_trigger = true


func _compute_move_dir(_delta: float) -> Vector3:
	if _agent == null:
		return Vector3.ZERO
	var next_pt := _agent.get_next_path_position()
	var diff := next_pt - cat.global_position
	diff.y = 0.0
	if diff.length() < 0.08:
		var fallback := _target_pos - cat.global_position
		fallback.y = 0.0
		return fallback.normalized() if fallback.length() > 0.2 else Vector3.ZERO
	return diff.normalized()


func _set_nav_target(pos: Vector3) -> void:
	_target_pos = pos
	if _agent:
		_agent.target_position = pos


func _pick_next_patrol(avoid_exit: bool = false) -> void:
	if patrol_points.is_empty():
		return
	if not avoid_exit and exit_is_open and randf() < 0.45:
		if not exit_positions.is_empty():
			_last_exit_idx = (_last_exit_idx + 1) % exit_positions.size()
			_set_nav_target(_snap_to_cat_nav(exit_positions[_last_exit_idx]))
			return
		_set_nav_target(_snap_to_cat_nav(exit_pos))
		return
	_patrol_idx = (_patrol_idx + 1 + (randi() % 2)) % patrol_points.size()
	if avoid_exit and not exit_positions.is_empty():
		# Pick a patrol point far from exits if breaking off an exit linger
		var best_pt: Vector3 = patrol_points[_patrol_idx]
		var best_dist := -1.0
		for i in range(patrol_points.size()):
			var pt: Vector3 = patrol_points[i]
			var min_ex_d := 999.0
			for ex: Vector3 in exit_positions:
				min_ex_d = minf(min_ex_d, Vector2(pt.x - ex.x, pt.z - ex.z).length())
			if min_ex_d > best_dist:
				best_dist = min_ex_d
				best_pt = pt
				_patrol_idx = i
		_set_nav_target(best_pt)
		return
	_set_nav_target(patrol_points[_patrol_idx])


func _snap_to_cat_nav(world_pos: Vector3) -> Vector3:
	var nav_map := _agent.get_navigation_map()
	if nav_map.is_valid():
		return NavigationServer3D.map_get_closest_point(nav_map, world_pos)
	return world_pos


func _is_near_target(thresh: float) -> bool:
	var horiz := Vector2(cat.global_position.x - _target_pos.x, cat.global_position.z - _target_pos.z).length()
	return horiz <= thresh and absf(cat.global_position.y - _target_pos.y) <= 1.25


func _find_visible_rat() -> RatCharacter:
	var best: RatCharacter = null
	var best_dist := INF
	for r in rats:
		if r == null or not is_instance_valid(r) or r.is_trapped:
			continue
		if _has_sight_of_rat(r):
			var d := cat.global_position.distance_to(r.global_position)
			if d < best_dist:
				best_dist = d
				best = r
	return best


func _has_sight_of_rat(target_rat: RatCharacter) -> bool:
	var to_rat := target_rat.global_position - cat.global_position
	var flat_dist := Vector2(to_rat.x, to_rat.z).length()
	if flat_dist > 15.5:
		return false

	# Within 4.8m, Cat notices Rat from any angle if LOS is clear; further out requires forward cone
	if flat_dist > 4.8:
		var forward := cat.get_facing_direction()
		var dir_flat := Vector3(to_rat.x, 0.0, to_rat.z).normalized()
		if forward.dot(dir_flat) < 0.22: # ~155 degree FOV
			return false

	var space := cat.get_world_3d().direct_space_state
	var from_pt := cat.global_position + Vector3(0.0, 0.72, 0.0)
	var to_pt := target_rat.global_position + Vector3(0.0, 0.22, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from_pt, to_pt, 1)
	return space.intersect_ray(query).is_empty()


func _has_clear_ground_ray(from_world: Vector3, to_world: Vector3) -> bool:
	var space := cat.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		from_world + Vector3(0.0, 0.35, 0.0),
		to_world + Vector3(0.0, 0.25, 0.0),
		1
	)
	return space.intersect_ray(query).is_empty()


func _check_stuck(delta: float) -> void:
	_stuck_timer += delta
	if _stuck_timer < 1.1:
		return
	_stuck_timer = 0.0
	var moved := cat.global_position.distance_to(_last_progress_pos)
	_last_progress_pos = cat.global_position
	if moved < 0.28 and not cat.is_in_recovery() and _state != State.INVESTIGATE_PING:
		_state = State.PATROL
		_pick_next_patrol()
