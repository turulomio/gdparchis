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
var elapsed_time: float = 0.0
var _timer_label: Label = null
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
	setup_timer_ui()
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


## Handles unhandled mouse wheel events, mouse drags, and touch screen inputs for camera orbit.
## @param event Input event object.
func _unhandled_input(event: InputEvent):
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
			_touch_start_pos = event.position
			_touch_press_time = Time.get_ticks_msec()
			_is_touch_dragging = false
		else:
			if not _is_touch_dragging:
				var press_duration = (Time.get_ticks_msec() - _touch_press_time) / 1000.0
				var object = get_object_at_position(event.position)
				if press_duration >= 0.4:
					if object != null:
						handle_object_right_click(object)
					else:
						var is_sound_enabled = Globals.toggle_sound()
						var msg = tr("Sound ON") if is_sound_enabled else tr("Sound OFF")
						var text_color = Color.GREEN if is_sound_enabled else Color.RED
						var debug_text = get_node_or_null("DebugFloatingText")
						if debug_text:
							debug_text.show_text(msg, text_color)
					get_viewport().set_input_as_handled()
				else:
					if object != null:
						handle_object_click(object)
						get_viewport().set_input_as_handled()
					
	elif event is InputEventScreenDrag:
		if OS.has_feature("mobile") or OS.get_name() in ["Android", "iOS"]:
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

	if not _game_over_triggered and Input.is_action_just_pressed("left_click"):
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


## Constructs top-right HUD timer panel container displaying accumulated match duration.
func setup_timer_ui() -> void:
	if has_node("TimerHUD"):
		return
		
	var canvas = CanvasLayer.new()
	canvas.name = "TimerHUD"
	canvas.layer = 10
	add_child(canvas)
	
	var margin_container = MarginContainer.new()
	margin_container.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	margin_container.anchor_left = 1.0
	margin_container.anchor_right = 1.0
	margin_container.anchor_top = 0.0
	margin_container.anchor_bottom = 0.0
	margin_container.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	margin_container.add_theme_constant_override("margin_top", 16)
	margin_container.add_theme_constant_override("margin_right", 16)
	canvas.add_child(margin_container)
	
	var panel = PanelContainer.new()
	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.08, 0.10, 0.14, 0.82)
	panel_style.border_color = Color(0.85, 0.70, 0.20, 0.85)
	panel_style.border_width_left = 1
	panel_style.border_width_top = 1
	panel_style.border_width_right = 1
	panel_style.border_width_bottom = 1
	panel_style.corner_radius_top_left = 8
	panel_style.corner_radius_top_right = 8
	panel_style.corner_radius_bottom_left = 8
	panel_style.corner_radius_bottom_right = 8
	panel_style.content_margin_left = 12
	panel_style.content_margin_top = 6
	panel_style.content_margin_right = 14
	panel_style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", panel_style)
	margin_container.add_child(panel)
	
	var hbox = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	panel.add_child(hbox)
	
	var icon_lbl = Label.new()
	icon_lbl.text = "⏱️"
	icon_lbl.add_theme_font_size_override("font_size", 16)
	hbox.add_child(icon_lbl)
	
	_timer_label = Label.new()
	_timer_label.text = "00:00"
	_timer_label.add_theme_font_size_override("font_size", 18)
	_timer_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.65))
	hbox.add_child(_timer_label)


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


## Virtual method overridden by specialized game variants (Game3, Game4, Game6) for camera preset views.
## @param _delta Frame time delta.
func process_camera_inputs(_delta: float) -> void:
	pass
