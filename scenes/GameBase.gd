extends Node3D
class_name GameBase

const VICTORY_CELEBRATION_SCENE: PackedScene = preload("res://scenes/VictoryCelebration.tscn")

@onready var OrCamera = $Camera if has_node("Camera") else null
@onready var OrPopup = $Popup if has_node("Popup") else null

var current_player = null
var game_start_time: float = 0.0
var is_dragging_camera: bool = false
var camera_sensitivity: float = 0.005
var orbit_yaw: float = 0.0
var orbit_pitch: float = 0.6
var orbit_radius: float = 65.0
var _last_cam_pos: Vector3 = Vector3.ZERO
var _touch_start_pos: Vector2 = Vector2.ZERO
var _touch_press_time: float = 0.0
var _is_touch_dragging: bool = false
var _active_touches: Dictionary = {}
var _last_pinch_distance: float = 0.0
var elapsed_time: float = 0.0
var _timer_label: Label = null
var _hud_margin: MarginContainer = null
var _menu_backdrop: Control = null
var _menu_panel: PanelContainer = null
var _menu_sound_btn: Button = null
var _menu_auto_btn: Button = null
var _menu_fullscreen_btn: Button = null
var _game_over_triggered: bool = false


## System notification handler for Android back button (Escape key emulation).
## @param what Notification type identifier.
func _notification(what: int):
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		Globals.play_ui_click()
		for player in self.board().players():
			if player.plays:
				player.dice().historical_report()
		get_tree().change_scene_to_file.call_deferred("res://scenes/Main.tscn")


## Scene entry point. Initializes board data, player turns, and auto-throws if AI.
func _ready():
	print("LOADING GAME: ", self.name)
	if Globals.game_data == null or Globals.game_data.is_empty():
		var max_p = 3 if self.name == "Game3" else (6 if self.name == "Game6" else 4)
		Globals.new_game(max_p)
		
	self.game_start_time = Time.get_unix_time_from_system()
	_configure_mobile_shadows()
	setup_timer_ui()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_apply_hud_safe_margins):
		get_viewport().size_changed.connect(_apply_hud_safe_margins)
	var d = Globals.game_data

	# Check if transition came from GameDiceStart (pieces already animated) or saved game load
	var animate = not Globals.from_dice_start
	Globals.from_dice_start = false

	# Load global game state into board and pieces and wait for piece placement to complete
	await Globals.game_load_glogals_game_data(self, true, animate)

	# Check if any active player has already won upon loading scene
	if await self.check_game_over():
		return

	# Set active starting player
	self.current_player = self.board().players()[d["current"]]
	self.current_player.can_move_pieces = false
	self.current_player.dice_throws = []
	self.current_player.can_throw_dice = true
	
	# Skip turn if starting player is non-participating or has won
	if self.current_player.plays == false or self.current_player.has_won():
		self.change_current_player()
		return

	# Update dice visibility so only current player's dice is visible
	for p in self.board().players():
		p.dice().visible = (p == self.current_player)
	
	# Automatically trigger dice throw for AI or automatic mode
	if self.current_player.ia == true or Globals.settings.get("automatic", true):
		self.current_player.dice().on_clicked()


## Returns the BoardBase child node instance.
## Virtual method to be overridden by child scenes if board node name differs.
## @return BoardBase node instance.
func board() -> BoardBase:
	for child in get_children():
		if child is BoardBase:
			return child
	return null


## Performs a 3D raycast query from a 2D screen position into the scene world.
## @param screen_pos 2D position on screen.
## @return Physics object collider hit by raycast, or null.
func get_object_at_position(screen_pos: Vector2):
	if not OrCamera:
		return null
	var ray_from = OrCamera.project_ray_origin(screen_pos)
	var ray_to = ray_from + OrCamera.project_ray_normal(screen_pos) * 100
	var space_state = get_world_3d().direct_space_state
	var selection = space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ray_from, ray_to))
	if len(selection) == 0:
		return null
	return selection.collider


## Performs a 3D raycast query from mouse position into the scene world.
## @return Physics object collider hit by raycast, or null.
func get_object_under_mouse():
	return get_object_at_position(get_viewport().get_mouse_position())


## Handles click or touch interaction with 3D object (Piece or Dice).
## @param object Physics object hit by 3D raycast query.
func handle_object_click(object):
	if object == null:
		return
		
	if object is Piece:
		if object.player() == self.current_player and object.player().can_move_pieces:
			object.on_clicked()
		else:
			var click_sound = get_node_or_null("Click")
			if click_sound:
				click_sound.play()
			
	if object is Dice:
		if object.player() == self.current_player and object.player().can_throw_dice:
			object.on_clicked()
		else:
			var click_sound = get_node_or_null("Click")
			if click_sound:
				click_sound.play()


## Handles right-click or long-press touch interaction displaying piece/dice detail popup.
## @param object Physics object hit by 3D raycast query.
func handle_object_right_click(object):
	if object == null or not OrPopup:
		return
		
	if object is Piece:
		var p_name = object.player().playername if object.player() else "Unknown"
		var p_idx = object.player().pieces().find(object) + 1 if object.player() else 0
		var sq = object.square()
		var sq_str = "N/A"
		var sq_type_str = ""
		if sq != null:
			sq_str = "#" + str(sq.id)
			sq_type_str = " [color=#888888](" + sq.type_name() + ")[/color]"
			
		var title = tr("Piece Details") + " #" + str(p_idx)
		
		var cyan = "#00E5FF"
		var yellow = "#FFD700"
		var green = "#55FF55"
		var red = "#FF5555"
		var orange = "#FFAA00"
		
		var s = "[color=" + cyan + "][b]" + tr("Player") + ":[/b][/color] " + p_name + "\n"
		s += "[color=" + cyan + "][b]" + tr("Piece") + ":[/b][/color] #" + str(p_idx) + "  |  [color=" + cyan + "][b]" + tr("Square") + ":[/b][/color] " + sq_str + sq_type_str + "\n"
		s += "[color=" + cyan + "][b]" + tr("Route Position") + ":[/b][/color] " + str(object.route_position) + "\n\n"
		
		# Threats received at current square
		var threats_in = object.threats_at(sq)
		if threats_in.size() > 0:
			var t_in_list = []
			for tp in threats_in:
				var tp_num = tp.player().pieces().find(tp) + 1
				t_in_list.append(tp.player().playername + " #" + str(tp_num))
			s += "[color=" + red + "][b]" + tr("Threats received") + ":[/b][/color] " + str(threats_in.size()) + " (" + ", ".join(t_in_list) + ")\n"
		else:
			s += "[color=" + green + "][b]" + tr("Threats received") + ":[/b][/color] 0 (" + tr("Safe") + ")\n"
		
		# Threats generated on opponent pieces
		var threats_out = object.threats_generated()
		if threats_out.size() > 0:
			var t_out_list = []
			for tp in threats_out:
				var tp_num = tp.player().pieces().find(tp) + 1
				t_out_list.append(tp.player().playername + " #" + str(tp_num))
			s += "[color=" + orange + "][b]" + tr("Threats generated") + ":[/b][/color] " + str(threats_out.size()) + " (" + ", ".join(t_out_list) + ")\n"
		else:
			s += "[color=" + yellow + "][b]" + tr("Threats generated") + ":[/b][/color] 0\n"
		
		# Turn movement analysis if it is current player's turn
		if object.player() == self.current_player and object.player().can_move_pieces:
			s += "\n[color=" + yellow + "][b]--- " + tr("Turn Status") + " ---[/b][/color]\n"
			
			var can_m = "[color=" + green + "]" + tr("Yes") + "[/color]" if object.can_move_stm() else "[color=" + red + "]" + tr("No") + "[/color]"
			s += "  • [b]" + tr("Can move") + ":[/b] " + can_m + "\n"
			
			var can_e_b = "[color=" + green + "]" + tr("Yes") + "[/color]" if object.can_eat_before_stm() else "[color=" + red + "]" + tr("No") + "[/color]"
			s += "  • [b]" + tr("Can eat before") + ":[/b] " + can_e_b + "\n"
			
			var target_pos = object.route_position + object.squares_to_move()
			var target_sq = object.route().square_at(target_pos)
			var can_e_a = "[color=" + green + "]" + tr("Yes (+20)") + "[/color]" if object.can_eat_at_route_position(target_pos, false) else "[color=" + red + "]" + tr("No") + "[/color]"
			s += "  • [b]" + tr("Can eat after") + ":[/b] " + can_e_a + "\n"
			
			if target_sq != null:
				var threats_after = object.threats_at(target_sq)
				var t_aft_str = "[color=" + green + "]0[/color]" if threats_after.size() == 0 else "[color=" + red + "]" + str(threats_after.size()) + "[/color]"
				s += "  • [b]" + tr("Threats after move") + ":[/b] " + t_aft_str + "\n"
				
		OrPopup.set_text(s, title)
		
	if object is Dice and OS.is_debug_build():
		OrPopup.set_text(object.historical_report(), tr("Dice History Report"))


## Evaluates if any active player has won and triggers the unified victory celebration sequence.
## Records match history, launches the falling-streamers VictoryCelebration scene, and returns to Main.
## @return True if a winner was confirmed and game transition initiated.
func check_game_over() -> bool:
	# Prevent duplicate victory triggers if already handling game over
	if _game_over_triggered:
		return true

	if not self.board():
		return false
		
	for player in self.board().players_than_plays():
		if player.has_won():
			# Freeze match timer immediately upon victory and refresh HUD display
			_game_over_triggered = true
			update_timer_ui()

			# Record frozen match duration and winner in persistent game history
			Globals.add_game_history_entry(self.elapsed_time, player, self.board())

			# Instantiate and display the colorful falling streamers victory celebration scene
			var celebration = VICTORY_CELEBRATION_SCENE.instantiate()
			add_child(celebration)
			celebration.start_celebration(player.playername, player.color)
			await celebration.celebration_finished
			
			print("Registering end of game:")	
			var fields = {
				"game_uuid": Globals.game_data.get("game_uuid", "") if Globals.game_data is Dictionary else "",
				"human_won": not player.ia,
			}
			print(fields)
			get_tree().change_scene_to_file.call_deferred("res://scenes/Main.tscn")
			return true
	return false


## Handles unhandled mouse wheel events, mouse drags, and touch screen inputs (tap, long-press, orbit drag, and two-finger pinch-to-zoom).
## @param event Input event object.
func _unhandled_input(event: InputEvent):
	# Ignore 3D board gestures while the in-game dropdown menu is open
	if _is_game_menu_open():
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			is_dragging_camera = event.is_pressed()
		elif event.is_pressed():
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				zoom_camera(-2.5)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				zoom_camera(2.5)
				
	elif event is InputEventMouseMotion and is_dragging_camera:
		orbit_camera(event.relative)
		
	elif event is InputEventScreenTouch:
		if event.pressed:
			# Track active touch points for multi-touch pinch-to-zoom
			_active_touches[event.index] = event.position
			if _active_touches.size() == 1:
				_touch_start_pos = event.position
				_touch_press_time = Time.get_ticks_msec()
				_is_touch_dragging = false
			elif _active_touches.size() == 2:
				# Entering two-finger pinch gesture cancels single-finger tap
				_is_touch_dragging = true
				var pts = _active_touches.values()
				_last_pinch_distance = pts[0].distance_to(pts[1])
		else:
			_active_touches.erase(event.index)
			if _active_touches.size() < 2:
				_last_pinch_distance = 0.0
			if not _is_touch_dragging and _active_touches.is_empty():
				var press_duration = (Time.get_ticks_msec() - _touch_press_time) / 1000.0
				var object = get_object_at_position(event.position)
				if press_duration >= 0.4:
					if object != null:
						handle_object_right_click(object)
					else:
						# Long press on empty background opens the in-game menu as an extra shortcut
						_toggle_game_menu(true)
					get_viewport().set_input_as_handled()
				else:
					if object != null:
						handle_object_click(object)
						get_viewport().set_input_as_handled()
					
	elif event is InputEventScreenDrag:
		_active_touches[event.index] = event.position
		if _active_touches.size() >= 2:
			# Two-finger pinch-to-zoom gesture (spread fingers = zoom in, pinch = zoom out)
			_is_touch_dragging = true
			var pts = _active_touches.values()
			var current_dist: float = pts[0].distance_to(pts[1])
			if _last_pinch_distance > 0.0:
				var delta_dist: float = current_dist - _last_pinch_distance
				if abs(delta_dist) > 1.0:
					zoom_camera(-delta_dist * 0.08)
			_last_pinch_distance = current_dist
			get_viewport().set_input_as_handled()
		elif OS.has_feature("mobile") or OS.get_name() in ["Android", "iOS"]:
			if (event.position - _touch_start_pos).length() > 15.0:
				_is_touch_dragging = true
				orbit_camera(event.relative)


## Syncs spherical coordinate angles with current camera position if camera moved externally.
func update_orbit_from_camera_if_needed():
	if not OrCamera:
		return
	if OrCamera.global_transform.origin != _last_cam_pos:
		var target = Vector3(0, 0, 0)
		var offset = OrCamera.global_transform.origin - target
		orbit_radius = offset.length()
		if orbit_radius > 0.001:
			var ratio = clamp(offset.y / orbit_radius, -1.0, 1.0)
			orbit_pitch = clamp(asin(ratio), 0.08, 1.45)
			orbit_yaw = atan2(offset.x, offset.z)
		_last_cam_pos = OrCamera.global_transform.origin


## Orbits 3D camera around board center (0, 0, 0) using spherical coordinates.
## @param relative Mouse movement vector.
func orbit_camera(relative: Vector2):
	if not OrCamera:
		return
	update_orbit_from_camera_if_needed()
	orbit_yaw -= relative.x * camera_sensitivity
	orbit_pitch = clamp(orbit_pitch - relative.y * camera_sensitivity, 0.08, 1.45)
	
	var target = Vector3(0, 0, 0)
	var x = orbit_radius * cos(orbit_pitch) * sin(orbit_yaw)
	var y = orbit_radius * sin(orbit_pitch)
	var z = orbit_radius * cos(orbit_pitch) * cos(orbit_yaw)
	
	var new_pos = target + Vector3(x, y, z)
	OrCamera.global_transform.origin = new_pos
	OrCamera.look_at(target, Vector3.UP)
	_last_cam_pos = new_pos


## Adjusts 3D camera zoom level along its viewing vector.
## @param amount Zoom distance offset.
func zoom_camera(amount: float):
	if not OrCamera:
		return
	var forward = -OrCamera.global_transform.basis.z.normalized()
	var new_pos = OrCamera.global_transform.origin + forward * (-amount)
	if new_pos.y >= 8.0 and new_pos.y <= 120.0:
		OrCamera.global_transform.origin = new_pos


## Rotates turn to next participating player, saves game state, and initiates turn action.
func change_current_player():
	if await self.check_game_over():
		return

	var all_players = self.board().players()
	if self.current_player == null:
		self.current_player = all_players[0]
	else:
		var curr_idx = all_players.find(self.current_player)
		self.current_player = all_players[(curr_idx + 1) % all_players.size()]
		
	print("Current player now is ", self.current_player.playername)
		
	if self.current_player.plays == false or self.current_player.has_won():
		self.change_current_player()
		return
		
	self.current_player.last_piece_moved = null
	self.current_player.can_move_pieces = false
	self.current_player.dice_throws = []
	self.current_player.extra_moves = []
	self.current_player.can_throw_dice = true
	
	for p in self.board().players():
		p.dice().visible = (p == self.current_player)
	
	for p in self.board().players():
		for piece in p.pieces():
			if piece.visible:
				piece.correct_position_and_drop(0.12)
	
	Globals.save_game(self)
	
	if self.current_player.ia == true:
		self.current_player.dice().on_clicked()
	else:
		if Globals.settings.get("automatic", true) == true:
			self.current_player.dice().on_clicked()


## Common frame process loop handling match timer, mouse clicks, camera zoom, sound toggle, and exit navigation.
## @param delta Frame time delta.
func _process(delta: float) -> void:
	# Advance match timer only while gameplay is active; freeze once game over is triggered
	if not _game_over_triggered:
		self.elapsed_time += delta
		update_timer_ui()

	if not _game_over_triggered and not _is_game_menu_open() and Input.is_action_just_pressed("left_click"):
		# Avoid clicking 3D pieces through top HUD controls
		if get_viewport().gui_get_hovered_control() == null:
			var object = get_object_under_mouse()
			if Input.is_key_pressed(KEY_SHIFT):
				handle_object_right_click(object)
			else:
				handle_object_click(object)

	# Process variant-specific camera view shortcuts
	process_camera_inputs(delta)

	# Process camera zoom
	if Input.is_action_just_pressed("zoom_in") or Input.is_action_pressed("zoom_in"):
		zoom_camera(-1.5)
	if Input.is_action_just_pressed("zoom_out") or Input.is_action_pressed("zoom_out"):
		zoom_camera(1.5)

	# Handle toggle sound shortcut ('S' key) and display notification on board
	if Input.is_action_just_pressed("toggle_sound"):
		var is_sound_enabled = Globals.toggle_sound()
		var msg = tr("Sound ON") if is_sound_enabled else tr("Sound OFF")
		var text_color = Color.GREEN if is_sound_enabled else Color.RED
		var debug_text = get_node_or_null("DebugFloatingText")
		if debug_text:
			debug_text.show_text(msg, text_color)

	# Handle exit key shortcut back to main menu
	if Input.is_action_just_pressed("exit"):
		Globals.play_ui_click()
		if self.board():
			for player in self.board().players():
				if player.plays:
					player.dice().historical_report()
		await Globals.fade_to_scene(get_tree(), "res://scenes/Main.tscn")


## Calculates safe inset HUD margins respecting mobile display cutouts (notches / rounded corners)
## while keeping HUD controls comfortably inward from screen edges on all devices.
## @return Dictionary with keys "left", "right", and "top" in viewport pixels.
func _get_hud_safe_margins() -> Dictionary:
	var min_side: int = 56
	var min_top: int = 24
	var left_margin: int = min_side
	var right_margin: int = min_side
	var top_margin: int = min_top

	var win_size: Vector2i = DisplayServer.window_get_size()
	var safe_area: Rect2i = DisplayServer.get_display_safe_area()
	var vp_size: Vector2 = get_viewport().get_visible_rect().size if get_viewport() else Vector2(win_size)

	if win_size.x > 0 and win_size.y > 0 and safe_area.size.x > 0 and safe_area.size.y > 0:
		# Convert physical screen safe-area insets into viewport coordinates with extra breathing room
		var scale_x: float = vp_size.x / float(win_size.x)
		var scale_y: float = vp_size.y / float(win_size.y)
		var safe_left: int = int(ceil(max(0, safe_area.position.x) * scale_x)) + 20
		var safe_right: int = int(ceil(max(0, win_size.x - (safe_area.position.x + safe_area.size.x)) * scale_x)) + 20
		var safe_top: int = int(ceil(max(0, safe_area.position.y) * scale_y)) + 16
		left_margin = max(min_side, safe_left)
		right_margin = max(min_side, safe_right)
		top_margin = max(min_top, safe_top)

	return {
		"left": left_margin,
		"right": right_margin,
		"top": top_margin,
	}


## Updates safe inset margins for the unified top-right HUD (clock + burger menu).
## @return void
func _apply_hud_safe_margins() -> void:
	var margins: Dictionary = _get_hud_safe_margins()
	if _hud_margin != null:
		_hud_margin.add_theme_constant_override("margin_top", margins["top"])
		_hud_margin.add_theme_constant_override("margin_right", margins["right"])


## Creates a reusable dark translucent HUD StyleBoxFlat with golden border matching the board HUD theme.
## @param radius Corner radius in pixels.
## @param pad_x Horizontal content padding in pixels.
## @param pad_y Vertical content padding in pixels.
## @return Configured StyleBoxFlat resource.
func _create_hud_panel_style(radius: int = 8, pad_x: int = 12, pad_y: int = 6) -> StyleBoxFlat:
	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.08, 0.10, 0.14, 0.86)
	panel_style.border_color = Color(0.85, 0.70, 0.20, 0.88)
	panel_style.border_width_left = 1
	panel_style.border_width_top = 1
	panel_style.border_width_right = 1
	panel_style.border_width_bottom = 1
	panel_style.corner_radius_top_left = radius
	panel_style.corner_radius_top_right = radius
	panel_style.corner_radius_bottom_left = radius
	panel_style.corner_radius_bottom_right = radius
	panel_style.content_margin_left = pad_x
	panel_style.content_margin_top = pad_y
	panel_style.content_margin_right = pad_x
	panel_style.content_margin_bottom = pad_y
	return panel_style


## Constructs the unified top-right HUD containing the match timer and collapsible burger menu side by side.
## Uses safe-area margins so both controls remain comfortably inward from screen edges and notches.
## @return void
func setup_timer_ui() -> void:
	if has_node("GameHUD"):
		return

	var canvas = CanvasLayer.new()
	canvas.name = "GameHUD"
	canvas.layer = 15
	add_child(canvas)

	# Full-screen invisible backdrop to dismiss dropdown when tapping outside
	_menu_backdrop = Control.new()
	_menu_backdrop.name = "MenuBackdrop"
	_menu_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu_backdrop.visible = false
	_menu_backdrop.gui_input.connect(_on_menu_backdrop_gui_input)
	canvas.add_child(_menu_backdrop)

	# Single top-right safe-area container grouping clock + burger button and dropdown below them
	_hud_margin = MarginContainer.new()
	_hud_margin.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_hud_margin.anchor_left = 1.0
	_hud_margin.anchor_right = 1.0
	_hud_margin.anchor_top = 0.0
	_hud_margin.anchor_bottom = 0.0
	_hud_margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	canvas.add_child(_hud_margin)

	var root_vbox = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	_hud_margin.add_child(root_vbox)

	# Top bar row: [ Clock ] [ Burger ] aligned together on the right
	var top_bar_hbox = HBoxContainer.new()
	top_bar_hbox.add_theme_constant_override("separation", 10)
	top_bar_hbox.alignment = BoxContainer.ALIGNMENT_END
	root_vbox.add_child(top_bar_hbox)

	# Timer pill container
	var timer_panel = PanelContainer.new()
	timer_panel.custom_minimum_size = Vector2(0, 42)
	timer_panel.add_theme_stylebox_override("panel", _create_hud_panel_style(8, 12, 6))
	top_bar_hbox.add_child(timer_panel)

	var timer_hbox = HBoxContainer.new()
	timer_hbox.add_theme_constant_override("separation", 8)
	timer_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	timer_panel.add_child(timer_hbox)

	# Draw a crisp vector clock icon instead of a system emoji to ensure consistent rendering on all platforms
	timer_hbox.add_child(_create_clock_icon())

	_timer_label = Label.new()
	_timer_label.text = "00:00"
	_timer_label.add_theme_font_size_override("font_size", 18)
	_timer_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.65))
	timer_hbox.add_child(_timer_label)

	# Compact burger button placed right next to the timer
	var burger_btn = Button.new()
	burger_btn.name = "BurgerButton"
	burger_btn.text = ""
	burger_btn.custom_minimum_size = Vector2(46, 42)
	burger_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	burger_btn.add_theme_stylebox_override("normal", _create_hud_panel_style(8, 10, 4))
	var hover_style = _create_hud_panel_style(8, 10, 4)
	hover_style.bg_color = Color(0.14, 0.18, 0.25, 0.94)
	burger_btn.add_theme_stylebox_override("hover", hover_style)
	burger_btn.add_theme_stylebox_override("pressed", hover_style)
	burger_btn.pressed.connect(_on_burger_button_pressed)
	burger_btn.add_child(_create_burger_icon())
	top_bar_hbox.add_child(burger_btn)

	# Collapsible dropdown menu panel aligned to the right under the top bar
	_menu_panel = PanelContainer.new()
	_menu_panel.name = "MenuPanel"
	_menu_panel.visible = false
	_menu_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_menu_panel.add_theme_stylebox_override("panel", _create_hud_panel_style(10, 12, 10))
	root_vbox.add_child(_menu_panel)

	var items_vbox = VBoxContainer.new()
	items_vbox.add_theme_constant_override("separation", 8)
	_menu_panel.add_child(items_vbox)

	# Row 1: Zoom Out / Zoom In buttons side by side
	var zoom_hbox = HBoxContainer.new()
	zoom_hbox.add_theme_constant_override("separation", 8)
	items_vbox.add_child(zoom_hbox)

	var zoom_out_btn = _create_menu_action_button("-  " + tr("Zoom Out"))
	zoom_out_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zoom_out_btn.pressed.connect(_on_menu_zoom_out_pressed)
	zoom_hbox.add_child(zoom_out_btn)

	var zoom_in_btn = _create_menu_action_button("+  " + tr("Zoom In"))
	zoom_in_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zoom_in_btn.pressed.connect(_on_menu_zoom_in_pressed)
	zoom_hbox.add_child(zoom_in_btn)

	# Row 2: Default top-down camera view
	var default_view_btn = _create_menu_action_button(tr("Default view"))
	default_view_btn.pressed.connect(_on_menu_default_view_pressed)
	items_vbox.add_child(default_view_btn)

	# Row 3: Toggle Sound
	_menu_sound_btn = _create_menu_action_button("")
	_menu_sound_btn.pressed.connect(_on_menu_sound_pressed)
	items_vbox.add_child(_menu_sound_btn)

	# Row 4: Toggle Automatic Dice
	_menu_auto_btn = _create_menu_action_button("")
	_menu_auto_btn.pressed.connect(_on_menu_auto_dice_pressed)
	items_vbox.add_child(_menu_auto_btn)

	# Row 5: Toggle Full Screen
	_menu_fullscreen_btn = _create_menu_action_button("")
	_menu_fullscreen_btn.pressed.connect(_on_menu_fullscreen_pressed)
	items_vbox.add_child(_menu_fullscreen_btn)

	# Separator before Back to Main Menu
	var sep = HSeparator.new()
	items_vbox.add_child(sep)

	# Row 6: Back to Main Menu
	var back_btn = _create_menu_action_button(tr("Back to Main Menu"))
	back_btn.add_theme_color_override("font_color", Color(1.0, 0.55, 0.55))
	back_btn.pressed.connect(_on_menu_back_pressed)
	items_vbox.add_child(back_btn)

	_refresh_game_menu_labels()
	_apply_hud_safe_margins()


## Creates a crisp vector-drawn clock icon Control (no emoji font dependency).
## @return Control node that renders a golden clock icon.
func _create_clock_icon() -> Control:
	var icon = Control.new()
	icon.custom_minimum_size = Vector2(20, 20)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func():
		var col: Color = Color(1.0, 0.92, 0.65)
		var center: Vector2 = Vector2(10.0, 11.0)
		var radius: float = 7.5
		# Outer clock bezel
		icon.draw_arc(center, radius, 0.0, TAU, 28, col, 1.8, true)
		# Top stopwatch crown
		icon.draw_line(Vector2(7.5, 1.8), Vector2(12.5, 1.8), col, 1.8, true)
		icon.draw_line(Vector2(10.0, 1.8), Vector2(10.0, 3.5), col, 1.6, true)
		# Clock hands (12 o'clock and 2:30)
		icon.draw_line(center, center + Vector2(0.0, -4.5), col, 1.8, true)
		icon.draw_line(center, center + Vector2(3.6, 1.6), col, 1.6, true)
	)
	return icon


## Creates a crisp vector-drawn 3-bar hamburger icon Control (no Unicode glyph dependency).
## @return Control node that renders three centered golden horizontal bars.
func _create_burger_icon() -> Control:
	var icon = Control.new()
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func():
		var col: Color = Color(1.0, 0.92, 0.65)
		var w: float = icon.size.x
		var h: float = icon.size.y
		var bar_w: float = 22.0
		var bar_h: float = 2.8
		var gap: float = 6.2
		var x0: float = (w - bar_w) * 0.5
		var cy: float = h * 0.5
		# Draw top, middle, and bottom rounded bars
		for offset_y in [-gap, 0.0, gap]:
			var rect = Rect2(x0, cy + offset_y - bar_h * 0.5, bar_w, bar_h)
			icon.draw_rect(rect, col, true)
	)
	return icon


## Helper building a styled touch-friendly button for the in-game dropdown menu.
## @param label_text Display text for the button.
## @return Configured Button node.
func _create_menu_action_button(label_text: String) -> Button:
	var btn = Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(220, 42)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", Color(0.95, 0.95, 0.98))

	var normal_style = StyleBoxFlat.new()
	normal_style.bg_color = Color(0.14, 0.17, 0.24, 0.90)
	normal_style.corner_radius_top_left = 6
	normal_style.corner_radius_top_right = 6
	normal_style.corner_radius_bottom_left = 6
	normal_style.corner_radius_bottom_right = 6
	normal_style.content_margin_left = 14
	normal_style.content_margin_top = 8
	normal_style.content_margin_right = 14
	normal_style.content_margin_bottom = 8
	btn.add_theme_stylebox_override("normal", normal_style)

	var hover_style = normal_style.duplicate()
	hover_style.bg_color = Color(0.22, 0.27, 0.37, 0.96)
	btn.add_theme_stylebox_override("hover", hover_style)
	btn.add_theme_stylebox_override("pressed", hover_style)
	return btn


## Returns true if the in-game dropdown menu panel is currently visible.
## @return Boolean open state.
func _is_game_menu_open() -> bool:
	return _menu_panel != null and _menu_panel.visible


## Opens or closes the in-game dropdown menu and synchronizes toggle labels.
## @param open True to show the dropdown menu, false to hide it.
## @return void
func _toggle_game_menu(open: bool) -> void:
	if _menu_panel == null:
		return
	if open:
		_refresh_game_menu_labels()
	_menu_panel.visible = open
	if _menu_backdrop != null:
		_menu_backdrop.visible = open


## Synchronizes dynamic ON/OFF state labels inside the in-game dropdown menu.
## @return void
func _refresh_game_menu_labels() -> void:
	var sound_on: bool = bool(Globals.settings.get("sound", true))
	var auto_on: bool = bool(Globals.settings.get("automatic", true))
	var fs_on: bool = Globals.is_window_mode_fullscreen()

	if _menu_sound_btn != null:
		_menu_sound_btn.text = tr("Sound ON") if sound_on else tr("Sound OFF")
	if _menu_auto_btn != null:
		_menu_auto_btn.text = tr("Automatic dice") + ": " + (tr("ON") if auto_on else tr("OFF"))
	if _menu_fullscreen_btn != null:
		_menu_fullscreen_btn.text = tr("Full screen") + ": " + (tr("ON") if fs_on else tr("OFF"))


## Burger button click handler toggling the in-game dropdown menu visibility.
## @return void
func _on_burger_button_pressed() -> void:
	Globals.play_ui_click()
	_toggle_game_menu(not _is_game_menu_open())


## Backdrop input handler closing the in-game dropdown menu when tapping outside.
## @param event Incoming GUI input event.
## @return void
func _on_menu_backdrop_gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		_toggle_game_menu(false)
		get_viewport().set_input_as_handled()


## Menu action handler zooming the 3D camera closer to the board.
## @return void
func _on_menu_zoom_in_pressed() -> void:
	Globals.play_ui_click()
	zoom_camera(-4.0)


## Menu action handler zooming the 3D camera further away from the board.
## @return void
func _on_menu_zoom_out_pressed() -> void:
	Globals.play_ui_click()
	zoom_camera(4.0)


## Menu action handler resetting the 3D camera to the board's default top-down view.
## @return void
func _on_menu_default_view_pressed() -> void:
	Globals.play_ui_click()
	if self.board() != null and OrCamera != null:
		self.board().setup_camera_top(OrCamera)
		update_orbit_from_camera_if_needed()
	_toggle_game_menu(false)


## Menu action handler toggling master audio mute state.
## @return void
func _on_menu_sound_pressed() -> void:
	var is_sound_enabled = Globals.toggle_sound()
	Globals.play_ui_click()
	_refresh_game_menu_labels()
	var msg = tr("Sound ON") if is_sound_enabled else tr("Sound OFF")
	var text_color = Color.GREEN if is_sound_enabled else Color.RED
	var debug_text = get_node_or_null("DebugFloatingText")
	if debug_text:
		debug_text.show_text(msg, text_color)


## Menu action handler toggling automatic dice rolling and saving the preference.
## @return void
func _on_menu_auto_dice_pressed() -> void:
	Globals.play_ui_click()
	var new_state: bool = not bool(Globals.settings.get("automatic", true))
	Globals.settings["automatic"] = new_state
	Globals.save_settings()
	_refresh_game_menu_labels()
	# If turned ON while a human player is waiting to throw the dice, trigger the roll immediately
	if new_state and not _game_over_triggered and self.current_player != null:
		if not self.current_player.ia and self.current_player.can_throw_dice:
			self.current_player.dice().on_clicked()


## Menu action handler toggling fullscreen window display mode and saving the preference.
## @return void
func _on_menu_fullscreen_pressed() -> void:
	Globals.play_ui_click()
	var new_fs: bool = not Globals.is_window_mode_fullscreen()
	Globals.settings["full_screen"] = new_fs
	Globals.set_window_mode_fullscreen(new_fs)
	Globals.save_settings()
	_refresh_game_menu_labels()


## Menu action handler returning from active gameplay to the Main Menu.
## @return void
func _on_menu_back_pressed() -> void:
	Globals.play_ui_click()
	_toggle_game_menu(false)
	if self.board():
		for player in self.board().players():
			if player.plays:
				player.dice().historical_report()
	await Globals.fade_to_scene(get_tree(), "res://scenes/Main.tscn")


## Updates top-right HUD timer label string with formatted elapsed match duration.
func update_timer_ui() -> void:
	if _timer_label:
		var total_sec = int(elapsed_time)
		var hrs = total_sec / 3600
		var mins = (total_sec % 3600) / 60
		var secs = total_sec % 60
		if hrs > 0:
			_timer_label.text = "%02d:%02d:%02d" % [hrs, mins, secs]
		else:
			_timer_label.text = "%02d:%02d" % [mins, secs]


## Applies mobile-only directional shadow optimization (Orthogonal mode) so Android renders
## crisp board shadows without affecting desktop PSSM shadow settings.
## @return void
func _configure_mobile_shadows() -> void:
	if OS.has_feature("mobile") or OS.get_name() in ["Android", "iOS"]:
		var dir_light: DirectionalLight3D = get_node_or_null("DirectionalLight")
		if dir_light != null:
			dir_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			dir_light.shadow_blur = 1.5


## Virtual method overridden by specialized game variants (Game3, Game4, Game6) for camera preset views.
## @param _delta Frame time delta.
func process_camera_inputs(_delta: float) -> void:
	pass
