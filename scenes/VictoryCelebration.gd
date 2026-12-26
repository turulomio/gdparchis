@tool
extends CanvasLayer
class_name VictoryCelebration

## Emitted when the victory celebration animation finishes or is dismissed by the user.
signal celebration_finished

## Total duration (in seconds) the celebration stays on screen before automatically finishing.
@export var celebration_duration: float = 4.5

## Minimum time (in seconds) before the user can click or press a key to skip the celebration.
@export var allow_skip_after: float = 1.2

@onready var _backdrop: ColorRect = $Backdrop
@onready var _victory_panel: PanelContainer = $CenterContainer/VictoryPanel
@onready var _winner_label: Label = $CenterContainer/VictoryPanel/VBoxContainer/WinnerLabel
@onready var _win_sound: AudioStreamPlayer = $WinSound
@onready var _streamers_long: CPUParticles2D = $ParticlesRoot/StreamersLong
@onready var _streamers_curled: CPUParticles2D = $ParticlesRoot/StreamersCurled
@onready var _confetti_squares: CPUParticles2D = $ParticlesRoot/ConfettiSquares
@onready var _side_cannon_left: CPUParticles2D = $ParticlesRoot/SideCannonLeft
@onready var _side_cannon_right: CPUParticles2D = $ParticlesRoot/SideCannonRight

var _elapsed: float = 0.0
var _is_running: bool = false
var _is_finishing: bool = false
var _standalone_preview: bool = true


## Initializes viewport-responsive particle layout and triggers preview behavior when run standalone.
## @return void
func _ready() -> void:
	# Adapt emitter positions and widths to the current viewport size
	_update_emitter_layout()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_update_emitter_layout):
		get_viewport().size_changed.connect(_update_emitter_layout)

	# Keep static preview active in the Godot 2D editor without running gameplay timers or audio
	if Engine.is_editor_hint():
		return

	# If launched directly with F6 (Run Current Scene), play visual pop-in and sound for preview
	call_deferred("_check_standalone_preview")


## Checks if the scene was launched standalone (F6 in Godot Editor) and starts preview animations.
## @return void
func _check_standalone_preview() -> void:
	if _standalone_preview and not _is_running:
		# Play banner pop-in and fanfare while keeping streamers looping indefinitely for inspection
		_animate_panel_pop_in()
		if _win_sound != null:
			_win_sound.play()


## Updates elapsed celebration timer and triggers completion when duration expires.
## @param delta Frame time delta in seconds.
## @return void
func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not _is_running or _is_finishing:
		return

	# Advance celebration timer and auto-finish once celebration_duration elapses
	_elapsed += delta
	if _elapsed >= celebration_duration:
		_finish_celebration()


## Handles mouse click, touch, or keyboard input to optionally skip the celebration after the grace period.
## @param event Incoming input event.
## @return void
func _input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not _is_running or _is_finishing:
		return

	# Allow dismissing the celebration after allow_skip_after seconds
	if _elapsed < allow_skip_after:
		return

	var should_skip: bool = false
	if event is InputEventMouseButton and event.pressed:
		should_skip = true
	elif event is InputEventScreenTouch and event.pressed:
		should_skip = true
	elif event is InputEventKey and event.pressed and not event.echo:
		should_skip = true

	if should_skip:
		get_viewport().set_input_as_handled()
		_finish_celebration()


## Starts the full victory celebration sequence for a winning player.
## Configures the winner banner text/color, plays the win fanfare, and begins the countdown.
## @param winner_name Display name of the winning player.
## @param winner_color Theme color of the winning player.
## @return void
func start_celebration(winner_name: String, winner_color: Color) -> void:
	# Mark as gameplay-driven celebration (not standalone editor preview)
	_standalone_preview = false
	_is_running = true
	_is_finishing = false
	_elapsed = 0.0

	# Update winner banner text and font color using localized format string
	if _winner_label != null:
		_winner_label.text = tr("Player {0} wins").format([winner_name])
		_winner_label.add_theme_color_override("font_color", winner_color)

	# Ensure all streamer and confetti emitters are actively emitting
	_set_all_emitters_emitting(true)

	# Play victory fanfare sound effect
	if _win_sound != null:
		_win_sound.play()

	# Play smooth entrance animation for the victory banner and backdrop
	_animate_panel_pop_in()


## Adapts particle emitter positions and emission rectangle widths to fit any viewport resolution.
## @return void
func _update_emitter_layout() -> void:
	if not is_inside_tree() or get_viewport() == null:
		return

	# Compute viewport dimensions (fallback to 1920x1080 in editor if viewport rect is empty)
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		vp_size = Vector2(1920.0, 1080.0)

	var half_w: float = vp_size.x * 0.5

	# Center top falling emitters across the full width of the screen
	if _streamers_long != null:
		_streamers_long.position = Vector2(half_w, -40.0)
		_streamers_long.emission_rect_extents = Vector2(half_w + 40.0, 20.0)

	if _streamers_curled != null:
		_streamers_curled.position = Vector2(half_w, -30.0)
		_streamers_curled.emission_rect_extents = Vector2(half_w + 40.0, 20.0)

	if _confetti_squares != null:
		_confetti_squares.position = Vector2(half_w, -20.0)
		_confetti_squares.emission_rect_extents = Vector2(half_w + 40.0, 20.0)

	# Position celebratory side cannons at the bottom-left and bottom-right corners
	if _side_cannon_left != null:
		_side_cannon_left.position = Vector2(40.0, vp_size.y - 40.0)

	if _side_cannon_right != null:
		_side_cannon_right.position = Vector2(vp_size.x - 40.0, vp_size.y - 40.0)


## Enables or disables emission on all streamer and confetti particle systems.
## @param active True to emit particles, false to stop spawning new particles.
## @return void
func _set_all_emitters_emitting(active: bool) -> void:
	for emitter in [_streamers_long, _streamers_curled, _confetti_squares, _side_cannon_left, _side_cannon_right]:
		if emitter != null:
			emitter.emitting = active


## Animates the victory banner with an elastic pop-in scale effect and smooth backdrop fade-in.
## @return void
func _animate_panel_pop_in() -> void:
	if _victory_panel != null:
		# Pivot from center so the panel scales symmetrically
		_victory_panel.pivot_offset = _victory_panel.size * 0.5
		_victory_panel.scale = Vector2(0.15, 0.15)
		_victory_panel.modulate.a = 0.0

		var panel_tween: Tween = create_tween().set_parallel(true)
		panel_tween.tween_property(_victory_panel, "scale", Vector2.ONE, 0.45)\
			.set_trans(Tween.TRANS_BACK)\
			.set_ease(Tween.EASE_OUT)
		panel_tween.tween_property(_victory_panel, "modulate:a", 1.0, 0.25)\
			.set_trans(Tween.TRANS_QUAD)\
			.set_ease(Tween.EASE_OUT)

	if _backdrop != null:
		# Fade backdrop from transparent to its configured subtle dark tint
		var target_alpha: float = _backdrop.color.a
		_backdrop.color.a = 0.0
		var bg_tween: Tween = create_tween()
		bg_tween.tween_property(_backdrop, "color:a", target_alpha, 0.35)\
			.set_trans(Tween.TRANS_QUAD)\
			.set_ease(Tween.EASE_OUT)


## Smoothly fades out the celebration overlay and emits the celebration_finished signal.
## @return void
func _finish_celebration() -> void:
	if _is_finishing:
		return
	_is_finishing = true
	_is_running = false

	# Stop spawning new particles while fading out the banner
	_set_all_emitters_emitting(false)

	var fade_tween: Tween = create_tween().set_parallel(true)
	if _victory_panel != null:
		fade_tween.tween_property(_victory_panel, "modulate:a", 0.0, 0.4)
	if _backdrop != null:
		fade_tween.tween_property(_backdrop, "color:a", 0.0, 0.4)

	await fade_tween.finished
	emit_signal("celebration_finished")
