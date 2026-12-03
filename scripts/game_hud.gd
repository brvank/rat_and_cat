class_name GameHUD
extends CanvasLayer

signal role_selected(role: String)
signal map_selected(map_id: String)
signal mode_toggled
signal resume_requested
signal rematch_requested
signal swap_role_requested
signal menu_requested
signal touch_mode_cycled
signal music_toggled
signal sfx_toggled
signal refill_lives_ad_requested
signal privacy_options_requested
signal pvp_lobby_requested
signal pvp_host_requested(host_role: String)
signal pvp_host_role_toggled(host_role: String)
signal pvp_next_map_requested
signal pvp_start_match_requested
signal pvp_scan_requested
signal pvp_join_ip_requested(ip_str: String)
signal pvp_back_requested

var _menu_root: Control
var _pvp_root: Control
var _hud_root: Control
var _pause_root: Control
var _end_root: Control
var _out_of_lives_root: Control

# Top HUD widgets
var _timer_label: Label
var _exit_label: Label
var _role_label: Label
var _objective_label: Label
var _toast_label: Label
var _toast_timer: float = 0.0
var _ping_dir_label: Label
var _ping_dir_timer: float = 0.0

# P1 Abilities & Bars (Bottom-Left or Top-Left on touch)
var _ab_panel: PanelContainer
var _primary_bar_label: Label
var _primary_bar: ProgressBar
var _secondary_bar_label: Label
var _secondary_bar: ProgressBar
var _status_label: Label

# P2 Abilities & Bars (Bottom-Right, shown only in Co-op split-screen)
var _p2_panel: PanelContainer
var _p2_primary_label: Label
var _p2_primary_bar: ProgressBar
var _p2_secondary_label: Label
var _p2_secondary_bar: ProgressBar
var _p2_status_label: Label

# Chew / Rescue prompt
var _chew_panel: PanelContainer
var _chew_label: Label
var _chew_bar: ProgressBar

# Menu widgets
var _rat_btn: Button
var _cat_btn: Button
var _rat_title_lbl: Label
var _rat_body_lbl: Label
var _cat_title_lbl: Label
var _cat_body_lbl: Label
var _mode_btn: Button
var _controls_hint_lbl: Label
var _map_buttons: Dictionary = {}
var _selected_map_id: String = "kitchen"

# Pause & Touch widgets
var _resume_btn: Button
var _pause_restart_btn: Button
var _rematch_btn: Button
var _swap_btn: Button
var _touch_menu_btn: Button
var _touch_pause_btn: Button
var _music_menu_btn: Button
var _sfx_menu_btn: Button
var _music_pause_btn: Button
var _sfx_pause_btn: Button

# End screen widgets
var _end_title_label: Label
var _end_subtitle_label: Label
var _end_stats_label: Label
var _end_wait_label: Label

# Lives & AdMob widgets
var _lives_menu_label: Label
var _lives_pause_label: Label
var _lives_end_label: Label
var _refill_ad_menu_btn: Button
var _refill_ad_end_btn: Button
var _privacy_menu_btn: Button
var _ool_message_label: Label
var _ool_status_label: Label
var _ool_watch_ad_btn: Button
var _cached_lives: int = 3
var _cached_max_lives: int = 3
var _cached_seconds_to_next: float = 0.0
var _cached_ad_ready: bool = false
var _cached_ad_status: String = "Loading ad..."
var _cached_sdk_supported: bool = true
var _privacy_options_required: bool = false

# Wi-Fi / Hotspot PvP Lobby widgets
var _pvp_status_label: Label
var _pvp_host_role_btn: Button
var _pvp_host_map_label: Label
var _pvp_host_ip_label: Label
var _pvp_host_btn: Button
var _pvp_start_btn: Button
var _pvp_scan_btn: Button
var _pvp_rooms_box: VBoxContainer
var _pvp_ip_input: LineEdit
var _pvp_host_role: String = "rat"
var _is_pvp_hud: bool = false
var _is_pvp_host: bool = false

var _kid_theme: Theme


func _ready() -> void:
	layer = 10
	_build_kid_theme()
	_build_hud()
	_build_menu()
	_build_pvp_lobby()
	_build_pause_menu()
	_build_end_screen()
	_build_out_of_lives_modal()
	_build_toast_overlay()
	show_menu()


func _build_kid_theme() -> void:
	_kid_theme = Theme.new()

	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"Comic Sans MS",
		"Fredoka",
		"Arial Rounded MT Bold",
		"Trebuchet MS",
		"Segoe UI",
		"sans-serif",
	])
	font.font_weight = 700
	font.oversampling = 2.0
	_kid_theme.default_font = font
	_kid_theme.default_font_size = 17

	var outline_col := Color(0.08, 0.10, 0.22, 0.96)
	var shadow_col := Color(0.0, 0.0, 0.0, 0.45)

	_kid_theme.set_color("font_color", "Label", Color(0.98, 0.99, 1.0))
	_kid_theme.set_color("font_outline_color", "Label", outline_col)
	_kid_theme.set_color("font_shadow_color", "Label", shadow_col)
	_kid_theme.set_constant("outline_size", "Label", 4)
	_kid_theme.set_constant("shadow_offset_x", "Label", 2)
	_kid_theme.set_constant("shadow_offset_y", "Label", 2)

	_kid_theme.set_color("font_color", "Button", Color(1.0, 1.0, 1.0))
	_kid_theme.set_color("font_hover_color", "Button", Color(1.0, 0.98, 0.78))
	_kid_theme.set_color("font_pressed_color", "Button", Color(1.0, 0.95, 0.65))
	_kid_theme.set_color("font_disabled_color", "Button", Color(0.70, 0.74, 0.84, 0.75))
	_kid_theme.set_color("font_outline_color", "Button", outline_col)
	_kid_theme.set_constant("outline_size", "Button", 4)
	_kid_theme.set_font_size("font_size", "Button", 17)

	# Default playful candy button styles
	var btn_norm := _make_btn_style(Color(0.22, 0.46, 0.84, 0.96), Color(0.56, 0.80, 1.0), 16)
	var btn_hov := _make_btn_style(Color(0.30, 0.56, 0.94, 1.0), Color(1.0, 0.92, 0.45), 16)
	var btn_prs := _make_btn_style(Color(0.18, 0.36, 0.70, 1.0), Color(1.0, 0.92, 0.45), 16)
	btn_prs.border_width_bottom = 3
	var btn_dis := _make_btn_style(Color(0.22, 0.25, 0.34, 0.78), Color(0.42, 0.46, 0.56), 16)
	_kid_theme.set_stylebox("normal", "Button", btn_norm)
	_kid_theme.set_stylebox("hover", "Button", btn_hov)
	_kid_theme.set_stylebox("pressed", "Button", btn_prs)
	_kid_theme.set_stylebox("focus", "Button", btn_hov)
	_kid_theme.set_stylebox("disabled", "Button", btn_dis)

	# Rounded chunky progress bars
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.08, 0.11, 0.22, 0.92)
	pb_bg.border_color = Color(0.44, 0.62, 0.92, 0.85)
	pb_bg.set_border_width_all(2)
	pb_bg.set_corner_radius_all(10)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = Color(1.0, 1.0, 1.0)
	pb_fill.set_corner_radius_all(8)
	_kid_theme.set_stylebox("background", "ProgressBar", pb_bg)
	_kid_theme.set_stylebox("fill", "ProgressBar", pb_fill)

	# Friendly LineEdit
	var le_bg := StyleBoxFlat.new()
	le_bg.bg_color = Color(0.12, 0.16, 0.30, 0.96)
	le_bg.border_color = Color(0.50, 0.76, 1.0)
	le_bg.set_border_width_all(2)
	le_bg.set_corner_radius_all(12)
	le_bg.set_content_margin_all(10)
	_kid_theme.set_stylebox("normal", "LineEdit", le_bg)
	_kid_theme.set_stylebox("focus", "LineEdit", le_bg)
	_kid_theme.set_font_size("font_size", "LineEdit", 16)


func _make_btn_style(bg: Color, border: Color, radius: int = 16) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(3)
	sb.border_width_bottom = 6
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(10)
	return sb


func _style_button(btn: Button, bg: Color, border: Color, font_sz: int = 17) -> void:
	var norm := _make_btn_style(bg, border, 16)
	var hov := _make_btn_style(bg.lightened(0.16), Color(1.0, 0.94, 0.48), 16)
	var prs := _make_btn_style(bg.darkened(0.14), Color(1.0, 0.94, 0.48), 16)
	prs.border_width_bottom = 3
	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", prs)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_font_size_override("font_size", font_sz)


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_label.visible = false
	if _ping_dir_timer > 0.0:
		_ping_dir_timer -= delta
		if _ping_dir_timer <= 0.0:
			_ping_dir_label.visible = false


func show_menu() -> void:
	_menu_root.visible = true
	if _pvp_root:
		_pvp_root.visible = false
	_hud_root.visible = false
	_pause_root.visible = false
	_end_root.visible = false
	if _out_of_lives_root:
		_out_of_lives_root.visible = false
	if _toast_label:
		_toast_label.visible = false
	if _rat_btn:
		_rat_btn.grab_focus()


func show_pvp_lobby(suggested_ip: String, map_title: String) -> void:
	_menu_root.visible = false
	if _pvp_root:
		_pvp_root.visible = true
	_hud_root.visible = false
	_pause_root.visible = false
	_end_root.visible = false
	if _out_of_lives_root:
		_out_of_lives_root.visible = false
	if _pvp_host_map_label:
		_pvp_host_map_label.text = "Place: %s" % map_title
	if _pvp_ip_input and _pvp_ip_input.text.is_empty():
		_pvp_ip_input.text = suggested_ip
	update_pvp_host_info([], 42420, false, false)


func set_pvp_status(msg: String, color: Color = Color(0.95, 0.96, 1.0)) -> void:
	if _pvp_status_label:
		_pvp_status_label.text = msg
		_pvp_status_label.modulate = color


func set_pvp_map_title(map_title: String) -> void:
	if _pvp_host_map_label:
		_pvp_host_map_label.text = "Place: %s" % map_title


func update_pvp_host_info(ips: Array, port: int, is_hosting: bool, has_guest: bool) -> void:
	if _pvp_host_ip_label:
		if is_hosting and not ips.is_empty():
			var ip_strs := PackedStringArray()
			for ip in ips:
				ip_strs.append(str(ip))
			_pvp_host_ip_label.text = "Room Code (IP): %s  •  Port %d" % [", ".join(ip_strs), port]
		else:
			_pvp_host_ip_label.text = "Tap Make Room to invite Player 2!"
	if _pvp_host_btn:
		_pvp_host_btn.text = "Restart Room" if is_hosting else "Make a Room!"
	if _pvp_start_btn:
		_pvp_start_btn.disabled = not (is_hosting and has_guest)
		_pvp_start_btn.text = "LET'S PLAY!" if (is_hosting and has_guest) else "Waiting for Player 2..."


func update_pvp_discovered_rooms(rooms: Array) -> void:
	if _pvp_rooms_box == null:
		return
	for ch in _pvp_rooms_box.get_children():
		_pvp_rooms_box.remove_child(ch)
		ch.queue_free()

	if rooms.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No games found yet!\nPut both devices on the same Wi-Fi or Hotspot."
		empty_lbl.modulate = Color(0.84, 0.88, 0.98)
		empty_lbl.add_theme_font_size_override("font_size", 15)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_pvp_rooms_box.add_child(empty_lbl)
		return

	for rm in rooms:
		var ip_str := str(rm.get("ip", ""))
		var map_id := str(rm.get("map_id", "kitchen"))
		var host_role := str(rm.get("host_role", "rat"))
		var your_role := "CAT" if host_role == "rat" else "RAT"
		var map_name := str(MapBuilder.MAP_NAMES.get(map_id, map_id.capitalize()))
		var btn := Button.new()
		btn.text = "Join %s  •  You play: %s" % [map_name, your_role]
		btn.custom_minimum_size = Vector2(0, 44)
		_style_button(btn, Color(0.24, 0.62, 0.42), Color(0.55, 0.96, 0.72), 16)
		btn.pressed.connect((func(target_ip: String) -> void: pvp_join_ip_requested.emit(target_ip)).bind(ip_str))
		_pvp_rooms_box.add_child(btn)


func set_pvp_session_flags(is_pvp: bool, is_host: bool) -> void:
	_is_pvp_hud = is_pvp
	_is_pvp_host = is_host


func set_selected_map(map_id: String) -> void:
	_selected_map_id = map_id
	var map_colors := {
		"kitchen": Color(0.24, 0.54, 0.78),
		"study": Color(0.56, 0.34, 0.66),
		"garage": Color(0.76, 0.44, 0.22),
		"garden": Color(0.24, 0.62, 0.34),
		"rooftop": Color(0.28, 0.42, 0.76),
	}
	for id_key in _map_buttons.keys():
		var btn: Button = _map_buttons[id_key]
		var active: bool = (id_key == map_id)
		var base_col: Color = map_colors.get(id_key, Color(0.24, 0.48, 0.78))
		var sb := btn.get_theme_stylebox("normal") as StyleBoxFlat
		if sb:
			sb.border_color = Color(1.0, 0.92, 0.34) if active else base_col.lightened(0.32)
			sb.bg_color = base_col.lightened(0.12) if active else base_col.darkened(0.32)
			sb.set_border_width_all(4 if active else 2)
			sb.border_width_bottom = 7 if active else 5
		btn.modulate = Color(1.0, 1.0, 1.0) if active else Color(0.86, 0.88, 0.95)


func set_coop_mode(is_coop: bool) -> void:
	if _mode_btn:
		_mode_btn.text = "2 Players (Same Screen)" if is_coop else "1 Player (vs Computer)"
	if _rat_title_lbl and _rat_body_lbl:
		if is_coop:
			_rat_title_lbl.text = "P1: RAT  vs  P2: CAT"
			_rat_body_lbl.text = "2 Players on 1 Screen!\n• Left Side: Player 1 is RAT (Escape!)\n• Right Side: Player 2 is CAT (Catch!)"
		else:
			_rat_title_lbl.text = "BE THE RAT!"
			_rat_body_lbl.text = "Run fast, hide, and escape!\n• Run Fast: Shift   • Jump / Climb: Space\n• Hide Low: C      • Open Door: E"
	if _cat_title_lbl and _cat_body_lbl:
		if is_coop:
			_cat_title_lbl.text = "P1: CAT  vs  P2: RAT"
			_cat_body_lbl.text = "2 Players on 1 Screen!\n• Left Side: Player 1 is CAT (Catch!)\n• Right Side: Player 2 is RAT (Escape!)"
		else:
			_cat_title_lbl.text = "BE THE CAT!"
			_cat_body_lbl.text = "Leap high and catch the Rat!\n• Big Jump: Space\n• Dash Catch: Click or F   • Find Rat: Q"
	if _controls_hint_lbl:
		if is_coop:
			_controls_hint_lbl.text = "Player 1: W A S D + Mouse  •  Player 2: Controller or I J K L"
		else:
			_controls_hint_lbl.text = "Move: W A S D  •  Look: Mouse  •  Also works with Controller & Touch!"


func show_playing(role: String, touch_active: bool = false, is_coop: bool = false) -> void:
	_menu_root.visible = false
	if _pvp_root:
		_pvp_root.visible = false
	_hud_root.visible = true
	_pause_root.visible = false
	_end_root.visible = false
	if _out_of_lives_root:
		_out_of_lives_root.visible = false
	_toast_label.visible = false
	_ping_dir_label.visible = false
	set_touch_hud_layout(touch_active)
	if _p2_panel:
		_p2_panel.visible = is_coop

	if is_coop:
		if role == "rat":
			_role_label.text = "P1 RAT  vs  P2 CAT"
			_role_label.modulate = Color(0.45, 0.90, 1.0)
			_objective_label.text = "Left: Escape out the Door!  •  Right: Catch Rat!"
			_primary_bar_label.text = "P1 Run Energy [Shift]"
			_secondary_bar_label.text = "P1 Noise"
			_p2_primary_label.text = "P2 Dash [RB / RT / P]"
			_p2_secondary_label.text = "P2 Find Rat [LB / Y / []"
		else:
			_role_label.text = "P1 CAT  vs  P2 RAT"
			_role_label.modulate = Color(1.0, 0.74, 0.30)
			_objective_label.text = "Left: Catch Rat!  •  Right: Escape out the Door!"
			_primary_bar_label.text = "P1 Dash [Click / F]"
			_secondary_bar_label.text = "P1 Find Rat [Q / Right Click]"
			_p2_primary_label.text = "P2 Run Energy [LB / H]"
			_p2_secondary_label.text = "P2 Noise"
	elif role == "rat":
		_role_label.text = "YOU ARE: RAT!"
		_role_label.modulate = Color(0.45, 0.92, 1.0)
		_objective_label.text = "Wait for 00:08 or hold [E] at Exit Door!"
		_primary_bar_label.text = "Fast Run Energy [Shift / LB]"
		_secondary_bar_label.text = "How Loud You Are"
	else:
		_role_label.text = "YOU ARE: CAT!"
		_role_label.modulate = Color(1.0, 0.76, 0.28)
		_objective_label.text = "Jump [Space], Find Rat [Q], Dash [Click/F]!"
		_primary_bar_label.text = "Dash Catch [Click / F / RB]"
		_secondary_bar_label.text = "Find Rat Radar [Q / Y]"

	if _chew_panel:
		_chew_panel.visible = false


func set_touch_hud_layout(touch_active: bool) -> void:
	if _ab_panel == null:
		return
	if touch_active:
		_ab_panel.anchor_top = 0.0
		_ab_panel.anchor_bottom = 0.0
		_ab_panel.offset_left = 16
		_ab_panel.offset_right = 396
		_ab_panel.offset_top = 104
		_ab_panel.offset_bottom = 256
	else:
		_ab_panel.anchor_top = 1.0
		_ab_panel.anchor_bottom = 1.0
		_ab_panel.offset_left = 16
		_ab_panel.offset_right = 396
		_ab_panel.offset_top = -168
		_ab_panel.offset_bottom = -16


func set_touch_mode_label(mode_str: String) -> void:
	var txt := "Touch Buttons: %s" % mode_str.capitalize()
	if _touch_menu_btn:
		_touch_menu_btn.text = txt
	if _touch_pause_btn:
		_touch_pause_btn.text = txt


func set_audio_labels(music_on: bool, sfx_on: bool) -> void:
	var m_txt := "Music: ON" if music_on else "Music: OFF"
	var m_col := Color(0.65, 0.98, 0.72) if music_on else Color(1.0, 0.54, 0.50)
	var s_txt := "Sounds: ON" if sfx_on else "Sounds: OFF"
	var s_col := Color(0.65, 0.98, 0.72) if sfx_on else Color(1.0, 0.54, 0.50)

	for btn in [_music_menu_btn, _music_pause_btn]:
		if btn:
			btn.text = m_txt
			btn.modulate = m_col
	for btn in [_sfx_menu_btn, _sfx_pause_btn]:
		if btn:
			btn.text = s_txt
			btn.modulate = s_col


func show_pause(paused: bool) -> void:
	_pause_root.visible = paused
	if not paused and _out_of_lives_root:
		_out_of_lives_root.visible = false
	if _pause_restart_btn:
		_pause_restart_btn.visible = (not _is_pvp_hud) or _is_pvp_host
	if paused and _resume_btn:
		_resume_btn.grab_focus()


func set_lives_state(lives: int, max_lives: int, seconds_to_next: float) -> void:
	_cached_lives = lives
	_cached_max_lives = max_lives
	_cached_seconds_to_next = seconds_to_next
	_refresh_lives_and_ad_ui()


func set_ad_state(is_ready: bool, status_text: String, sdk_supported: bool) -> void:
	_cached_ad_ready = is_ready
	_cached_ad_status = status_text
	_cached_sdk_supported = sdk_supported
	_refresh_lives_and_ad_ui()


func set_privacy_options_visible(is_visible: bool) -> void:
	_privacy_options_required = is_visible
	if _privacy_menu_btn:
		_privacy_menu_btn.visible = is_visible


func show_out_of_lives(is_visible: bool, status_override: String = "") -> void:
	if _out_of_lives_root == null:
		return
	_out_of_lives_root.visible = is_visible
	if is_visible:
		_refresh_lives_and_ad_ui()
		if not status_override.is_empty() and _ool_status_label:
			_ool_status_label.text = status_override
			_ool_status_label.modulate = Color(1.0, 0.72, 0.38)


func _refresh_lives_and_ad_ui() -> void:
	var time_str := LivesManager.format_countdown(_cached_seconds_to_next)
	var is_full := _cached_lives >= _cached_max_lives
	var is_empty := _cached_lives <= 0

	var summary := "Lives: %d/%d (Full)" % [_cached_lives, _cached_max_lives]
	var col := Color(0.55, 0.98, 0.65)
	if not is_full:
		summary = "Lives: %d/%d  •  +1 in %s" % [_cached_lives, _cached_max_lives, time_str]
		col = Color(1.0, 0.44, 0.38) if is_empty else Color(1.0, 0.88, 0.42)

	for lbl in [_lives_menu_label, _lives_pause_label, _lives_end_label]:
		if lbl:
			lbl.text = summary
			lbl.modulate = col

	var show_refill := not is_full
	var can_watch_ad := _cached_sdk_supported and _cached_ad_ready
	var ad_btn_txt := "Watch Ad: Refill All Lives" if can_watch_ad else ("Loading Ad..." if _cached_sdk_supported else "Ads Unavailable")

	for btn in [_refill_ad_menu_btn, _refill_ad_end_btn]:
		if btn:
			btn.visible = show_refill
			btn.disabled = not can_watch_ad
			btn.text = ad_btn_txt

	if _ool_message_label:
		_ool_message_label.text = (
			"You used all %d lives!\nNext life restores in %s.\nWatch 1 rewarded video ad to restore all %d lives!"
			% [_cached_max_lives, time_str, _cached_max_lives]
		)
	if _ool_watch_ad_btn:
		_ool_watch_ad_btn.disabled = not can_watch_ad
		_ool_watch_ad_btn.text = (
			"Watch Ad (+%d Lives)" % _cached_max_lives
			if can_watch_ad
			else ("Loading Ad..." if _cached_sdk_supported else "Ads Only on Android")
		)
	if _ool_status_label:
		_ool_status_label.text = _cached_ad_status
		_ool_status_label.modulate = Color(0.55, 0.98, 0.65) if can_watch_ad else Color(0.86, 0.90, 1.0)


func show_end_screen(won: bool, title_text: String, subtitle_text: String, stats_text: String) -> void:
	_hud_root.visible = false
	_pause_root.visible = false
	_menu_root.visible = false
	if _pvp_root:
		_pvp_root.visible = false
	_end_root.visible = true

	_end_title_label.text = title_text
	_end_title_label.modulate = Color(0.38, 0.98, 0.54) if won else Color(1.0, 0.42, 0.36)
	_end_subtitle_label.text = subtitle_text
	_end_stats_label.text = stats_text

	var can_rematch := (not _is_pvp_hud) or _is_pvp_host
	if _rematch_btn:
		_rematch_btn.visible = can_rematch
	if _swap_btn:
		_swap_btn.visible = can_rematch
	if _end_wait_label:
		_end_wait_label.visible = _is_pvp_hud and not _is_pvp_host
	if can_rematch and _rematch_btn:
		_rematch_btn.grab_focus()


func show_toast(msg: String, color: Color = Color(1.0, 0.92, 0.42), duration: float = 2.4) -> void:
	_toast_label.text = msg
	_toast_label.modulate = color
	_toast_label.visible = true
	_toast_timer = duration


func show_ping_direction(text_msg: String, duration: float = 2.4) -> void:
	_ping_dir_label.text = text_msg
	_ping_dir_label.visible = true
	_ping_dir_timer = duration


func update_timer(time_left: float, open_count: int, total_vents: int, best_chew_ratio: float) -> void:
	var secs := maxi(int(ceilf(time_left)), 0)
	var mins := secs / 60
	var rem := secs % 60
	_timer_label.text = "%02d:%02d" % [mins, rem]
	if time_left <= 8.0:
		_timer_label.modulate = Color(1.0, 0.38, 0.32)
	elif time_left <= 20.0:
		_timer_label.modulate = Color(1.0, 0.84, 0.28)
	else:
		_timer_label.modulate = Color(1.0, 0.98, 0.88)

	if open_count >= total_vents and total_vents > 0:
		_exit_label.text = "ALL EXITS OPEN! RUN OUT!" if total_vents > 1 else "EXIT OPEN! RUN OUT!"
		_exit_label.modulate = Color(0.42, 0.98, 0.52)
	elif open_count > 0:
		_exit_label.text = "1 EXIT OPEN! (%d/%d)" % [open_count, total_vents]
		_exit_label.modulate = Color(0.54, 0.98, 0.46)
	elif best_chew_ratio > 0.01:
		_exit_label.text = "DOOR OPENING: %d%%" % int(roundf(best_chew_ratio * 100.0))
		_exit_label.modulate = Color(1.0, 0.78, 0.28)
	else:
		_exit_label.text = "EXITS LOCKED • Opens at 00:08 (or Hold E)"
		_exit_label.modulate = Color(0.92, 0.94, 1.0)


func update_rat_hud(rat: RatCharacter, vent: ExitVent = null) -> void:
	_apply_rat_bars(rat, _primary_bar, _secondary_bar, _status_label)
	var active_vent: ExitVent = rat.get_active_chew_vent() if rat != null else vent
	if active_vent == null:
		active_vent = vent
	var show_chew := active_vent != null and not active_vent.is_open and rat.can_chew_vent()
	_chew_panel.visible = show_chew
	if show_chew:
		var pct := int(roundf(active_vent.get_chew_ratio() * 100.0))
		_chew_label.text = "OPENING %s... %d%%" % [active_vent.vent_label.to_upper(), pct] if rat.is_chewing else "Hold [E / X] to Open %s (%d%%)!" % [active_vent.vent_label, pct]
		_chew_bar.max_value = 1.0
		_chew_bar.value = active_vent.get_chew_ratio()


func update_2p_hud(p1_role: String, rat: RatCharacter, cat: CatCharacter, vent: ExitVent) -> void:
	if p1_role == "rat":
		if rat != null:
			_apply_rat_bars(rat, _primary_bar, _secondary_bar, _status_label)
		if cat != null:
			_apply_cat_bars(cat, _p2_primary_bar, _p2_secondary_bar, _p2_status_label)
	else:
		if cat != null:
			_apply_cat_bars(cat, _primary_bar, _secondary_bar, _status_label)
		if rat != null:
			_apply_rat_bars(rat, _p2_primary_bar, _p2_secondary_bar, _p2_status_label)

	var active_vent: ExitVent = rat.get_active_chew_vent() if rat != null else vent
	if active_vent == null:
		active_vent = vent
	var show_chew := active_vent != null and not active_vent.is_open and rat != null and rat.can_chew_vent()
	_chew_panel.visible = show_chew
	if show_chew:
		var pct := int(roundf(active_vent.get_chew_ratio() * 100.0))
		_chew_label.text = "OPENING %s... %d%%" % [active_vent.vent_label.to_upper(), pct] if rat.is_chewing else "Hold [E / X / M] to Open %s (%d%%)!" % [active_vent.vent_label, pct]
		_chew_bar.max_value = 1.0
		_chew_bar.value = active_vent.get_chew_ratio()


func update_cat_hud(cat: CatCharacter) -> void:
	_chew_panel.visible = false
	_apply_cat_bars(cat, _primary_bar, _secondary_bar, _status_label)


func _apply_rat_bars(rat: RatCharacter, stam_bar: ProgressBar, noise_bar: ProgressBar, status_lbl: Label) -> void:
	stam_bar.max_value = RatCharacter.MAX_STAMINA
	stam_bar.value = rat.stamina
	stam_bar.modulate = Color(1.0, 0.38, 0.38) if rat.is_sprint_locked() else Color(0.32, 0.90, 1.0)

	var noise := rat.get_noise_level()
	noise_bar.max_value = 1.0
	noise_bar.value = noise
	if noise > 0.7:
		noise_bar.modulate = Color(1.0, 0.35, 0.25)
	elif noise > 0.25:
		noise_bar.modulate = Color(1.0, 0.84, 0.28)
	else:
		noise_bar.modulate = Color(0.42, 0.96, 0.56)

	if rat.is_trapped:
		status_lbl.text = "CAUGHT! Wait for your friend to help!"
		status_lbl.modulate = Color(1.0, 0.45, 0.36)
		return

	status_lbl.modulate = Color(0.95, 0.98, 1.0)
	var txt := "Hiding Low (Super Quiet!)" if rat.is_squeezed else "Jump [Space/A] • Hide Low [C/B]"
	if rat.is_climbing:
		txt = "Climbing! (Up / Down / Jump)"
	elif rat.can_climb():
		txt = "Press Jump to Climb!"
	elif rat.is_sprinting:
		txt = "Running Fast! (Careful, Loud!)"
	status_lbl.text = txt


func _apply_cat_bars(cat: CatCharacter, pounce_bar: ProgressBar, ping_bar: ProgressBar, status_lbl: Label) -> void:
	pounce_bar.max_value = CatCharacter.POUNCE_COOLDOWN
	pounce_bar.value = CatCharacter.POUNCE_COOLDOWN - cat.pounce_cooldown_left
	if cat.is_in_recovery():
		pounce_bar.modulate = Color(1.0, 0.35, 0.30)
		status_lbl.text = "Missed! Catching breath..."
	elif cat.is_pouncing():
		pounce_bar.modulate = Color(1.0, 0.88, 0.28)
		status_lbl.text = "DASHING!"
	elif cat.pounce_cooldown_left <= 0.0:
		pounce_bar.modulate = Color(0.38, 0.98, 0.52)
		status_lbl.text = "Dash READY! • Jump [Space/A]"
	else:
		pounce_bar.modulate = Color(1.0, 0.68, 0.26)
		status_lbl.text = "Dash ready in %.1fs" % cat.pounce_cooldown_left

	ping_bar.max_value = CatCharacter.SENSE_COOLDOWN
	ping_bar.value = CatCharacter.SENSE_COOLDOWN - cat.sense_cooldown_left
	ping_bar.modulate = Color(0.45, 0.86, 1.0) if cat.sense_cooldown_left <= 0.0 else Color(0.60, 0.66, 0.78)


func _build_hud() -> void:
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.theme = _kid_theme
	add_child(_hud_root)

	# Top-Center Timer Panel
	var top_panel := _make_panel(Vector2(430, 86), Color(0.11, 0.14, 0.28, 0.90), Color(1.0, 0.82, 0.32))
	top_panel.anchor_left = 0.5
	top_panel.anchor_right = 0.5
	top_panel.offset_left = -215
	top_panel.offset_right = 215
	top_panel.offset_top = 12
	top_panel.offset_bottom = 98
	_hud_root.add_child(top_panel)

	var top_vb := VBoxContainer.new()
	top_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	top_panel.add_child(top_vb)

	_timer_label = Label.new()
	_timer_label.text = "01:00"
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.add_theme_font_size_override("font_size", 36)
	top_vb.add_child(_timer_label)

	_exit_label = Label.new()
	_exit_label.text = "EXITS LOCKED"
	_exit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_exit_label.add_theme_font_size_override("font_size", 15)
	top_vb.add_child(_exit_label)

	# Top-Left Role Badge
	var role_panel := _make_panel(Vector2(380, 82), Color(0.11, 0.14, 0.28, 0.90), Color(0.45, 0.82, 1.0))
	role_panel.offset_left = 16
	role_panel.offset_top = 12
	role_panel.offset_right = 396
	role_panel.offset_bottom = 94
	_hud_root.add_child(role_panel)

	var role_vb := VBoxContainer.new()
	role_panel.add_child(role_vb)

	_role_label = Label.new()
	_role_label.add_theme_font_size_override("font_size", 21)
	role_vb.add_child(_role_label)

	_objective_label = Label.new()
	_objective_label.add_theme_font_size_override("font_size", 15)
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role_vb.add_child(_objective_label)

	# Ping Directional Indicator (Top-Right)
	_ping_dir_label = Label.new()
	_ping_dir_label.anchor_left = 1.0
	_ping_dir_label.anchor_right = 1.0
	_ping_dir_label.offset_left = -370
	_ping_dir_label.offset_right = -18
	_ping_dir_label.offset_top = 18
	_ping_dir_label.offset_bottom = 60
	_ping_dir_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ping_dir_label.add_theme_font_size_override("font_size", 20)
	_ping_dir_label.modulate = Color(1.0, 0.68, 0.24)
	_ping_dir_label.visible = false
	_hud_root.add_child(_ping_dir_label)

	# P1 Abilities & Bars (Bottom-Left)
	_ab_panel = _make_panel(Vector2(380, 152), Color(0.11, 0.14, 0.28, 0.90), Color(0.45, 0.82, 1.0))
	_ab_panel.anchor_top = 1.0
	_ab_panel.anchor_bottom = 1.0
	_ab_panel.offset_left = 16
	_ab_panel.offset_right = 396
	_ab_panel.offset_top = -168
	_ab_panel.offset_bottom = -16
	_hud_root.add_child(_ab_panel)

	var ab_vb := VBoxContainer.new()
	ab_vb.add_theme_constant_override("separation", 6)
	_ab_panel.add_child(ab_vb)

	_primary_bar_label = Label.new()
	_primary_bar_label.add_theme_font_size_override("font_size", 15)
	ab_vb.add_child(_primary_bar_label)

	_primary_bar = ProgressBar.new()
	_primary_bar.show_percentage = false
	_primary_bar.custom_minimum_size = Vector2(0, 20)
	ab_vb.add_child(_primary_bar)

	_secondary_bar_label = Label.new()
	_secondary_bar_label.add_theme_font_size_override("font_size", 15)
	ab_vb.add_child(_secondary_bar_label)

	_secondary_bar = ProgressBar.new()
	_secondary_bar.show_percentage = false
	_secondary_bar.custom_minimum_size = Vector2(0, 18)
	ab_vb.add_child(_secondary_bar)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 15)
	ab_vb.add_child(_status_label)

	# P2 Abilities & Bars (Bottom-Right, Co-op only)
	_p2_panel = _make_panel(Vector2(380, 152), Color(0.11, 0.14, 0.28, 0.90), Color(1.0, 0.72, 0.34))
	_p2_panel.anchor_left = 1.0
	_p2_panel.anchor_right = 1.0
	_p2_panel.anchor_top = 1.0
	_p2_panel.anchor_bottom = 1.0
	_p2_panel.offset_left = -396
	_p2_panel.offset_right = -16
	_p2_panel.offset_top = -168
	_p2_panel.offset_bottom = -16
	_p2_panel.visible = false
	_hud_root.add_child(_p2_panel)

	var p2_vb := VBoxContainer.new()
	p2_vb.add_theme_constant_override("separation", 6)
	_p2_panel.add_child(p2_vb)

	_p2_primary_label = Label.new()
	_p2_primary_label.add_theme_font_size_override("font_size", 15)
	p2_vb.add_child(_p2_primary_label)

	_p2_primary_bar = ProgressBar.new()
	_p2_primary_bar.show_percentage = false
	_p2_primary_bar.custom_minimum_size = Vector2(0, 20)
	p2_vb.add_child(_p2_primary_bar)

	_p2_secondary_label = Label.new()
	_p2_secondary_label.add_theme_font_size_override("font_size", 15)
	p2_vb.add_child(_p2_secondary_label)

	_p2_secondary_bar = ProgressBar.new()
	_p2_secondary_bar.show_percentage = false
	_p2_secondary_bar.custom_minimum_size = Vector2(0, 18)
	p2_vb.add_child(_p2_secondary_bar)

	_p2_status_label = Label.new()
	_p2_status_label.add_theme_font_size_override("font_size", 15)
	p2_vb.add_child(_p2_status_label)

	# Bottom-Center Chew / Rescue Prompt Box
	_chew_panel = _make_panel(Vector2(470, 74), Color(0.14, 0.16, 0.30, 0.94), Color(1.0, 0.78, 0.28))
	_chew_panel.anchor_left = 0.5
	_chew_panel.anchor_right = 0.5
	_chew_panel.anchor_top = 1.0
	_chew_panel.anchor_bottom = 1.0
	_chew_panel.offset_left = -235
	_chew_panel.offset_right = 235
	_chew_panel.offset_top = -98
	_chew_panel.offset_bottom = -24
	_chew_panel.visible = false
	_hud_root.add_child(_chew_panel)

	var chew_box := VBoxContainer.new()
	chew_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_chew_panel.add_child(chew_box)

	_chew_label = Label.new()
	_chew_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chew_label.add_theme_font_size_override("font_size", 18)
	_chew_label.modulate = Color(1.0, 0.94, 0.50)
	chew_box.add_child(_chew_label)

	_chew_bar = ProgressBar.new()
	_chew_bar.show_percentage = false
	_chew_bar.custom_minimum_size = Vector2(0, 20)
	_chew_bar.modulate = Color(0.38, 0.96, 0.52)
	chew_box.add_child(_chew_bar)


func _build_menu() -> void:
	_menu_root = Control.new()
	_menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.theme = _kid_theme
	add_child(_menu_root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.05, 0.08, 0.18, 0.48)
	_menu_root.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_root.add_child(center)

	var card := _make_panel(Vector2(920, 640), Color(0.11, 0.14, 0.28, 0.92), Color(0.48, 0.78, 1.0))
	card.custom_minimum_size = Vector2(920, 640)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var title := Label.new()
	title.text = "RAT & CAT CHASE!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_constant_override("outline_size", 7)
	title.modulate = Color(1.0, 0.90, 0.34)
	vb.add_child(title)

	# Mode Toggle + Wi-Fi + Touch Options
	var top_opts := HBoxContainer.new()
	top_opts.alignment = BoxContainer.ALIGNMENT_CENTER
	top_opts.add_theme_constant_override("separation", 14)
	vb.add_child(top_opts)

	var is_android := _is_android_device()

	_mode_btn = Button.new()
	_mode_btn.text = "1 Player (vs Computer)"
	_mode_btn.custom_minimum_size = Vector2(280, 44)
	_style_button(_mode_btn, Color(0.24, 0.52, 0.88), Color(0.58, 0.86, 1.0), 17)
	_mode_btn.pressed.connect(func() -> void: mode_toggled.emit())
	_mode_btn.visible = not is_android
	top_opts.add_child(_mode_btn)

	var pvp_btn := Button.new()
	pvp_btn.text = "Play Together (Wi-Fi)"
	pvp_btn.custom_minimum_size = Vector2(240, 44)
	_style_button(pvp_btn, Color(0.20, 0.64, 0.44), Color(0.52, 0.98, 0.72), 17)
	pvp_btn.pressed.connect(func() -> void: pvp_lobby_requested.emit())
	top_opts.add_child(pvp_btn)

	_touch_menu_btn = Button.new()
	_touch_menu_btn.text = "Touch Buttons: Auto"
	_touch_menu_btn.custom_minimum_size = Vector2(220, 44)
	_style_button(_touch_menu_btn, Color(0.46, 0.36, 0.74), Color(0.76, 0.66, 1.0), 16)
	_touch_menu_btn.pressed.connect(func() -> void: touch_mode_cycled.emit())
	_touch_menu_btn.visible = not is_android
	top_opts.add_child(_touch_menu_btn)

	# Audio Settings Row
	var audio_row := HBoxContainer.new()
	audio_row.alignment = BoxContainer.ALIGNMENT_CENTER
	audio_row.add_theme_constant_override("separation", 14)
	vb.add_child(audio_row)

	_music_menu_btn = Button.new()
	_music_menu_btn.text = "Music: ON"
	_music_menu_btn.custom_minimum_size = Vector2(165, 38)
	_style_button(_music_menu_btn, Color(0.22, 0.44, 0.66), Color(0.54, 0.84, 1.0), 16)
	_music_menu_btn.pressed.connect(func() -> void: music_toggled.emit())
	audio_row.add_child(_music_menu_btn)

	_sfx_menu_btn = Button.new()
	_sfx_menu_btn.text = "Sounds: ON"
	_sfx_menu_btn.custom_minimum_size = Vector2(165, 38)
	_style_button(_sfx_menu_btn, Color(0.22, 0.44, 0.66), Color(0.54, 0.84, 1.0), 16)
	_sfx_menu_btn.pressed.connect(func() -> void: sfx_toggled.emit())
	audio_row.add_child(_sfx_menu_btn)

	_privacy_menu_btn = Button.new()
	_privacy_menu_btn.text = "Privacy"
	_privacy_menu_btn.custom_minimum_size = Vector2(120, 38)
	_style_button(_privacy_menu_btn, Color(0.32, 0.38, 0.58), Color(0.66, 0.76, 1.0), 15)
	_privacy_menu_btn.pressed.connect(func() -> void: privacy_options_requested.emit())
	_privacy_menu_btn.visible = _privacy_options_required
	audio_row.add_child(_privacy_menu_btn)

	# Lives & Rewarded Ad Row
	var lives_row := HBoxContainer.new()
	lives_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lives_row.add_theme_constant_override("separation", 14)
	vb.add_child(lives_row)

	_lives_menu_label = Label.new()
	_lives_menu_label.text = "Lives: 3/3 (Full)"
	_lives_menu_label.add_theme_font_size_override("font_size", 18)
	_lives_menu_label.modulate = Color(0.55, 0.98, 0.65)
	lives_row.add_child(_lives_menu_label)

	_refill_ad_menu_btn = Button.new()
	_refill_ad_menu_btn.text = "Watch Ad: Refill All Lives"
	_refill_ad_menu_btn.custom_minimum_size = Vector2(260, 38)
	_style_button(_refill_ad_menu_btn, Color(0.18, 0.66, 0.38), Color(0.54, 0.98, 0.70), 16)
	_refill_ad_menu_btn.pressed.connect(func() -> void: refill_lives_ad_requested.emit())
	_refill_ad_menu_btn.visible = false
	lives_row.add_child(_refill_ad_menu_btn)

	# 5-Map Selector Bar
	var map_label := Label.new()
	map_label.text = "Pick a Playground:"
	map_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_label.add_theme_font_size_override("font_size", 18)
	map_label.modulate = Color(1.0, 0.90, 0.46)
	vb.add_child(map_label)

	var map_row := HBoxContainer.new()
	map_row.alignment = BoxContainer.ALIGNMENT_CENTER
	map_row.add_theme_constant_override("separation", 10)
	vb.add_child(map_row)

	var map_short := {
		"kitchen": "Kitchen\n(Inside)",
		"study": "Library\n(Inside)",
		"garage": "Garage\n(Inside)",
		"garden": "Garden\n(Outside)",
		"rooftop": "Rooftop\n(Outside)",
	}
	for id_str in MapBuilder.MAP_IDS:
		var mb := Button.new()
		mb.text = map_short[id_str]
		mb.custom_minimum_size = Vector2(164, 58)
		_style_button(mb, Color(0.22, 0.32, 0.52), Color(0.54, 0.74, 0.98), 16)
		mb.pressed.connect((func(chosen_id: String) -> void: map_selected.emit(chosen_id)).bind(id_str))
		map_row.add_child(mb)
		_map_buttons[id_str] = mb

	# Role Cards
	var cards_hb := HBoxContainer.new()
	cards_hb.add_theme_constant_override("separation", 20)
	cards_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(cards_hb)

	var rat_res := _make_role_card("BE THE RAT!", "", Color(0.20, 0.68, 0.96))
	_rat_btn = rat_res[0]
	_rat_title_lbl = rat_res[1]
	_rat_body_lbl = rat_res[2]
	_rat_btn.pressed.connect(func() -> void: role_selected.emit("rat"))
	cards_hb.add_child(_rat_btn)

	var cat_res := _make_role_card("BE THE CAT!", "", Color(0.98, 0.54, 0.18))
	_cat_btn = cat_res[0]
	_cat_title_lbl = cat_res[1]
	_cat_body_lbl = cat_res[2]
	_cat_btn.pressed.connect(func() -> void: role_selected.emit("cat"))
	cards_hb.add_child(_cat_btn)

	_controls_hint_lbl = Label.new()
	_controls_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controls_hint_lbl.modulate = Color(0.86, 0.92, 1.0)
	_controls_hint_lbl.add_theme_font_size_override("font_size", 15)
	vb.add_child(_controls_hint_lbl)

	set_selected_map(_selected_map_id)
	set_coop_mode(false)


func _build_pvp_lobby() -> void:
	_pvp_root = Control.new()
	_pvp_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pvp_root.visible = false
	_pvp_root.theme = _kid_theme
	add_child(_pvp_root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.05, 0.08, 0.18, 0.62)
	_pvp_root.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pvp_root.add_child(center)

	var card := _make_panel(Vector2(920, 600), Color(0.11, 0.14, 0.28, 0.94), Color(0.48, 0.88, 0.72))
	card.custom_minimum_size = Vector2(920, 600)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var title := Label.new()
	title.text = "PLAY TOGETHER ON WI-FI!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.modulate = Color(0.54, 0.98, 0.74)
	vb.add_child(title)

	var sub := Label.new()
	sub.text = "Put both devices on the same Wi-Fi (or turn on Mobile Hotspot on one)!"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.modulate = Color(0.88, 0.92, 1.0)
	sub.add_theme_font_size_override("font_size", 15)
	vb.add_child(sub)

	_pvp_status_label = Label.new()
	_pvp_status_label.text = "One player makes a room, the other joins!"
	_pvp_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pvp_status_label.add_theme_font_size_override("font_size", 17)
	_pvp_status_label.modulate = Color(1.0, 0.92, 0.45)
	vb.add_child(_pvp_status_label)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(cols)

	# Left Column: HOST
	var host_panel := _make_panel(Vector2(420, 340), Color(0.14, 0.20, 0.36, 0.94), Color(0.45, 0.88, 1.0))
	host_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(host_panel)

	var host_vb := VBoxContainer.new()
	host_vb.add_theme_constant_override("separation", 10)
	host_panel.add_child(host_vb)

	var host_hdr := Label.new()
	host_hdr.text = "PLAYER 1: MAKE A ROOM"
	host_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host_hdr.add_theme_font_size_override("font_size", 20)
	host_hdr.modulate = Color(0.45, 0.92, 1.0)
	host_vb.add_child(host_hdr)

	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 8)
	host_vb.add_child(map_row)

	_pvp_host_map_label = Label.new()
	_pvp_host_map_label.text = "Place: Kitchen"
	_pvp_host_map_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pvp_host_map_label.add_theme_font_size_override("font_size", 16)
	map_row.add_child(_pvp_host_map_label)

	var next_map_btn := Button.new()
	next_map_btn.text = "Switch Map"
	next_map_btn.custom_minimum_size = Vector2(130, 38)
	_style_button(next_map_btn, Color(0.28, 0.50, 0.82), Color(0.58, 0.84, 1.0), 15)
	next_map_btn.pressed.connect(func() -> void: pvp_next_map_requested.emit())
	map_row.add_child(next_map_btn)

	_pvp_host_role_btn = Button.new()
	_pvp_host_role_btn.text = "You: RAT  •  Friend: CAT"
	_pvp_host_role_btn.custom_minimum_size = Vector2(0, 44)
	_style_button(_pvp_host_role_btn, Color(0.32, 0.52, 0.84), Color(0.62, 0.88, 1.0), 16)
	_pvp_host_role_btn.pressed.connect(func() -> void:
		_pvp_host_role = "cat" if _pvp_host_role == "rat" else "rat"
		_pvp_host_role_btn.text = "You: RAT  •  Friend: CAT" if _pvp_host_role == "rat" else "You: CAT  •  Friend: RAT"
		pvp_host_role_toggled.emit(_pvp_host_role)
	)
	host_vb.add_child(_pvp_host_role_btn)

	_pvp_host_ip_label = Label.new()
	_pvp_host_ip_label.text = "Tap Make a Room to invite Player 2!"
	_pvp_host_ip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pvp_host_ip_label.add_theme_font_size_override("font_size", 15)
	_pvp_host_ip_label.modulate = Color(0.86, 0.96, 0.72)
	host_vb.add_child(_pvp_host_ip_label)

	_pvp_host_btn = Button.new()
	_pvp_host_btn.text = "Make a Room!"
	_pvp_host_btn.custom_minimum_size = Vector2(0, 48)
	_style_button(_pvp_host_btn, Color(0.22, 0.58, 0.88), Color(0.58, 0.90, 1.0), 18)
	_pvp_host_btn.pressed.connect(func() -> void: pvp_host_requested.emit(_pvp_host_role))
	host_vb.add_child(_pvp_host_btn)

	_pvp_start_btn = Button.new()
	_pvp_start_btn.text = "Waiting for Player 2..."
	_pvp_start_btn.disabled = true
	_pvp_start_btn.custom_minimum_size = Vector2(0, 52)
	_style_button(_pvp_start_btn, Color(0.20, 0.72, 0.42), Color(0.54, 0.98, 0.68), 20)
	_pvp_start_btn.pressed.connect(func() -> void: pvp_start_match_requested.emit())
	host_vb.add_child(_pvp_start_btn)

	# Right Column: JOIN
	var join_panel := _make_panel(Vector2(420, 340), Color(0.18, 0.16, 0.34, 0.94), Color(1.0, 0.74, 0.34))
	join_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(join_panel)

	var join_vb := VBoxContainer.new()
	join_vb.add_theme_constant_override("separation", 10)
	join_panel.add_child(join_vb)

	var join_hdr := Label.new()
	join_hdr.text = "PLAYER 2: JOIN A ROOM"
	join_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	join_hdr.add_theme_font_size_override("font_size", 20)
	join_hdr.modulate = Color(1.0, 0.78, 0.36)
	join_vb.add_child(join_hdr)

	_pvp_scan_btn = Button.new()
	_pvp_scan_btn.text = "Find Nearby Games!"
	_pvp_scan_btn.custom_minimum_size = Vector2(0, 44)
	_style_button(_pvp_scan_btn, Color(0.88, 0.52, 0.18), Color(1.0, 0.84, 0.44), 17)
	_pvp_scan_btn.pressed.connect(func() -> void: pvp_scan_requested.emit())
	join_vb.add_child(_pvp_scan_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 145)
	join_vb.add_child(scroll)

	_pvp_rooms_box = VBoxContainer.new()
	_pvp_rooms_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pvp_rooms_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_pvp_rooms_box)

	var direct_row := HBoxContainer.new()
	direct_row.add_theme_constant_override("separation", 8)
	join_vb.add_child(direct_row)

	_pvp_ip_input = LineEdit.new()
	_pvp_ip_input.placeholder_text = "Type Room Code (e.g. 192.168.43.1)"
	_pvp_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pvp_ip_input.custom_minimum_size = Vector2(0, 42)
	direct_row.add_child(_pvp_ip_input)

	var join_ip_btn := Button.new()
	join_ip_btn.text = "Join!"
	join_ip_btn.custom_minimum_size = Vector2(105, 42)
	_style_button(join_ip_btn, Color(0.22, 0.64, 0.42), Color(0.55, 0.96, 0.72), 17)
	join_ip_btn.pressed.connect(func() -> void: pvp_join_ip_requested.emit(_pvp_ip_input.text))
	direct_row.add_child(join_ip_btn)

	var back_btn := Button.new()
	back_btn.text = "Back Home"
	back_btn.custom_minimum_size = Vector2(240, 44)
	back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_button(back_btn, Color(0.42, 0.34, 0.68), Color(0.76, 0.68, 1.0), 17)
	back_btn.pressed.connect(func() -> void: pvp_back_requested.emit())
	vb.add_child(back_btn)

	update_pvp_discovered_rooms([])


func _is_android_device() -> bool:
	return OS.has_feature("android")


func _build_pause_menu() -> void:
	var is_android := _is_android_device()
	_pause_root = Control.new()
	_pause_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.visible = false
	_pause_root.theme = _kid_theme
	add_child(_pause_root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.05, 0.08, 0.18, 0.64)
	_pause_root.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.add_child(center)

	var card_height := 410.0 if is_android else 460.0
	var card := _make_panel(Vector2(410, card_height), Color(0.11, 0.14, 0.28, 0.95), Color(1.0, 0.84, 0.34))
	card.custom_minimum_size = Vector2(410, card_height)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var title := Label.new()
	title.text = "GAME PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.modulate = Color(1.0, 0.90, 0.36)
	vb.add_child(title)

	_lives_pause_label = Label.new()
	_lives_pause_label.text = "Lives: 3/3 (Full)"
	_lives_pause_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lives_pause_label.add_theme_font_size_override("font_size", 16)
	_lives_pause_label.modulate = Color(0.55, 0.98, 0.65)
	vb.add_child(_lives_pause_label)

	_resume_btn = Button.new()
	_resume_btn.text = "Keep Playing!"
	_resume_btn.custom_minimum_size = Vector2(270, 48)
	_style_button(_resume_btn, Color(0.20, 0.68, 0.42), Color(0.54, 0.98, 0.68), 19)
	_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	vb.add_child(_resume_btn)

	_pause_restart_btn = Button.new()
	_pause_restart_btn.text = "Start Over"
	_pause_restart_btn.custom_minimum_size = Vector2(270, 46)
	_style_button(_pause_restart_btn, Color(0.24, 0.52, 0.86), Color(0.58, 0.86, 1.0), 18)
	_pause_restart_btn.pressed.connect(func() -> void: rematch_requested.emit())
	vb.add_child(_pause_restart_btn)

	_touch_pause_btn = Button.new()
	_touch_pause_btn.text = "Touch Buttons: Auto"
	_touch_pause_btn.custom_minimum_size = Vector2(270, 44)
	_style_button(_touch_pause_btn, Color(0.46, 0.36, 0.74), Color(0.76, 0.66, 1.0), 16)
	_touch_pause_btn.pressed.connect(func() -> void: touch_mode_cycled.emit())
	_touch_pause_btn.visible = not is_android
	vb.add_child(_touch_pause_btn)

	var pause_audio_row := HBoxContainer.new()
	pause_audio_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pause_audio_row.add_theme_constant_override("separation", 12)
	vb.add_child(pause_audio_row)

	_music_pause_btn = Button.new()
	_music_pause_btn.text = "Music: ON"
	_music_pause_btn.custom_minimum_size = Vector2(130, 42)
	_style_button(_music_pause_btn, Color(0.22, 0.44, 0.66), Color(0.54, 0.84, 1.0), 16)
	_music_pause_btn.pressed.connect(func() -> void: music_toggled.emit())
	pause_audio_row.add_child(_music_pause_btn)

	_sfx_pause_btn = Button.new()
	_sfx_pause_btn.text = "Sounds: ON"
	_sfx_pause_btn.custom_minimum_size = Vector2(130, 42)
	_style_button(_sfx_pause_btn, Color(0.22, 0.44, 0.66), Color(0.54, 0.84, 1.0), 16)
	_sfx_pause_btn.pressed.connect(func() -> void: sfx_toggled.emit())
	pause_audio_row.add_child(_sfx_pause_btn)

	var menu_btn := Button.new()
	menu_btn.text = "Home Screen"
	menu_btn.custom_minimum_size = Vector2(270, 46)
	_style_button(menu_btn, Color(0.84, 0.44, 0.22), Color(1.0, 0.78, 0.46), 18)
	menu_btn.pressed.connect(func() -> void: menu_requested.emit())
	vb.add_child(menu_btn)


func _build_end_screen() -> void:
	_end_root = Control.new()
	_end_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_root.visible = false
	_end_root.theme = _kid_theme
	add_child(_end_root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.05, 0.08, 0.18, 0.72)
	_end_root.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_root.add_child(center)

	var card := _make_panel(Vector2(620, 440), Color(0.11, 0.14, 0.28, 0.96), Color(1.0, 0.86, 0.36))
	card.custom_minimum_size = Vector2(620, 440)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	_end_title_label = Label.new()
	_end_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title_label.add_theme_font_size_override("font_size", 40)
	_end_title_label.add_theme_constant_override("outline_size", 7)
	vb.add_child(_end_title_label)

	_end_subtitle_label = Label.new()
	_end_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_subtitle_label.add_theme_font_size_override("font_size", 20)
	vb.add_child(_end_subtitle_label)

	_end_stats_label = Label.new()
	_end_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_stats_label.modulate = Color(0.86, 0.90, 0.98)
	_end_stats_label.add_theme_font_size_override("font_size", 16)
	vb.add_child(_end_stats_label)

	_lives_end_label = Label.new()
	_lives_end_label.text = "Lives: 3/3 (Full)"
	_lives_end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lives_end_label.add_theme_font_size_override("font_size", 17)
	_lives_end_label.modulate = Color(0.55, 0.98, 0.65)
	vb.add_child(_lives_end_label)

	_refill_ad_end_btn = Button.new()
	_refill_ad_end_btn.text = "Watch Ad: Refill All Lives"
	_refill_ad_end_btn.custom_minimum_size = Vector2(280, 42)
	_refill_ad_end_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_button(_refill_ad_end_btn, Color(0.18, 0.66, 0.38), Color(0.54, 0.98, 0.70), 16)
	_refill_ad_end_btn.pressed.connect(func() -> void: refill_lives_ad_requested.emit())
	_refill_ad_end_btn.visible = false
	vb.add_child(_refill_ad_end_btn)

	_end_wait_label = Label.new()
	_end_wait_label.text = "Waiting for Player 1 to start again..."
	_end_wait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_wait_label.modulate = Color(1.0, 0.88, 0.45)
	_end_wait_label.add_theme_font_size_override("font_size", 17)
	_end_wait_label.visible = false
	vb.add_child(_end_wait_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	vb.add_child(btn_row)

	_rematch_btn = Button.new()
	_rematch_btn.text = "Play Again!"
	_rematch_btn.custom_minimum_size = Vector2(165, 50)
	_style_button(_rematch_btn, Color(0.20, 0.68, 0.42), Color(0.54, 0.98, 0.68), 18)
	_rematch_btn.pressed.connect(func() -> void: rematch_requested.emit())
	btn_row.add_child(_rematch_btn)

	_swap_btn = Button.new()
	_swap_btn.text = "Switch Sides"
	_swap_btn.custom_minimum_size = Vector2(165, 50)
	_style_button(_swap_btn, Color(0.24, 0.52, 0.86), Color(0.58, 0.86, 1.0), 18)
	_swap_btn.pressed.connect(func() -> void: swap_role_requested.emit())
	btn_row.add_child(_swap_btn)

	var menu_btn := Button.new()
	menu_btn.text = "Home Screen"
	menu_btn.custom_minimum_size = Vector2(165, 50)
	_style_button(menu_btn, Color(0.84, 0.44, 0.22), Color(1.0, 0.78, 0.46), 18)
	menu_btn.pressed.connect(func() -> void: menu_requested.emit())
	btn_row.add_child(menu_btn)


func _build_out_of_lives_modal() -> void:
	_out_of_lives_root = Control.new()
	_out_of_lives_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_out_of_lives_root.visible = false
	_out_of_lives_root.theme = _kid_theme
	add_child(_out_of_lives_root)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.03, 0.05, 0.12, 0.78)
	_out_of_lives_root.add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_out_of_lives_root.add_child(center)

	var card := _make_panel(Vector2(540, 320), Color(0.11, 0.14, 0.28, 0.98), Color(1.0, 0.54, 0.36))
	card.custom_minimum_size = Vector2(540, 320)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	var title := Label.new()
	title.text = "OUT OF LIVES!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_constant_override("outline_size", 6)
	title.modulate = Color(1.0, 0.48, 0.36)
	vb.add_child(title)

	_ool_message_label = Label.new()
	_ool_message_label.text = "You used all 3 lives!\nNext life restores in 05:00."
	_ool_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ool_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ool_message_label.add_theme_font_size_override("font_size", 17)
	vb.add_child(_ool_message_label)

	_ool_status_label = Label.new()
	_ool_status_label.text = "Loading ad..."
	_ool_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ool_status_label.add_theme_font_size_override("font_size", 15)
	_ool_status_label.modulate = Color(0.86, 0.90, 1.0)
	vb.add_child(_ool_status_label)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	vb.add_child(btn_row)

	_ool_watch_ad_btn = Button.new()
	_ool_watch_ad_btn.text = "Watch Ad (+3 Lives)"
	_ool_watch_ad_btn.custom_minimum_size = Vector2(240, 48)
	_style_button(_ool_watch_ad_btn, Color(0.18, 0.66, 0.38), Color(0.54, 0.98, 0.70), 17)
	_ool_watch_ad_btn.pressed.connect(func() -> void: refill_lives_ad_requested.emit())
	btn_row.add_child(_ool_watch_ad_btn)

	var wait_btn := Button.new()
	wait_btn.text = "Wait for Timer"
	wait_btn.custom_minimum_size = Vector2(180, 48)
	_style_button(wait_btn, Color(0.32, 0.38, 0.56), Color(0.68, 0.78, 1.0), 16)
	wait_btn.pressed.connect(func() -> void: show_out_of_lives(false))
	btn_row.add_child(wait_btn)


func _build_toast_overlay() -> void:
	_toast_label = Label.new()
	_toast_label.theme = _kid_theme
	_toast_label.anchor_left = 0.5
	_toast_label.anchor_right = 0.5
	_toast_label.offset_left = -360
	_toast_label.offset_right = 360
	_toast_label.offset_top = 108
	_toast_label.offset_bottom = 152
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 26)
	_toast_label.add_theme_constant_override("outline_size", 6)
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.visible = false
	add_child(_toast_label)


func _make_panel(min_size: Vector2, bg_color: Color = Color(0.11, 0.14, 0.28, 0.90), border_color: Color = Color(0.45, 0.74, 1.0, 0.90)) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = min_size
	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.set_border_width_all(3)
	style.border_width_bottom = 5
	style.set_corner_radius_all(18)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _make_role_card(title_text: String, body_text: String, accent: Color) -> Array:
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(360, 195)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(accent.r * 0.34, accent.g * 0.34, accent.b * 0.34, 0.95)
	normal.border_color = accent.lightened(0.22)
	normal.set_border_width_all(4)
	normal.border_width_bottom = 8
	normal.set_corner_radius_all(20)
	btn.add_theme_stylebox_override("normal", normal)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(accent.r * 0.52, accent.g * 0.52, accent.b * 0.52, 1.0)
	hover.border_color = Color(1.0, 0.95, 0.45)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)

	var focus_sb := hover.duplicate() as StyleBoxFlat
	focus_sb.set_border_width_all(5)
	focus_sb.border_width_bottom = 8
	btn.add_theme_stylebox_override("focus", focus_sb)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(vb)

	var t := Label.new()
	t.text = title_text
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 29)
	t.add_theme_constant_override("outline_size", 6)
	t.modulate = accent.lightened(0.45)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t)

	var b := Label.new()
	b.text = body_text
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", 17)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(b)

	return [btn, t, b]
