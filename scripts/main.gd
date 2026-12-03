class_name Main
extends Node3D

enum GameState { MENU, PLAYING, PAUSED, MATCH_END }

const ROUND_DURATION := 60.0 # 1:00 match length
const EXIT_AUTO_UNLOCK_TIME := 8.0 # Final 8s (after 52s elapsed) unlocks exit automatically
const RAT_SCENE := preload("res://scenes/characters/Rat.tscn")
const CAT_SCENE := preload("res://scenes/characters/Cat.tscn")

var _state: GameState = GameState.MENU
var _player_role: String = "rat"
var _is_coop: bool = false
var _selected_map_id: String = "kitchen"
var _time_left: float = ROUND_DURATION
var _menu_cam_angle: float = 0.0

var _map: MapBuilder
var _hud: GameHUD
var _touch_controls: TouchControls
var _touch_mode: String = "auto" # "auto", "on", "off"
var _sfx: SoundFX
var _menu_camera: Camera3D
var _vfx_root: Node3D
var _actors_root: Node3D

# Split-screen rendering for Co-op
var _split_layer: CanvasLayer
var _p1_viewport: SubViewport
var _p2_viewport: SubViewport
var _p1_cam: Camera3D
var _p2_cam: Camera3D

var _rat: RatCharacter
var _cat: CatCharacter
var _rats: Array[RatCharacter] = []
var _cats: Array[CatCharacter] = []
var _cat_ai: CatAI
var _rat_ai: RatAI
var _lan: LanPvPManager
var _lives_manager: LivesManager
var _admob: AdMobManager
var _is_pvp: bool = false
var _pvp_host_role: String = "rat"
var _camp_timer: float = 0.0
var _camp_warned: bool = false
var _last_countdown_sec: int = 11
var _net_actor_timer: float = 0.0
var _net_match_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_input_actions()

	_sfx = SoundFX.new()
	_sfx.name = "SoundFX"
	add_child(_sfx)

	_actors_root = Node3D.new()
	_actors_root.name = "ActorsRoot"
	add_child(_actors_root)

	_vfx_root = Node3D.new()
	_vfx_root.name = "VFXRoot"
	add_child(_vfx_root)

	_menu_camera = Camera3D.new()
	_menu_camera.name = "MenuCamera"
	_menu_camera.fov = 62.0
	_menu_camera.far = 140.0
	_menu_camera.current = true
	add_child(_menu_camera)

	_build_split_screen()
	_load_map(_selected_map_id)

	_hud = GameHUD.new()
	_hud.name = "GameHUD"
	_hud.process_mode = Node.PROCESS_MODE_ALWAYS
	_hud.role_selected.connect(_on_role_selected)
	_hud.map_selected.connect(_on_map_selected)
	_hud.mode_toggled.connect(_on_mode_toggled)
	_hud.resume_requested.connect(_on_resume_requested)
	_hud.rematch_requested.connect(_on_rematch_requested)
	_hud.swap_role_requested.connect(_on_swap_role_requested)
	_hud.menu_requested.connect(_on_menu_requested)
	_hud.touch_mode_cycled.connect(_on_touch_mode_cycled)
	_hud.music_toggled.connect(_on_music_toggled)
	_hud.sfx_toggled.connect(_on_sfx_toggled)
	_hud.refill_lives_ad_requested.connect(_on_refill_lives_ad_requested)
	_hud.privacy_options_requested.connect(_on_privacy_options_requested)
	_hud.pvp_lobby_requested.connect(_on_pvp_lobby_requested)
	_hud.pvp_host_requested.connect(_on_pvp_host_requested)
	_hud.pvp_host_role_toggled.connect(_on_pvp_host_role_toggled)
	_hud.pvp_next_map_requested.connect(_on_pvp_next_map_requested)
	_hud.pvp_start_match_requested.connect(_on_pvp_start_match_requested)
	_hud.pvp_scan_requested.connect(_on_pvp_scan_requested)
	_hud.pvp_join_ip_requested.connect(_on_pvp_join_ip_requested)
	_hud.pvp_back_requested.connect(_on_pvp_back_requested)
	add_child(_hud)

	_lan = LanPvPManager.new()
	_lan.name = "LanPvPManager"
	_lan.host_started.connect(_on_lan_host_started)
	_lan.peer_joined.connect(_on_lan_peer_joined)
	_lan.peer_left.connect(_on_lan_peer_left)
	_lan.client_connected.connect(_on_lan_client_connected)
	_lan.client_disconnected.connect(_on_lan_client_disconnected)
	_lan.rooms_discovered.connect(_on_lan_rooms_discovered)
	_lan.status_changed.connect(_on_lan_status_changed)
	add_child(_lan)

	_touch_controls = TouchControls.new()
	_touch_controls.name = "TouchControls"
	_touch_controls.pause_pressed.connect(func() -> void:
		if _state == GameState.PLAYING:
			_set_paused(true)
	)
	add_child(_touch_controls)

	_lives_manager = LivesManager.new()
	_lives_manager.name = "LivesManager"
	_lives_manager.lives_changed.connect(_on_lives_changed)
	_lives_manager.life_restored_by_timer.connect(_on_life_restored_by_timer)
	add_child(_lives_manager)

	_admob = AdMobManager.new()
	_admob.name = "AdMobManager"
	_admob.ad_availability_changed.connect(_on_ad_availability_changed)
	_admob.rewarded_ad_started.connect(_on_rewarded_ad_started)
	_admob.reward_earned.connect(_on_reward_earned)
	_admob.rewarded_ad_finished.connect(_on_rewarded_ad_finished)
	_admob.privacy_options_changed.connect(_on_privacy_options_changed)
	add_child(_admob)

	_hud.set_lives_state(_lives_manager.lives, LivesManager.MAX_LIVES, _lives_manager.get_seconds_until_next_life())
	_hud.set_ad_state(_admob.is_ad_ready(), "Loading ad..." if _admob.is_sdk_supported() else "Ads unavailable on this platform", _admob.is_sdk_supported())
	_hud.set_touch_mode_label(_touch_mode)
	_hud.set_audio_labels(_sfx.music_enabled, _sfx.sfx_enabled)
	_hud.set_selected_map(_selected_map_id)
	_hud.set_coop_mode(_is_coop)
	_enter_menu()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		if _state == GameState.PLAYING:
			_set_paused(true)
		elif _state == GameState.PAUSED:
			_set_paused(false)
	elif _state == GameState.PAUSED and event.is_action_pressed(&"ui_cancel"):
		_set_paused(false)


func _process(delta: float) -> void:
	if _state == GameState.MENU:
		_menu_cam_angle += delta * 0.14
		var cam_pos := Vector3(cos(_menu_cam_angle) * 16.5, 6.8, sin(_menu_cam_angle) * 14.0)
		_menu_camera.global_position = cam_pos
		_menu_camera.look_at(Vector3(0.0, 1.4, 0.0), Vector3.UP)
		return

	if _state != GameState.PLAYING:
		return

	var is_authority := (not _is_pvp) or _lan.is_host
	if is_authority:
		_time_left = maxf(_time_left - delta, 0.0)
		# Auto-unlock all exits after 52s elapsed (final 8 seconds)
		if _time_left <= EXIT_AUTO_UNLOCK_TIME:
			for v in _map.exit_vents:
				if v != null and not v.is_open:
					v.unlock(false)
		_update_anti_camp(delta)
		if _is_pvp and _rat != null and _rat.is_remote_puppet and _rat.wants_chew_input:
			var pv := _rat.get_active_chew_vent()
			if pv != null:
				pv.add_chew_progress(delta)
		if _is_pvp and _rat != null and _rat.is_remote_puppet:
			for v in _map.exit_vents:
				if v != null and v.is_open and _rat.global_position.distance_to(v.get_escape_target_pos()) <= 0.78:
					_on_rat_escaped()
					break

	if _time_left <= 10.5 and _time_left > 0.0:
		var sec := int(ceilf(_time_left))
		if sec != _last_countdown_sec and sec <= 10:
			_last_countdown_sec = sec
			_sfx.play("countdown", -2.0, 1.0 + float(10 - sec) * 0.03)

	_update_dynamic_music()

	if _is_pvp and _lan.has_opponent():
		_sync_pvp_tick(delta)

	# Sync split-screen cameras in 2P mode
	if _is_coop:
		var p1_rig := _rat.camera_rig if _player_role == "rat" else _cat.camera_rig
		var p2_rig := _cat.camera_rig if _player_role == "rat" else _rat.camera_rig
		if p1_rig != null and _p1_cam != null:
			_p1_cam.global_transform = p1_rig.get_camera_global_transform()
		if p2_rig != null and _p2_cam != null:
			_p2_cam.global_transform = p2_rig.get_camera_global_transform()

	var open_count := 0
	var best_chew := 0.0
	for v in _map.exit_vents:
		if v == null:
			continue
		if v.is_open:
			open_count += 1
		else:
			best_chew = maxf(best_chew, v.get_chew_ratio())
	_hud.update_timer(_time_left, open_count, _map.exit_vents.size(), best_chew)
	var active_vent: ExitVent = _rat.get_active_chew_vent() if _rat != null else _map.exit_vent
	if _is_coop:
		_hud.update_2p_hud(_player_role, _rat, _cat, active_vent)
	else:
		if _player_role == "rat" and _rat != null:
			_hud.update_rat_hud(_rat, active_vent)
			var can_chew := _rat.can_chew_vent()
			_touch_controls.update_rat_state(_rat.is_squeezed, can_chew, _rat.is_chewing, _rat.can_climb(), _rat.is_climbing)
		elif _player_role == "cat" and _cat != null:
			_hud.update_cat_hud(_cat)
			_touch_controls.update_cat_state(_cat.pounce_cooldown_left, _cat.is_in_recovery(), _cat.sense_cooldown_left)

	if is_authority and _time_left <= 0.0:
		_end_match(false, "TIME_EXPIRED")


func _load_map(map_id: String) -> void:
	_selected_map_id = map_id if MapBuilder.MAP_SCENES.has(map_id) else "kitchen"
	if _map != null and is_instance_valid(_map):
		remove_child(_map)
		_map.queue_free()
		_map = null

	var scene_path: String = MapBuilder.MAP_SCENES.get(_selected_map_id, "res://scenes/maps/KitchenMap.tscn")
	var map_scene := load(scene_path) as PackedScene
	if map_scene != null:
		_map = map_scene.instantiate() as MapBuilder
	if _map == null:
		_map = MapBuilder.new()
		_map.setup_map(_selected_map_id)
	_map.name = "ActiveMap"
	_map.clutter_sound_ping.connect(_on_clutter_ping)
	_map.platform_sound_ping.connect(_on_platform_sound_ping)
	add_child(_map)
	move_child(_map, 1)


func _build_split_screen() -> void:
	_split_layer = CanvasLayer.new()
	_split_layer.name = "SplitScreenLayer"
	_split_layer.layer = 1
	_split_layer.visible = false
	add_child(_split_layer)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.05, 0.06, 0.09)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_split_layer.add_child(bg)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override("separation", 4)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_split_layer.add_child(hbox)

	var left_pair := _create_subviewport_pane()
	hbox.add_child(left_pair[0])
	_p1_viewport = left_pair[1]
	_p1_cam = left_pair[2]

	var right_pair := _create_subviewport_pane()
	hbox.add_child(right_pair[0])
	_p2_viewport = right_pair[1]
	_p2_cam = right_pair[2]


func _create_subviewport_pane() -> Array:
	var svc := SubViewportContainer.new()
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sv := SubViewport.new()
	sv.handle_input_locally = false
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(sv)

	var cam := Camera3D.new()
	cam.fov = 68.0
	cam.near = 0.08
	cam.far = 140.0
	cam.current = true
	sv.add_child(cam)

	return [svc, sv, cam]


func _enter_menu() -> void:
	get_tree().paused = false
	_state = GameState.MENU
	_is_pvp = false
	if _lan:
		_lan.stop_all()
	_hud.set_pvp_session_flags(false, false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _touch_controls:
		_touch_controls.set_active(false)
	if _split_layer:
		_split_layer.visible = false
	_clear_match_entities()
	_menu_camera.current = true
	_hud.show_menu()
	if _sfx:
		_sfx.set_music_ducked(false)
		_sfx.set_music_state("menu")


func _start_match(role: String, coop: bool) -> void:
	if _lives_manager != null and not _lives_manager.consume_life():
		_sfx.play("warning", -2.0)
		_hud.show_out_of_lives(true)
		return
	get_tree().paused = false
	_is_pvp = false
	_hud.set_pvp_session_flags(false, false)
	_player_role = role
	_is_coop = coop
	_time_left = ROUND_DURATION
	_camp_timer = 0.0
	_camp_warned = false
	_last_countdown_sec = 11
	_clear_match_entities()
	_map.reset_round_props()

	var vent := _map.exit_vent
	for v in _map.exit_vents:
		if v == null:
			continue
		if not v.chew_noise_emitted.is_connected(_on_chew_noise):
			v.chew_noise_emitted.connect(_on_chew_noise)
		if not v.vent_unlocked.is_connected(_on_vent_unlocked):
			v.vent_unlocked.connect(_on_vent_unlocked)
		if not v.rat_escaped.is_connected(_on_rat_escaped):
			v.rat_escaped.connect(_on_rat_escaped)

	if coop:
		var rat_slot := 1 if role == "rat" else 2
		var cat_slot := 2 if role == "rat" else 1
		_rat = _spawn_rat("Rat", true, _map.get_random_rat_spawn(), _map.exit_vents, rat_slot, true)
		_rats = [_rat]
		_cat = _spawn_cat("Cat", true, _map.cat_spawn_point, _rats, cat_slot, true)
		_cats = [_cat]

	elif role == "rat":
		_rat = _spawn_rat("Rat", true, _map.get_random_rat_spawn(), _map.exit_vents, 1, false)
		_rats = [_rat]
		_cat = _spawn_cat("Cat", false, _map.cat_spawn_point, _rats, 0, false)
		_cats = [_cat]

		_cat_ai = CatAI.new()
		_cat_ai.name = "CatAI"
		_cat_ai.exit_pos = vent.get_interior_approach_pos()
		_cat_ai.exit_positions.assign(_map.get_exit_approach_positions())
		_cat.add_child(_cat_ai)
		_cat_ai.setup(_cat, _rats, _map.cat_patrol_points, _map.cat_nav_map)
	else:
		_rat = _spawn_rat("Rat", false, _map.get_random_rat_spawn(), _map.exit_vents, 0, false)
		_rats = [_rat]
		_cat = _spawn_cat("Cat", true, _map.cat_spawn_point, _rats, 1, false)
		_cats = [_cat]

		_rat_ai = RatAI.new()
		_rat_ai.name = "RatAI"
		_rat.add_child(_rat_ai)
		_rat_ai.setup(_rat, _cats, _map.exit_vents, _map.rat_cover_points, _map.rat_nav_map)

	_menu_camera.current = false
	for r in _rats:
		r.match_active = true
	for c in _cats:
		c.match_active = true
	_state = GameState.PLAYING

	var touch_active := _is_touch_active() and not coop
	_hud.show_playing(role, touch_active, coop)
	_sync_active_input_mode()
	_sfx.set_music_ducked(false)
	_sfx.play("ui_confirm", -2.0)
	_sfx.set_music_state("stealth", true)
	if coop:
		var p1_rig := _rat.camera_rig if role == "rat" else _cat.camera_rig
		var p2_rig := _cat.camera_rig if role == "rat" else _rat.camera_rig
		_p1_cam.global_transform = p1_rig.get_camera_global_transform()
		_p2_cam.global_transform = p2_rig.get_camera_global_transform()

	var map_title: String = MapBuilder.MAP_NAMES.get(_selected_map_id, "The Kitchen")
	if coop:
		var p1_txt := "RAT" if role == "rat" else "CAT"
		var p2_txt := "CAT" if role == "rat" else "RAT"
		_hud.show_toast("P1 %s vs P2 %s in %s!" % [p1_txt, p2_txt, map_title], Color(1.0, 0.90, 0.36), 3.2)
	elif role == "rat":
		_hud.show_toast("GET TO AN EXIT DOOR! (%s)" % map_title, Color(0.45, 0.90, 1.0), 3.0)
	else:
		_hud.show_toast("CATCH THE RAT! (%s)" % map_title, Color(1.0, 0.74, 0.30), 3.0)


func _spawn_rat(node_name: String, is_pl: bool, spawn_pos: Vector3, vents: Array, slot: int, coop: bool) -> RatCharacter:
	var r := RAT_SCENE.instantiate() as RatCharacter
	r.name = node_name
	_actors_root.add_child(r)
	r.touch_controls = _touch_controls if (is_pl and slot == 1 and not coop) else null
	r.configure(is_pl, spawn_pos, vents, slot, coop)
	r.sound_ping_emitted.connect(_on_sound_ping)
	r.stepped.connect(_on_rat_stepped)
	r.jumped.connect(_on_rat_jumped)
	r.landed.connect(_on_rat_landed)
	r.squeeze_changed.connect(_on_rat_squeeze_changed)
	r.climb_stepped.connect(_on_rat_climb_stepped)
	r.partner_rescued.connect(_on_partner_rescued)
	return r


func _spawn_cat(node_name: String, is_pl: bool, spawn_pos: Vector3, rat_list: Array, slot: int, coop: bool) -> CatCharacter:
	var c := CAT_SCENE.instantiate() as CatCharacter
	c.name = node_name
	_actors_root.add_child(c)
	c.touch_controls = _touch_controls if (is_pl and slot == 1 and not coop) else null
	c.configure(is_pl, spawn_pos, rat_list, slot, coop)
	c.rat_caught_target.connect(_on_rat_caught_target)
	c.pounce_started.connect(_on_cat_pounce_started)
	c.pounce_missed.connect(_on_cat_pounce_missed)
	c.active_sense_requested.connect(_on_cat_active_sense)
	c.stepped.connect(_on_cat_stepped)
	c.jumped.connect(_on_cat_jumped)
	c.landed.connect(_on_cat_landed)
	return c


func _set_paused(paused: bool) -> void:
	if _sfx:
		_sfx.play("pause", -3.0, 0.88 if paused else 1.18)
		_sfx.set_music_ducked(paused)
	if paused:
		_state = GameState.PAUSED
		if not _is_pvp:
			get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _touch_controls:
			_touch_controls.set_active(false)
		_hud.show_pause(true)
	else:
		_state = GameState.PLAYING
		get_tree().paused = false
		_sync_active_input_mode()
		_hud.show_pause(false)


func _end_match(rat_won: bool, reason: String) -> void:
	if _state == GameState.MATCH_END:
		return
	if _is_pvp and _lan.is_host:
		_rpc_end_match.rpc(rat_won, reason)
		return
	_apply_end_match(rat_won, reason)


func _apply_end_match(rat_won: bool, reason: String) -> void:
	if _state == GameState.MATCH_END:
		return
	_state = GameState.MATCH_END
	get_tree().paused = false
	for r in _rats:
		if is_instance_valid(r):
			r.match_active = false
	for c in _cats:
		if is_instance_valid(c):
			c.match_active = false
	if _touch_controls:
		_touch_controls.set_active(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var player_won := (rat_won and _player_role == "rat") or (not rat_won and _player_role == "cat")
	_sfx.set_music_ducked(true)
	if reason == "ESCAPED":
		_sfx.play("escape", -2.0)
	elif reason == "CAUGHT":
		_sfx.play("catch", -2.0)
	_sfx.play("win" if (_is_coop or player_won) else "lose")

	var map_title: String = MapBuilder.MAP_NAMES.get(_selected_map_id, "The Kitchen")
	var title_text := ""
	var subtitle_text := ""
	var stats_text := ""
	var elapsed := ROUND_DURATION - _time_left
	var mins_e := int(elapsed) / 60
	var secs_e := int(elapsed) % 60

	if _is_coop:
		var rat_slot := 1 if _player_role == "rat" else 2
		var cat_slot := 2 if _player_role == "rat" else 1
		match reason:
			"ESCAPED":
				title_text = "P%d (RAT) GOT AWAY!" % rat_slot
				subtitle_text = "Player %d escaped out the door in %s!" % [rat_slot, map_title]
			"CAUGHT":
				title_text = "P%d (CAT) CAUGHT THE RAT!" % cat_slot
				subtitle_text = "Player %d tagged Player %d in %s!" % [cat_slot, rat_slot, map_title]
			_:
				title_text = "TIME'S UP! P%d (CAT) WINS!" % cat_slot
				subtitle_text = "Time ran out before Player %d escaped!" % rat_slot
		var p1_label := "Rat" if _player_role == "rat" else "Cat"
		var p2_label := "Cat" if _player_role == "rat" else "Rat"
		stats_text = "2 Players: P1 (%s) vs P2 (%s)   •   %s   •   %02d:%02d" % [p1_label, p2_label, map_title, mins_e, secs_e]
		_hud.show_end_screen(true, title_text, subtitle_text, stats_text)
	else:
		match reason:
			"ESCAPED":
				title_text = "YOU ESCAPED!" if player_won else "THE RAT GOT AWAY!"
				subtitle_text = "The Rat zoomed out the exit door in %s!" % map_title
			"CAUGHT":
				title_text = "GOT THE RAT!" if player_won else "OH NO, CAUGHT!"
				subtitle_text = "The Cat caught the Rat in %s!" % map_title
			_:
				title_text = "TIME'S UP — CAT WINS!" if player_won else "TIME'S UP!"
				subtitle_text = "The clock hit 00:00 in %s!" % map_title

		var role_str := ("Wi-Fi " if _is_pvp else "") + ("Rat" if _player_role == "rat" else "Cat")
		stats_text = "You played: %s   •   %s   •   Time: %02d:%02d" % [role_str, map_title, mins_e, secs_e]
		_hud.show_end_screen(player_won, title_text, subtitle_text, stats_text)


func _clear_match_entities() -> void:
	_rat_ai = null
	_cat_ai = null
	_rat = null
	_cat = null
	_rats.clear()
	_cats.clear()
	for child in _actors_root.get_children():
		_actors_root.remove_child(child)
		child.queue_free()
	for child in _vfx_root.get_children():
		_vfx_root.remove_child(child)
		child.queue_free()


func _spawn_ping_vfx(world_pos: Vector3, radius: float, color: Color, duration: float = 1.6) -> void:
	var vfx := SoundPingVFX.new()
	vfx.position = Vector3(world_pos.x, 0.02, world_pos.z)
	vfx.setup(radius, color, duration)
	_vfx_root.add_child(vfx)


func _on_sound_ping(world_pos: Vector3, radius: float, intensity: float, source_tag: String) -> void:
	if _state != GameState.PLAYING:
		return
	if _is_pvp and not _lan.is_host:
		if source_tag == "sprint" or source_tag == "rescue":
			_rpc_client_sound_ping.rpc_id(1, world_pos, radius, intensity, source_tag)
		return
	_apply_sound_ping_local(world_pos, radius, intensity, source_tag)
	if _is_pvp and _lan.is_host and _lan.has_opponent():
		_rpc_sound_ping.rpc_id(_lan.opponent_peer_id, world_pos, radius, intensity, source_tag)


func _apply_sound_ping_local(world_pos: Vector3, radius: float, intensity: float, source_tag: String) -> void:
	var cat_is_human := _cat != null and _cat.is_player
	var color := Color(1.0, 0.42, 0.16, 0.85) if cat_is_human else Color(0.38, 0.86, 1.0, 0.45)
	_spawn_ping_vfx(world_pos, radius, color, 1.45)
	if source_tag != "sprint":
		_sfx.play("ping", -4.0, 1.05)

	if _cat_ai != null and _cat != null:
		var dist := _cat.global_position.distance_to(world_pos)
		if dist <= radius * 2.6:
			_cat_ai.on_sound_ping(world_pos, radius, intensity)

	if cat_is_human:
		var fwd := _cat.camera_rig.get_look_direction() if _cat.camera_rig else Vector3.FORWARD
		_hud.show_ping_direction(_format_ping_direction(_cat.global_position, world_pos, fwd))


func _on_clutter_ping(world_pos: Vector3, radius: float) -> void:
	if _state != GameState.PLAYING:
		return
	if _is_pvp and not _lan.is_host:
		return
	_apply_clutter_ping_local(world_pos, radius)
	if _is_pvp and _lan.is_host and _lan.has_opponent():
		_rpc_clutter_ping.rpc_id(_lan.opponent_peer_id, world_pos, radius)


func _apply_clutter_ping_local(world_pos: Vector3, radius: float) -> void:
	_sfx.play_spatial("clutter", world_pos, _get_listener_positions(), 34.0, -2.0, randf_range(0.92, 1.12))
	_apply_sound_ping_local(world_pos, radius, 0.9, "clutter")
	if _cat != null and _cat.is_player:
		_hud.show_toast("CRASH! SOMETHING FELL!", Color(1.0, 0.72, 0.28), 1.8)


func _on_platform_sound_ping(world_pos: Vector3, radius: float, kind: String) -> void:
	if _state != GameState.PLAYING:
		return
	if _is_pvp and not _lan.is_host:
		return
	_apply_platform_sound_local(world_pos, radius, kind)
	if _is_pvp and _lan.is_host and _lan.has_opponent():
		_rpc_platform_sound_ping.rpc_id(_lan.opponent_peer_id, world_pos, radius, kind)


func _apply_platform_sound_local(world_pos: Vector3, radius: float, kind: String) -> void:
	if kind == "bounce":
		_sfx.play_spatial("bounce", world_pos, _get_listener_positions(), 34.0, -2.0, randf_range(0.95, 1.12))
		_apply_sound_ping_local(world_pos, radius, 0.85, "bounce")
	else:
		_sfx.play_spatial("creak", world_pos, _get_listener_positions(), 34.0, -2.0, randf_range(0.88, 1.08))
		_apply_sound_ping_local(world_pos, radius, 0.75, "seesaw")


func _on_chew_noise(world_pos: Vector3, radius: float) -> void:
	if _state != GameState.PLAYING:
		return
	if _is_pvp and not _lan.is_host:
		return
	_apply_chew_noise_local(world_pos, radius)
	if _is_pvp and _lan.is_host and _lan.has_opponent():
		_rpc_chew_noise.rpc_id(_lan.opponent_peer_id, world_pos, radius)


func _apply_chew_noise_local(world_pos: Vector3, radius: float) -> void:
	_sfx.play_spatial("chew", world_pos, _get_listener_positions(), 36.0, -3.0, randf_range(0.88, 1.15))
	_spawn_ping_vfx(world_pos, radius, Color(1.0, 0.24, 0.20, 0.90), 1.75)
	if _cat_ai != null:
		_cat_ai.on_sound_ping(world_pos, radius, 1.0)
	if _cat != null and _cat.is_player:
		_hud.show_toast("NOISE AT THE EXIT DOOR!", Color(1.0, 0.38, 0.30), 2.0)
		var fwd := _cat.camera_rig.get_look_direction() if _cat.camera_rig else Vector3.FORWARD
		_hud.show_ping_direction(_format_ping_direction(_cat.global_position, world_pos, fwd))


func _on_cat_active_sense(cat_pos: Vector3) -> void:
	if _state != GameState.PLAYING or _rats.is_empty():
		return
	_sfx.play("ping", 0.0, 0.92)
	if _is_pvp and not _lan.is_host:
		_rpc_request_cat_sense.rpc_id(1, cat_pos)
		return

	var res := _compute_cat_sense_estimate(cat_pos)
	if res.is_empty():
		return
	var est_pos: Vector3 = res["est_pos"]
	var ring_radius: float = float(res["ring_radius"])

	_spawn_ping_vfx(est_pos, ring_radius, Color(0.45, 0.85, 1.0, 0.88), 2.1)
	if _cat_ai != null:
		_cat_ai.on_sound_ping(est_pos, ring_radius, 0.7)
	if _cat != null and _cat.is_player:
		var fwd := _cat.camera_rig.get_look_direction() if _cat.camera_rig else Vector3.FORWARD
		_hud.show_ping_direction("RADAR " + _format_ping_direction(cat_pos, est_pos, fwd), 2.8)


func _compute_cat_sense_estimate(cat_pos: Vector3) -> Dictionary:
	var target_rat: RatCharacter = null
	var best_d := INF
	for r in _rats:
		if r == null or not is_instance_valid(r) or r.is_trapped:
			continue
		var d := cat_pos.distance_to(r.global_position)
		if d < best_d:
			best_d = d
			target_rat = r
	if target_rat == null:
		return {}

	var noise := target_rat.get_noise_level()
	var err_min := 2.8
	var err_max := 5.5
	var ring_radius := 7.6
	if noise >= 0.75:
		err_min = 0.6
		err_max = 1.8
		ring_radius = 4.2
	elif noise >= 0.30:
		err_min = 1.6
		err_max = 3.6
		ring_radius = 5.8

	var angle := randf() * TAU
	var offset := Vector3(cos(angle), 0.0, sin(angle)) * randf_range(err_min, err_max)
	var est_pos := target_rat.global_position + offset
	est_pos.x = clampf(est_pos.x, -(MapBuilder.ARENA_HALF_W - 0.8), MapBuilder.ARENA_HALF_W - 0.8)
	est_pos.z = clampf(est_pos.z, -(MapBuilder.ARENA_HALF_D - 0.8), MapBuilder.ARENA_HALF_D - 0.8)
	return {"est_pos": est_pos, "ring_radius": ring_radius}


func _update_anti_camp(delta: float) -> void:
	if _cat == null or _rat == null or _map.exit_vents.is_empty():
		return
	var camped_vent: ExitVent = null
	for v in _map.exit_vents:
		if v == null:
			continue
		var app := v.get_interior_approach_pos()
		if Vector2(_cat.global_position.x - app.x, _cat.global_position.z - app.z).length() < 3.6:
			camped_vent = v
			break
	var rat_dist := Vector2(_cat.global_position.x - _rat.global_position.x, _cat.global_position.z - _rat.global_position.z).length()
	if camped_vent != null and rat_dist > 5.0 and not _cat.is_pouncing():
		_camp_timer += delta
		if _camp_timer > 4.5:
			_cat.is_camp_exhausted = true
			if not _camp_warned:
				_camp_warned = true
				_sfx.play("warning", -2.0)
				_hud.show_toast("DON'T GUARD THE DOOR! OTHER EXIT OPENING!", Color(1.0, 0.60, 0.26), 2.8)
				if _is_pvp and _lan.is_host and _lan.has_opponent():
					_rpc_camp_warning.rpc_id(_lan.opponent_peer_id)
			for v in _map.exit_vents:
				if v != null and v != camped_vent and not v.is_open:
					v.add_chew_progress(delta * 2.5, false)
	else:
		_camp_timer = maxf(_camp_timer - delta * 2.0, 0.0)
		if _camp_timer <= 0.1:
			_camp_warned = false
			_cat.is_camp_exhausted = false


func _on_vent_unlocked(by_chewing: bool) -> void:
	if _state != GameState.PLAYING:
		return
	if _is_pvp and not _lan.is_host:
		return
	_apply_vent_unlocked_local(by_chewing)
	if _is_pvp and _lan.is_host and _lan.has_opponent():
		_rpc_vent_unlocked.rpc_id(_lan.opponent_peer_id, by_chewing)


func _apply_vent_unlocked_local(by_chewing: bool) -> void:
	_sfx.play("unlock")
	if _cat_ai != null:
		_cat_ai.exit_is_open = true
	if by_chewing:
		_hud.show_toast("DOOR OPENED! RUN OUT NOW!", Color(0.38, 0.98, 0.52), 3.0)
	else:
		_hud.show_toast("LAST %ds — EXIT DOORS OPEN!" % int(EXIT_AUTO_UNLOCK_TIME), Color(0.38, 0.98, 0.52), 3.0)


func _on_rat_escaped() -> void:
	if _is_pvp and not _lan.is_host:
		return
	_end_match(true, "ESCAPED")


func _on_rat_caught_target(_caught_rat: RatCharacter) -> void:
	if _state != GameState.PLAYING:
		return
	if _is_pvp and not _lan.is_host:
		return
	_end_match(false, "CAUGHT")


func _on_cat_pounce_started() -> void:
	var pos := _cat.global_position if _cat != null else Vector3.ZERO
	_sfx.play_spatial("pounce", pos, _get_listener_positions(), 24.0, -1.0, randf_range(0.95, 1.08))
	if _is_pvp and _lan.has_opponent():
		_rpc_remote_sfx.rpc_id(_lan.opponent_peer_id, "pounce", pos)


func _on_cat_pounce_missed() -> void:
	var pos := _cat.global_position if _cat != null else Vector3.ZERO
	_sfx.play_spatial("miss", pos, _get_listener_positions(), 24.0, -1.0)
	if _cat != null and _cat.is_player:
		_hud.show_toast("MISSED! CATCHING BREATH...", Color(1.0, 0.48, 0.32), 1.0)
	if _is_pvp and _lan.has_opponent():
		_rpc_remote_sfx.rpc_id(_lan.opponent_peer_id, "miss", pos)


func _on_rat_stepped(world_pos: Vector3, is_sprinting: bool) -> void:
	_sfx.play_spatial("step_rat", world_pos, _get_listener_positions(), 15.0, -5.0 if is_sprinting else -9.0, randf_range(0.92, 1.18))


func _on_rat_jumped(world_pos: Vector3) -> void:
	_sfx.play_spatial("rat_jump", world_pos, _get_listener_positions(), 16.0, -3.0, randf_range(0.95, 1.12))
	if _is_pvp and _rat != null and _rat.is_player and _lan.has_opponent():
		_rpc_remote_sfx.rpc_id(_lan.opponent_peer_id, "rat_jump", world_pos)


func _on_rat_landed(world_pos: Vector3) -> void:
	_sfx.play_spatial("land_soft", world_pos, _get_listener_positions(), 14.0, -6.0, randf_range(0.90, 1.10))


func _on_rat_squeeze_changed(squeezed: bool) -> void:
	if _rat != null and (_rat.is_player or _is_coop):
		_sfx.play("squeeze", -5.0, 1.12 if squeezed else 0.90)


func _on_rat_climb_stepped(world_pos: Vector3) -> void:
	_sfx.play_spatial("climb", world_pos, _get_listener_positions(), 14.0, -5.0, randf_range(0.88, 1.15))


func _on_partner_rescued(_rescued_rat: RatCharacter) -> void:
	_sfx.play("rescue", -1.0)


func _on_cat_stepped(world_pos: Vector3, is_running: bool) -> void:
	_sfx.play_spatial("step_cat", world_pos, _get_listener_positions(), 18.0, -3.0 if is_running else -7.0, randf_range(0.90, 1.12))


func _on_cat_jumped(world_pos: Vector3) -> void:
	_sfx.play_spatial("cat_jump", world_pos, _get_listener_positions(), 18.0, -2.0, randf_range(0.94, 1.08))
	if _is_pvp and _cat != null and _cat.is_player and _lan.has_opponent():
		_rpc_remote_sfx.rpc_id(_lan.opponent_peer_id, "cat_jump", world_pos)


func _on_cat_landed(world_pos: Vector3) -> void:
	_sfx.play_spatial("land_heavy", world_pos, _get_listener_positions(), 18.0, -3.0, randf_range(0.88, 1.08))
	if _is_pvp and _cat != null and _cat.is_player and _lan.has_opponent():
		_rpc_remote_sfx.rpc_id(_lan.opponent_peer_id, "land_heavy", world_pos)


func _get_listener_positions() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if _is_coop:
		if _rat != null and is_instance_valid(_rat):
			pts.append(_rat.global_position)
		if _cat != null and is_instance_valid(_cat):
			pts.append(_cat.global_position)
	elif _player_role == "rat" and _rat != null and is_instance_valid(_rat):
		pts.append(_rat.global_position)
	elif _cat != null and is_instance_valid(_cat):
		pts.append(_cat.global_position)
	return pts


func _update_dynamic_music() -> void:
	if _sfx == null:
		return
	var in_chase := false
	if _cat != null and _rat != null and is_instance_valid(_cat) and is_instance_valid(_rat):
		if _cat.is_chasing_ai or _cat.is_pouncing():
			in_chase = true
		elif _is_coop or _is_pvp or _cat.is_player:
			var dist := Vector2(_cat.global_position.x - _rat.global_position.x, _cat.global_position.z - _rat.global_position.z).length()
			if dist < 7.5:
				in_chase = true

	var target_state := "stealth"
	if in_chase:
		target_state = "chase"
	elif _time_left <= EXIT_AUTO_UNLOCK_TIME:
		target_state = "hurry"
	_sfx.set_music_state(target_state)


func _on_role_selected(role: String) -> void:
	_start_match(role, _is_coop)


func _on_map_selected(map_id: String) -> void:
	_sfx.play("ui_click")
	if map_id == _selected_map_id:
		return
	_load_map(map_id)
	_hud.set_selected_map(_selected_map_id)


func _on_mode_toggled() -> void:
	if OS.has_feature("android"):
		_is_coop = false
		_hud.set_coop_mode(false)
		return
	_sfx.play("ui_click")
	_is_coop = not _is_coop
	_hud.set_coop_mode(_is_coop)


func _on_resume_requested() -> void:
	_set_paused(false)


func _on_rematch_requested() -> void:
	if _is_pvp:
		if _lan.is_host and _lan.has_opponent():
			if _lives_manager != null and not _lives_manager.has_life():
				_sfx.play("warning", -2.0)
				_hud.show_out_of_lives(true)
				return
			_rpc_start_pvp_match.rpc(_selected_map_id, _pvp_host_role, _map.get_random_rat_spawn())
		return
	_start_match(_player_role, _is_coop)


func _on_swap_role_requested() -> void:
	if _is_pvp:
		if _lan.is_host and _lan.has_opponent():
			if _lives_manager != null and not _lives_manager.has_life():
				_sfx.play("warning", -2.0)
				_hud.show_out_of_lives(true)
				return
			_pvp_host_role = "cat" if _pvp_host_role == "rat" else "rat"
			_rpc_start_pvp_match.rpc(_selected_map_id, _pvp_host_role, _map.get_random_rat_spawn())
		return
	var next_role := "cat" if _player_role == "rat" else "rat"
	_start_match(next_role, _is_coop)


func _on_menu_requested() -> void:
	_sfx.play("ui_click")
	_enter_menu()


func _on_touch_mode_cycled() -> void:
	if OS.has_feature("android"):
		_touch_mode = "auto"
		_hud.set_touch_mode_label(_touch_mode)
		return
	_sfx.play("ui_click")
	match _touch_mode:
		"auto":
			_touch_mode = "on"
		"on":
			_touch_mode = "off"
		_:
			_touch_mode = "auto"
	_hud.set_touch_mode_label(_touch_mode)
	if _state == GameState.PLAYING or _state == GameState.PAUSED:
		_hud.set_touch_hud_layout(_is_touch_active())


func _on_music_toggled() -> void:
	_sfx.set_music_enabled(not _sfx.music_enabled)
	_sfx.play("ui_click")
	_hud.set_audio_labels(_sfx.music_enabled, _sfx.sfx_enabled)


func _on_sfx_toggled() -> void:
	_sfx.set_sfx_enabled(not _sfx.sfx_enabled)
	if _sfx.sfx_enabled:
		_sfx.play("ui_click")
	_hud.set_audio_labels(_sfx.music_enabled, _sfx.sfx_enabled)


func _on_lives_changed(lives: int, max_lives: int, seconds_to_next: float) -> void:
	_hud.set_lives_state(lives, max_lives, seconds_to_next)


func _on_life_restored_by_timer(new_lives: int) -> void:
	if new_lives > 0:
		_hud.show_out_of_lives(false)
	if _state != GameState.PLAYING:
		_hud.show_toast("+1 LIFE RESTORED! (%d/%d)" % [new_lives, LivesManager.MAX_LIVES], Color(0.45, 0.98, 0.58), 2.4)


func _on_ad_availability_changed(is_ready: bool, status_text: String) -> void:
	_hud.set_ad_state(is_ready, status_text, _admob.is_sdk_supported())


func _on_refill_lives_ad_requested() -> void:
	_sfx.play("ui_click")
	if _lives_manager.lives >= LivesManager.MAX_LIVES:
		_hud.show_out_of_lives(false)
		_hud.show_toast("LIVES ARE ALREADY FULL!", Color(0.45, 0.98, 0.58), 2.0)
		return
	if not _admob.show_rewarded_ad():
		_hud.show_toast("AD LOADING — PLEASE TRY IN A MOMENT", Color(1.0, 0.78, 0.34), 2.4)


func _on_privacy_options_requested() -> void:
	_sfx.play("ui_click")
	_admob.show_privacy_options()


func _on_privacy_options_changed(required: bool) -> void:
	_hud.set_privacy_options_visible(required)


func _on_rewarded_ad_started() -> void:
	AudioServer.set_bus_mute(0, true)


func _on_reward_earned() -> void:
	_lives_manager.restore_all_lives()


func _on_rewarded_ad_finished(earned: bool, message: String) -> void:
	AudioServer.set_bus_mute(0, false)
	if earned:
		_lives_manager.restore_all_lives()
		_hud.show_out_of_lives(false)
		_sfx.play("ui_confirm")
		_hud.show_toast("ALL 3 LIVES RESTORED!", Color(0.45, 0.98, 0.58), 2.8)
	else:
		_hud.show_toast(message.to_upper(), Color(1.0, 0.72, 0.34), 2.8)


func _is_touch_active() -> bool:
	if _is_coop:
		return false
	if _touch_mode == "on":
		return true
	if _touch_mode == "off":
		return false
	return OS.has_feature("android") or OS.has_feature("ios") or DisplayServer.is_touchscreen_available()


func _sync_active_input_mode() -> void:
	var touch_active := _is_touch_active()
	_hud.set_touch_hud_layout(touch_active)
	if _split_layer:
		_split_layer.visible = _is_coop
		if _is_coop:
			var w3d := get_viewport().find_world_3d()
			_p1_viewport.world_3d = w3d
			_p2_viewport.world_3d = w3d
	if _touch_controls:
		_touch_controls.set_role(_player_role)
		var cam := _rat.camera_rig if _player_role == "rat" and _rat != null else (_cat.camera_rig if _cat != null else null)
		_touch_controls.set_camera(cam)
		_touch_controls.set_active(touch_active)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if touch_active else Input.MOUSE_MODE_CAPTURED


func _format_ping_direction(from_pos: Vector3, to_pos: Vector3, forward_dir: Vector3) -> String:
	var to_target := Vector3(to_pos.x - from_pos.x, 0.0, to_pos.z - from_pos.z)
	var dist := int(roundf(to_target.length()))
	if dist <= 1:
		return "NOISE: Right Here!"
	var dir := to_target.normalized()
	var fwd := Vector3(forward_dir.x, 0.0, forward_dir.z).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var f_dot := fwd.dot(dir)
	var r_dot := right.dot(dir)

	var label := ""
	if f_dot > 0.5:
		label = "Ahead"
	elif f_dot < -0.5:
		label = "Behind"

	if r_dot > 0.45:
		label = (label + "-Right") if not label.is_empty() else "Right"
	elif r_dot < -0.45:
		label = (label + "-Left") if not label.is_empty() else "Left"

	if label.is_empty():
		label = "Ahead"
	return "NOISE: %s (%dm)" % [label, dist]


func _ensure_input_actions() -> void:
	# Solo combined actions (Keyboard + Xbox Left Stick + D-Pad)
	_add_key_action(&"move_forward", [KEY_W, KEY_UP])
	_add_joy_button_action(&"move_forward", [JOY_BUTTON_DPAD_UP])
	_add_joy_axis_action(&"move_forward", JOY_AXIS_LEFT_Y, -1.0)

	_add_key_action(&"move_backward", [KEY_S, KEY_DOWN])
	_add_joy_button_action(&"move_backward", [JOY_BUTTON_DPAD_DOWN])
	_add_joy_axis_action(&"move_backward", JOY_AXIS_LEFT_Y, 1.0)

	_add_key_action(&"move_left", [KEY_A, KEY_LEFT])
	_add_joy_button_action(&"move_left", [JOY_BUTTON_DPAD_LEFT])
	_add_joy_axis_action(&"move_left", JOY_AXIS_LEFT_X, -1.0)

	_add_key_action(&"move_right", [KEY_D, KEY_RIGHT])
	_add_joy_button_action(&"move_right", [JOY_BUTTON_DPAD_RIGHT])
	_add_joy_axis_action(&"move_right", JOY_AXIS_LEFT_X, 1.0)

	_add_joy_axis_action(&"look_left", JOY_AXIS_RIGHT_X, -1.0)
	_add_joy_axis_action(&"look_right", JOY_AXIS_RIGHT_X, 1.0)
	_add_joy_axis_action(&"look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_add_joy_axis_action(&"look_down", JOY_AXIS_RIGHT_Y, 1.0)

	_add_key_action(&"jump", [KEY_SPACE])
	_add_joy_button_action(&"jump", [JOY_BUTTON_A])

	_add_key_action(&"sprint", [KEY_SHIFT])
	_add_joy_button_action(&"sprint", [JOY_BUTTON_LEFT_SHOULDER])
	_add_joy_axis_action(&"sprint", JOY_AXIS_TRIGGER_LEFT, 1.0)

	_add_key_action(&"squeeze", [KEY_C, KEY_CTRL])
	_add_joy_button_action(&"squeeze", [JOY_BUTTON_B, JOY_BUTTON_RIGHT_STICK])

	_add_key_action(&"interact", [KEY_E])
	_add_joy_button_action(&"interact", [JOY_BUTTON_X])

	_add_key_action(&"pounce", [KEY_F])
	_add_joy_button_action(&"pounce", [JOY_BUTTON_RIGHT_SHOULDER])
	_add_joy_axis_action(&"pounce", JOY_AXIS_TRIGGER_RIGHT, 1.0)

	_add_key_action(&"sound_ping", [KEY_Q])
	_add_joy_button_action(&"sound_ping", [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_Y])
	_add_joy_axis_action(&"sound_ping", JOY_AXIS_TRIGGER_LEFT, 1.0)

	# Co-op Player 1 Keyboard bindings (WASD + Mouse + Shift/C/E/Space/F/Q)
	_add_key_action(&"p1_move_forward", [KEY_W])
	_add_key_action(&"p1_move_backward", [KEY_S])
	_add_key_action(&"p1_move_left", [KEY_A])
	_add_key_action(&"p1_move_right", [KEY_D])
	_add_key_action(&"p1_jump", [KEY_SPACE])
	_add_key_action(&"p1_sprint", [KEY_SHIFT])
	_add_key_action(&"p1_squeeze", [KEY_C, KEY_CTRL])
	_add_key_action(&"p1_interact", [KEY_E])
	_add_key_action(&"p1_pounce", [KEY_F])
	_add_key_action(&"p1_sound_ping", [KEY_Q])

	# Co-op Player 2 Keyboard fallback (IJKL/Arrows + H/N/M/Slash/P/BracketLeft, or Xbox Controller!)
	_add_key_action(&"p2_move_forward", [KEY_I, KEY_UP])
	_add_key_action(&"p2_move_backward", [KEY_K, KEY_DOWN])
	_add_key_action(&"p2_move_left", [KEY_J, KEY_LEFT])
	_add_key_action(&"p2_move_right", [KEY_L, KEY_RIGHT])
	_add_key_action(&"p2_jump", [KEY_SLASH, KEY_ENTER])
	_add_key_action(&"p2_sprint", [KEY_H])
	_add_key_action(&"p2_squeeze", [KEY_N])
	_add_key_action(&"p2_interact", [KEY_M])
	_add_key_action(&"p2_pounce", [KEY_P])
	_add_key_action(&"p2_sound_ping", [KEY_BRACKETLEFT])

	# System (Esc + Xbox Start)
	_add_key_action(&"pause", [KEY_ESCAPE])
	_add_joy_button_action(&"pause", [JOY_BUTTON_START])


func _add_key_action(action_name: StringName, keys: Array) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, 0.2)
	for k in keys:
		var ev := InputEventKey.new()
		ev.keycode = k as Key
		if not InputMap.action_has_event(action_name, ev):
			InputMap.action_add_event(action_name, ev)


func _add_joy_button_action(action_name: StringName, buttons: Array) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, 0.2)
	for b in buttons:
		var ev := InputEventJoypadButton.new()
		ev.button_index = b as JoyButton
		if not InputMap.action_has_event(action_name, ev):
			InputMap.action_add_event(action_name, ev)


func _add_joy_axis_action(action_name: StringName, axis: JoyAxis, axis_val: float) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, 0.2)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = axis_val
	if not InputMap.action_has_event(action_name, ev):
		InputMap.action_add_event(action_name, ev)


# ==============================================================================
# Wi-Fi / Android Hotspot LAN PvP Lobby & Synchronization
# ==============================================================================

func _on_pvp_lobby_requested() -> void:
	_sfx.play("ui_click")
	var map_title: String = MapBuilder.MAP_NAMES.get(_selected_map_id, "The Kitchen")
	_hud.show_pvp_lobby(_lan.get_suggested_gateway_ip(), map_title)


func _on_pvp_host_requested(host_role: String) -> void:
	_sfx.play("ui_click")
	_pvp_host_role = host_role
	_lan.start_host(_selected_map_id, _pvp_host_role)


func _on_pvp_host_role_toggled(host_role: String) -> void:
	_sfx.play("ui_click")
	_pvp_host_role = host_role
	_lan.update_host_room_info(_selected_map_id, _pvp_host_role)
	if _lan.is_host and _lan.has_opponent():
		_rpc_sync_lobby.rpc_id(_lan.opponent_peer_id, _selected_map_id, _pvp_host_role)


func _on_pvp_next_map_requested() -> void:
	_sfx.play("ui_click")
	var idx := MapBuilder.MAP_IDS.find(_selected_map_id)
	var next_id: String = MapBuilder.MAP_IDS[(idx + 1) % MapBuilder.MAP_IDS.size()]
	_load_map(next_id)
	_hud.set_selected_map(_selected_map_id)
	_hud.set_pvp_map_title(MapBuilder.MAP_NAMES.get(_selected_map_id, "The Kitchen"))
	_lan.update_host_room_info(_selected_map_id, _pvp_host_role)
	if _lan.is_host and _lan.has_opponent():
		_rpc_sync_lobby.rpc_id(_lan.opponent_peer_id, _selected_map_id, _pvp_host_role)


func _on_pvp_start_match_requested() -> void:
	if not (_lan.is_pvp_active and _lan.is_host and _lan.has_opponent()):
		return
	if _lives_manager != null and not _lives_manager.has_life():
		_sfx.play("warning", -2.0)
		_hud.show_out_of_lives(true)
		return
	_sfx.play("ui_confirm")
	_rpc_start_pvp_match.rpc(_selected_map_id, _pvp_host_role, _map.get_random_rat_spawn())


func _on_pvp_scan_requested() -> void:
	_sfx.play("ui_click")
	_lan.start_scan()


func _on_pvp_join_ip_requested(ip_str: String) -> void:
	_sfx.play("ui_click")
	_lan.join_ip(ip_str)


func _on_pvp_back_requested() -> void:
	_sfx.play("ui_click")
	_enter_menu()


func _on_lan_host_started(local_ips: Array[String], port: int) -> void:
	_hud.update_pvp_host_info(local_ips, port, true, _lan.has_opponent())


func _on_lan_peer_joined(_peer_id: int) -> void:
	_sfx.play("ui_confirm")
	_hud.update_pvp_host_info(_lan.get_private_ipv4_addresses(), LanPvPManager.GAME_PORT, true, true)
	if _lan.has_opponent():
		_rpc_sync_lobby.rpc_id(_lan.opponent_peer_id, _selected_map_id, _pvp_host_role)


func _on_lan_peer_left(_peer_id: int) -> void:
	if _state != GameState.MENU:
		_enter_menu()
		_hud.show_toast("OPPONENT DISCONNECTED", Color(1.0, 0.45, 0.30), 3.0)
	else:
		_hud.update_pvp_host_info(_lan.get_private_ipv4_addresses(), LanPvPManager.GAME_PORT, true, false)


func _on_lan_client_connected() -> void:
	_sfx.play("ui_confirm")


func _on_lan_client_disconnected(reason: String) -> void:
	if _state != GameState.MENU:
		_enter_menu()
		_hud.show_toast("DISCONNECTED: %s" % reason.to_upper(), Color(1.0, 0.45, 0.30), 3.2)
	else:
		_hud.set_pvp_status(reason, Color(1.0, 0.45, 0.30))


func _on_lan_rooms_discovered(rooms: Array[Dictionary]) -> void:
	_hud.update_pvp_discovered_rooms(rooms)


func _on_lan_status_changed(msg: String) -> void:
	_hud.set_pvp_status(msg)


func _start_pvp_match(map_id: String, host_role: String, rat_spawn: Vector3) -> void:
	if _lives_manager != null:
		_lives_manager.consume_life()
	get_tree().paused = false
	if _selected_map_id != map_id:
		_load_map(map_id)
		_hud.set_selected_map(_selected_map_id)

	var am_host := _lan.is_host
	_is_pvp = true
	_is_coop = false
	_pvp_host_role = host_role
	_player_role = host_role if am_host else ("cat" if host_role == "rat" else "rat")
	_hud.set_pvp_session_flags(true, am_host)

	_time_left = ROUND_DURATION
	_camp_timer = 0.0
	_camp_warned = false
	_last_countdown_sec = 11
	_net_actor_timer = 0.0
	_net_match_timer = 0.0
	_clear_match_entities()
	_map.reset_round_props()

	if am_host:
		for v in _map.exit_vents:
			if v == null:
				continue
			if not v.chew_noise_emitted.is_connected(_on_chew_noise):
				v.chew_noise_emitted.connect(_on_chew_noise)
			if not v.vent_unlocked.is_connected(_on_vent_unlocked):
				v.vent_unlocked.connect(_on_vent_unlocked)
			if not v.rat_escaped.is_connected(_on_rat_escaped):
				v.rat_escaped.connect(_on_rat_escaped)

	var rat_is_local := (_player_role == "rat")
	_rat = _spawn_rat("Rat", rat_is_local, rat_spawn, _map.exit_vents, 1, false)
	_rat.is_remote_puppet = not rat_is_local
	_rat.is_authoritative_server = am_host
	_rats = [_rat]

	var cat_is_local := (_player_role == "cat")
	_cat = _spawn_cat("Cat", cat_is_local, _map.cat_spawn_point, _rats, 1, false)
	_cat.is_remote_puppet = not cat_is_local
	_cat.is_authoritative_server = am_host
	_cats = [_cat]

	_menu_camera.current = false
	_rat.match_active = true
	_cat.match_active = true
	_state = GameState.PLAYING

	var touch_active := _is_touch_active()
	_hud.show_playing(_player_role, touch_active, false)
	_sync_active_input_mode()
	_sfx.set_music_ducked(false)
	_sfx.play("ui_confirm", -2.0)
	_sfx.set_music_state("stealth", true)

	var map_title: String = MapBuilder.MAP_NAMES.get(_selected_map_id, "The Kitchen")
	if _player_role == "rat":
		_hud.show_toast("GET TO THE EXIT DOOR! (%s)" % map_title, Color(0.45, 0.90, 1.0), 3.2)
	else:
		_hud.show_toast("CATCH THE RAT! (%s)" % map_title, Color(1.0, 0.74, 0.30), 3.2)


func _sync_pvp_tick(delta: float) -> void:
	_net_actor_timer += delta
	if _net_actor_timer >= 0.033:
		_net_actor_timer = 0.0
		if _player_role == "rat" and _rat != null:
			_rpc_sync_rat.rpc_id(
				_lan.opponent_peer_id,
				_rat.global_position,
				_rat.velocity,
				_rat.get_facing_yaw(),
				_rat.get_network_state()
			)
		elif _player_role == "cat" and _cat != null:
			_rpc_sync_cat.rpc_id(
				_lan.opponent_peer_id,
				_cat.global_position,
				_cat.velocity,
				_cat.get_facing_yaw(),
				_cat.get_network_state()
			)

	if _lan.is_host:
		_net_match_timer += delta
		if _net_match_timer >= 0.066:
			_net_match_timer = 0.0
			var chews: Array[float] = []
			var opens: Array[bool] = []
			for v in _map.exit_vents:
				if v != null:
					chews.append(v.get_chew_ratio())
					opens.append(v.is_open)
			var exhausted := _cat.is_camp_exhausted if _cat != null else false
			_rpc_sync_match_state.rpc_id(_lan.opponent_peer_id, _time_left, chews, opens, exhausted)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_lobby(map_id: String, host_role: String) -> void:
	var your_role := "CAT" if host_role == "rat" else "RAT"
	var map_name: String = MapBuilder.MAP_NAMES.get(map_id, map_id.capitalize())
	_hud.set_pvp_status("Connected! Map: %s • You play: %s (Waiting for Host)" % [map_name, your_role], Color(0.45, 0.96, 0.58))


@rpc("authority", "call_local", "reliable")
func _rpc_start_pvp_match(map_id: String, host_role: String, rat_spawn: Vector3) -> void:
	_start_pvp_match(map_id, host_role, rat_spawn)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_sync_rat(pos: Vector3, vel: Vector3, yaw: float, state: Dictionary) -> void:
	if _rat != null and _rat.is_remote_puppet:
		_rat.apply_network_state(pos, vel, yaw, state)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_sync_cat(pos: Vector3, vel: Vector3, yaw: float, state: Dictionary) -> void:
	if _cat != null and _cat.is_remote_puppet:
		_cat.apply_network_state(pos, vel, yaw, state)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_sync_match_state(time_left: float, chews: Array, opens: Array, cat_exhausted: bool) -> void:
	_time_left = time_left
	var count := mini(_map.exit_vents.size(), mini(chews.size(), opens.size()))
	for i in count:
		var v := _map.exit_vents[i]
		if v != null:
			v.apply_network_state(float(chews[i]), bool(opens[i]))
	if _cat != null:
		_cat.is_camp_exhausted = cat_exhausted


@rpc("any_peer", "call_remote", "reliable")
func _rpc_client_sound_ping(world_pos: Vector3, radius: float, intensity: float, source_tag: String) -> void:
	if _lan.is_host and _state == GameState.PLAYING:
		_apply_sound_ping_local(world_pos, radius, intensity, source_tag)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_cat_sense(cat_pos: Vector3) -> void:
	if not _lan.is_host or _state != GameState.PLAYING:
		return
	var res := _compute_cat_sense_estimate(cat_pos)
	if res.is_empty():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	_rpc_show_cat_sense.rpc_id(sender_id, cat_pos, res["est_pos"], float(res["ring_radius"]))


@rpc("authority", "call_remote", "reliable")
func _rpc_show_cat_sense(cat_pos: Vector3, est_pos: Vector3, ring_radius: float) -> void:
	if _state != GameState.PLAYING:
		return
	_spawn_ping_vfx(est_pos, ring_radius, Color(0.45, 0.85, 1.0, 0.88), 2.1)
	if _cat != null and _cat.is_player:
		var fwd := _cat.camera_rig.get_look_direction() if _cat.camera_rig else Vector3.FORWARD
		_hud.show_ping_direction("RADAR " + _format_ping_direction(cat_pos, est_pos, fwd), 2.8)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_remote_sfx(sfx_name: String, world_pos: Vector3) -> void:
	if _state == GameState.PLAYING:
		_sfx.play_spatial(sfx_name, world_pos, _get_listener_positions(), 24.0, -2.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_sound_ping(world_pos: Vector3, radius: float, intensity: float, source_tag: String) -> void:
	if _state == GameState.PLAYING:
		_apply_sound_ping_local(world_pos, radius, intensity, source_tag)


@rpc("authority", "call_remote", "reliable")
func _rpc_clutter_ping(world_pos: Vector3, radius: float) -> void:
	if _state == GameState.PLAYING:
		_apply_clutter_ping_local(world_pos, radius)


@rpc("authority", "call_remote", "reliable")
func _rpc_platform_sound_ping(world_pos: Vector3, radius: float, kind: String) -> void:
	if _state == GameState.PLAYING:
		_apply_platform_sound_local(world_pos, radius, kind)


@rpc("authority", "call_remote", "reliable")
func _rpc_chew_noise(world_pos: Vector3, radius: float) -> void:
	if _state == GameState.PLAYING:
		_apply_chew_noise_local(world_pos, radius)


@rpc("authority", "call_remote", "reliable")
func _rpc_vent_unlocked(by_chewing: bool) -> void:
	if _state == GameState.PLAYING:
		_apply_vent_unlocked_local(by_chewing)


@rpc("authority", "call_remote", "reliable")
func _rpc_camp_warning() -> void:
	if _state == GameState.PLAYING:
		_sfx.play("warning", -2.0)
		_hud.show_toast("DON'T GUARD THE DOOR! OTHER EXIT OPENING!", Color(1.0, 0.60, 0.26), 2.8)


@rpc("authority", "call_local", "reliable")
func _rpc_end_match(rat_won: bool, reason: String) -> void:
	_apply_end_match(rat_won, reason)
