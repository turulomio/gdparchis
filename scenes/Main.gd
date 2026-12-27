extends Node3D

@onready var Dice1Pivot = get_node_or_null("Dice1Pivot")
@onready var Dice2Pivot = get_node_or_null("Dice2Pivot")

var http_request: HTTPRequest
var latest_release_url: String = "https://github.com/turulomio/gdparchis/releases"
var has_newer_version: bool = false
var rotation_speed: float = 1.2


## Scene entry point initializing 3D red dice, version label text, update checker, and window resize listener.
func _ready() -> void:	
	# 1. Apply diamond tilt rotation (35.264° pitch, 45° yaw) and freeze physics for background 3D dice
	var diamond_tilt = Vector3(deg_to_rad(35.264), deg_to_rad(45.0), 0.0)
	if Dice1Pivot and Dice1Pivot.has_node("Dice"):
		var dice1 = Dice1Pivot.get_node("Dice")
		if dice1 is RigidBody3D:
			dice1.freeze = true
			dice1.gravity_scale = 0.0
			dice1.linear_velocity = Vector3.ZERO
			dice1.angular_velocity = Vector3.ZERO
		dice1.rotation = diamond_tilt
		if dice1.has_method("apply_soft_tint"):
			dice1.apply_soft_tint(Color(0.95, 0.15, 0.15))
			
	if Dice2Pivot and Dice2Pivot.has_node("Dice"):
		var dice2 = Dice2Pivot.get_node("Dice")
		if dice2 is RigidBody3D:
			dice2.freeze = true
			dice2.gravity_scale = 0.0
			dice2.linear_velocity = Vector3.ZERO
			dice2.angular_velocity = Vector3.ZERO
		dice2.rotation = diamond_tilt
		if dice2.has_method("apply_soft_tint"):
			dice2.apply_soft_tint(Color(0.95, 0.15, 0.15))

	# 2. Populate translated UI text fields and scale Title font size by 3x
	var title_lbl = find_child("Title", true, false)
	if title_lbl:
		title_lbl.add_theme_font_size_override("font_size", 135)

	var ver_label = find_child("Version", true, false)
	if ver_label:
		ver_label.text = tr(" Version: {0}").format([Globals.VERSION]) + " - "

	var check_btn = find_child("CheckUpdatesButton", true, false)
	if check_btn:
		check_btn.tooltip_text = tr("Check for updates")
		
	var file_dlg = find_child("FileDialog", true, false)
	if file_dlg:
		file_dlg.title = tr("Load game")
		file_dlg.ok_button_text = tr("Load game")
		
	var p3_btn = find_child("Players3", true, false)
	if p3_btn:
		p3_btn.text = tr("3 players board")

	var p4_btn = find_child("Players4", true, false)
	if p4_btn:
		p4_btn.text = tr("4 players board")

	var p6_btn = find_child("Players6", true, false)
	if p6_btn:
		p6_btn.text = tr("6 players board")
		if not p6_btn.pressed.is_connected(_on_Players6_pressed):
			p6_btn.pressed.connect(_on_Players6_pressed)

	var p8_btn = find_child("Players8", true, false)
	if p8_btn:
		p8_btn.text = tr("8 players board")
		if not p8_btn.pressed.is_connected(_on_Players8_pressed):
			p8_btn.pressed.connect(_on_Players8_pressed)

	var load_btn = find_child("Load", true, false)
	if load_btn:
		load_btn.text = tr("Load game")

	var hist_btn = find_child("History", true, false)
	if hist_btn:
		hist_btn.text = tr("Match history")

	var ctrl_btn = find_child("Controls", true, false)
	if ctrl_btn:
		ctrl_btn.text = tr("Controls & Shortcuts")

	var opt_btn = find_child("Options", true, false)
	if opt_btn:
		opt_btn.text = tr("Settings")

	var credits_btn = find_child("Credits", true, false)
	if credits_btn:
		credits_btn.text = tr("Credits")

	var exit_btn = find_child("Exit", true, false)
	if exit_btn:
		exit_btn.text = tr("Exit")

	# Developer Calibration Mode check
	if is_calibration_requested():
		setup_calibration_developer_buttons()

	# 3. Connect window resize listener
	if not get_tree().get_root().size_changed.is_connected(resize):
		get_tree().get_root().size_changed.connect(resize) 
	self.resize()
	self.check_for_updates()


## Checks whether --calibration flag was passed on CLI invocation.
func is_calibration_requested() -> bool:
	var user_args = OS.get_cmdline_user_args()
	for arg in user_args:
		if arg == "--calibration" or arg == "-c":
			return true
	var args = OS.get_cmdline_args()
	for arg in args:
		if arg == "--calibration" or arg == "-c":
			return true
	return false


## Sets up developer calibration buttons in Main menu when --calibration is active.
func setup_calibration_developer_buttons() -> void:
	var vbox = find_child("VBoxContainer", true, false)
	if not vbox: return
	
	var exit_btn = find_child("Exit", true, false)
	
	# Developer Calibration Section Label removed per request
	
	# Board 3 Calibration Button
	var calib3_btn = Button.new()
	calib3_btn.name = "Calibration3"
	calib3_btn.text = "Calibración Tablero 3"
	calib3_btn.pressed.connect(func(): _play_click(); get_tree().change_scene_to_file.call_deferred("res://scenes/Board3Calibration.tscn"))
	vbox.add_child(calib3_btn)
	if exit_btn: vbox.move_child(calib3_btn, exit_btn.get_index())

	# Board 4 Calibration Button
	var calib4_btn = Button.new()
	calib4_btn.name = "Calibration4"
	calib4_btn.text = "Calibración Tablero 4"
	calib4_btn.pressed.connect(func(): _play_click(); get_tree().change_scene_to_file.call_deferred("res://scenes/Board4Calibration.tscn"))
	vbox.add_child(calib4_btn)
	if exit_btn: vbox.move_child(calib4_btn, exit_btn.get_index())

	# Board 6 Calibration Button
	var calib6_btn = Button.new()
	calib6_btn.name = "Calibration6"
	calib6_btn.text = "Calibración Tablero 6"
	calib6_btn.pressed.connect(func(): _play_click(); get_tree().change_scene_to_file.call_deferred("res://scenes/Board6Calibration.tscn"))
	vbox.add_child(calib6_btn)
	if exit_btn: vbox.move_child(calib6_btn, exit_btn.get_index())

	# Board 8 Calibration Button
	var calib8_btn = Button.new()
	calib8_btn.name = "Calibration8"
	calib8_btn.text = "Calibración Tablero 8"
	calib8_btn.pressed.connect(func(): _play_click(); get_tree().change_scene_to_file.call_deferred("res://scenes/Board8Calibration.tscn"))
	vbox.add_child(calib8_btn)
	if exit_btn: vbox.move_child(calib8_btn, exit_btn.get_index())


## Frame process loop spinning both background 3D red dice continuously around their vertical Y-axis like diamonds.
## @param delta Frame delta time in seconds.
func _process(delta: float) -> void:
	if Dice1Pivot:
		Dice1Pivot.rotate_y(delta * rotation_speed)
	if Dice2Pivot:
		Dice2Pivot.rotate_y(-delta * rotation_speed)


## Initializes HTTPRequest node and sends asynchronous API query to GitHub releases endpoint if not checked recently.
## @param force When true, bypasses the 24-hour cache and forces an immediate network check.
func check_for_updates(force: bool = false) -> void:
	var status_label = find_child("UpdateStatus", true, false)
	if not status_label:
		return

	# 1. Check if an update check was already performed within the last 24 hours (unless forced manually)
	if not force and not Globals.should_check_for_updates():
		# Restore cached update state instantly without network overhead or UI delays
		var cached_tag = str(Globals.settings.get("latest_version", ""))
		var cached_url = str(Globals.settings.get("latest_release_url", "https://github.com/turulomio/gdparchis/releases"))
		self.latest_release_url = cached_url
		
		if cached_tag != "" and Globals.is_newer_version(cached_tag, Globals.VERSION):
			self.has_newer_version = true
			status_label.text = tr("New version available: {0}!").format([cached_tag])
			status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.0))
			status_label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		else:
			self.has_newer_version = false
			status_label.text = tr("Up to date")
			status_label.add_theme_color_override("font_color", Color(0.4, 0.9, 0.4))
			status_label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		return

	# 2. Disable manual check button while request is in flight and clean up any previous HTTPRequest
	var check_btn = find_child("CheckUpdatesButton", true, false)
	if check_btn:
		check_btn.disabled = true

	if http_request != null and is_instance_valid(http_request):
		http_request.cancel_request()
		http_request.queue_free()

	# 3. Display progress status and dispatch asynchronous HTTP release query
	status_label.text = tr("Checking for updates...")
	status_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
	
	http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.request_completed.connect(_on_update_request_completed)
	
	var url = "https://api.github.com/repos/turulomio/gdparchis/releases/latest"
	var headers = PackedStringArray([
		"User-Agent: gdParchis-App",
		"Accept: application/vnd.github.v3+json"
	])
	var err = http_request.request(url, headers)
	if err != OK:
		status_label.text = tr("Could not check for updates")
		status_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		if check_btn:
			check_btn.disabled = false


## Callback processing HTTP response from GitHub releases API.
## @param result Result enum of HTTP request.
## @param response_code HTTP response status code (e.g. 200).
## @param _headers Array of response headers.
## @param body Byte array containing JSON response.
func _on_update_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	# Re-enable manual check button once request completes
	var check_btn = find_child("CheckUpdatesButton", true, false)
	if check_btn:
		check_btn.disabled = false

	var status_label = find_child("UpdateStatus", true, false)
	if not status_label:
		return
	
	# 1. Handle HTTP connection errors or non-200 status codes
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		status_label.text = tr("Could not check for updates")
		status_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		return
		
	# 2. Parse JSON response body payload
	var json_str = body.get_string_from_utf8()
	var json_data = JSON.parse_string(json_str)
	if json_data == null or not (json_data is Dictionary):
		status_label.text = tr("Could not check for updates")
		status_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		return
		
	# 3. Extract release tag version and URL
	var tag_name = str(json_data.get("tag_name", ""))
	var release_url = str(json_data.get("html_url", "https://github.com/turulomio/gdparchis/releases"))
	self.latest_release_url = release_url
	
	# 4. Compare release version against local version and format status label
	if Globals.is_newer_version(tag_name, Globals.VERSION):
		self.has_newer_version = true
		status_label.text = tr("New version available: {0}!").format([tag_name])
		status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.0))
		status_label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		self.has_newer_version = false
		status_label.text = tr("Up to date")
		status_label.add_theme_color_override("font_color", Color(0.4, 0.9, 0.4))
		status_label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		
	# 5. Persist timestamp and latest release metadata to user configuration settings
	if Globals.settings != null and Globals.settings is Dictionary:
		Globals.settings["last_internet_update"] = int(Time.get_unix_time_from_system())
		Globals.settings["latest_version"] = tag_name
		Globals.settings["latest_release_url"] = release_url
		Globals.save_settings()


## Returns the GitHub release URL corresponding to the currently installed game version.
## @return Release tag URL string for Globals.VERSION.
func _current_version_release_url() -> String:
	return "https://github.com/turulomio/gdparchis/releases/tag/" + Globals.VERSION


## GUI input callback handling clicks on the Version label, opening the current game version release page.
## @param _event InputEvent object.
func _on_Version_gui_input(_event: InputEvent) -> void:
	if _event.is_action_pressed("left_click"):
		_play_click()
		OS.shell_open(_current_version_release_url())


## GUI input callback handling clicks on center-bottom UpdateStatus label.
## Opens the newer release URL if an update is available, or the current game version release otherwise.
## @param _event InputEvent object.
func _on_UpdateStatus_gui_input(_event: InputEvent) -> void:
	if _event.is_action_pressed("left_click"):
		_play_click()
		if self.has_newer_version:
			OS.shell_open(self.latest_release_url)
		else:
			OS.shell_open(_current_version_release_url())


## Button handler manually triggering an immediate GitHub release check bypassing the 24-hour cache.
func _on_CheckUpdatesButton_pressed() -> void:
	_play_click()
	self.check_for_updates(true)


## Scene exit cleanup callback disconnecting root window resize signal.
func _exit_tree() -> void:
	if get_tree() and get_tree().get_root() and get_tree().get_root().size_changed.is_connected(resize):
		get_tree().get_root().size_changed.disconnect(resize)


## Button handler navigating to Board3Calibration.tscn scene.
func _on_Calibration3_pressed():
	_play_click()
	get_tree().change_scene_to_file.call_deferred("res://scenes/Board3Calibration.tscn")


## Button handler quitting the game application.
func _on_Exit_pressed():
	_play_click()
	get_tree().quit()


## Button handler displaying the load game FileDialog.
func _on_Load_pressed():
	_play_click()
	var file_dlg = find_child("FileDialog", true, false)
	if file_dlg:
		file_dlg.current_dir = "user://saves/"
		self.resize()
		file_dlg.popup_centered()


## Button handler starting a new 3-player game.
func _on_Players3_pressed():
	_play_click()
	Globals.game_data = Globals.new_game(3)
	get_tree().change_scene_to_file.call_deferred("res://scenes/PlayersSelection.tscn")


## Button handler starting a new 4-player game.
func _on_Players4_pressed():
	_play_click()
	Globals.game_data = Globals.new_game(4)
	get_tree().change_scene_to_file.call_deferred("res://scenes/PlayersSelection.tscn")


## Button handler starting a new 6-player game.
func _on_Players6_pressed():
	_play_click()
	Globals.game_data = Globals.new_game(6)
	get_tree().change_scene_to_file.call_deferred("res://scenes/PlayersSelection.tscn")


## Button handler starting a new 8-player game.
func _on_Players8_pressed():
	_play_click()
	Globals.game_data = Globals.new_game(8)
	get_tree().change_scene_to_file.call_deferred("res://scenes/PlayersSelection.tscn")


## Callback when a saved game file is selected in FileDialog.
## @param path Absolute file path to .save file.
func _on_FileDialog_file_selected(path):
	var data = Globals.load_game(path)
	Globals.game_data = data
	match int(data.get("max_players", 4)):
		3:
			get_tree().change_scene_to_file.call_deferred("res://scenes/Game3.tscn")
		6:
			get_tree().change_scene_to_file.call_deferred("res://scenes/Game6.tscn")
		8:
			get_tree().change_scene_to_file.call_deferred("res://scenes/Game8.tscn")
		_:
			get_tree().change_scene_to_file.call_deferred("res://scenes/Game4.tscn")


## Button handler navigating to GameHistory.tscn scene.
func _on_History_pressed():
	_play_click()
	get_tree().change_scene_to_file.call_deferred("res://scenes/GameHistory.tscn")


## Button handler navigating to Controls.tscn scene.
func _on_Controls_pressed():
	_play_click()
	get_tree().change_scene_to_file.call_deferred("res://scenes/Controls.tscn")


## Button handler navigating to Options.tscn scene.
func _on_Options_pressed():
	_play_click()
	get_tree().change_scene_to_file.call_deferred("res://scenes/Options.tscn")


## Button handler navigating to Credits.tscn scene.
func _on_Credits_pressed():
	_play_click()
	get_tree().change_scene_to_file.call_deferred("res://scenes/Credits.tscn")


## Input event callback handling global exit key press.
## @param _event InputEvent object.
func _input(_event):
	if _event.is_action_pressed("exit"):
		_play_click()
		get_viewport().set_input_as_handled()
		print("Exiting from gdParchis due to exit action")
		get_tree().quit()


## GUI input callback opening GitHub repository URL in web browser.
## @param _event InputEvent object.
func _on_Github_gui_input(_event):
	if _event.is_action_pressed("left_click"):
		OS.shell_open("https://github.com/turulomio/gdparchis/")


## Plays a subtle button press click sound effect via Globals so scene transitions do not cut it off.
## @return void
func _play_click() -> void:
	Globals.play_ui_click()


## Resizes UI container bounds, FileDialog, and repositions 3D background dice relative to UI widget.
func resize():
	var file_dlg = find_child("FileDialog", true, false)
	if file_dlg:
		var vp_size = get_viewport().get_visible_rect().size
		var target_w = max(400, int(vp_size.x * 0.85))
		var target_h = max(300, int(vp_size.y * 0.85))
		file_dlg.size = Vector2i(target_w, target_h)
		
	call_deferred("position_pivots_from_ui")


## Positions 3D dice pivots at a fixed screen margin relative to the central UI container bounds.
func position_pivots_from_ui():
	var camera = get_node_or_null("Camera3D")
	if not camera:
		return

	var vp_size = get_viewport().get_visible_rect().size
	var center_x = vp_size.x * 0.5
	var center_y = vp_size.y * 0.5
	var cam_z = camera.global_transform.origin.z

	var half_menu = 250.0
	var vbox = find_child("VBoxContainer", true, false)
	if vbox:
		vbox.force_update_transform()
		if vbox.size.x > 50.0:
			half_menu = vbox.size.x * 0.5

	var margin = max(160.0, vp_size.x * 0.08)
	var left_screen = Vector2(center_x - half_menu - margin, center_y)
	var right_screen = Vector2(center_x + half_menu + margin, center_y)

	var left_3d = camera.project_position(left_screen, cam_z)
	var right_3d = camera.project_position(right_screen, cam_z)

	if Dice1Pivot:
		Dice1Pivot.global_transform.origin = left_3d
		if Dice1Pivot.has_node("Dice"):
			var dice1 = Dice1Pivot.get_node("Dice")
			dice1.global_transform.origin = left_3d
			if dice1 is RigidBody3D:
				dice1.freeze = true
				dice1.gravity_scale = 0.0
				dice1.linear_velocity = Vector3.ZERO
				dice1.angular_velocity = Vector3.ZERO

	if Dice2Pivot:
		Dice2Pivot.global_transform.origin = right_3d
		if Dice2Pivot.has_node("Dice"):
			var dice2 = Dice2Pivot.get_node("Dice")
			dice2.global_transform.origin = right_3d
			if dice2 is RigidBody3D:
				dice2.freeze = true
				dice2.gravity_scale = 0.0
				dice2.linear_velocity = Vector3.ZERO
				dice2.angular_velocity = Vector3.ZERO
