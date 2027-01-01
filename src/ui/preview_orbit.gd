extends SubViewportContainer

## One pointer owns the turntable until release. Hidden previews have neither
## a draw pass nor a live drag; their model and chosen angle stay mounted.
signal turned(parallax: float)

var _viewport: SubViewport
var _stage: Node3D
var _turntable: Node3D
var _cam: Camera3D
var _touch_id := -1
var _last_x := 0.0
var _auto_spin := true
var _home := 0.0
var _clock := 0.0
var _reveal: Tween

func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	focus_mode = Control.FOCUS_ALL
	accessibility_name = "拖动旋转"
	_viewport = SubViewport.new()
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(_viewport)
	_stage = Node3D.new()
	_viewport.add_child(_stage)
	var env := WorldEnvironment.new()
	env.environment = EBMaterialsLib.build_dark_citadel_environment()
	env.environment.fog_enabled = false
	env.environment.ambient_light_energy = 0.62
	env.environment.tonemap_exposure = 1.0
	_stage.add_child(env)
	_turntable = Node3D.new()
	_stage.add_child(_turntable)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_stage.add_child(_cam)
	visibility_changed.connect(_sync_activity)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_sync_activity()

func light_portrait(centre: Vector3, unit: float) -> void:
	# Cool skylight on the blade, a warm edge on the opposite shoulder.
	# The two reflectors are fixed in the room, not parented to the model.
	var key := DirectionalLight3D.new()
	key.light_color = Color("#e6efff")
	key.light_energy = 1.75
	key.rotation_degrees = Vector3(-42, -38, 0)
	_stage.add_child(key)
	var bounce := OmniLight3D.new()
	bounce.position = centre + Vector3(-0.86, 0.3, 1.85) * unit
	bounce.omni_range = 4.0 * unit
	bounce.light_color = Color("#ffdfa9")
	bounce.light_energy = 1.25 * unit * unit
	_stage.add_child(bounce)
	for side in [-1, 1]:
		var rim := OmniLight3D.new()
		rim.position = centre + Vector3(1.5 * side, 0.92, -0.93) * unit
		rim.omni_range = 5.0 * unit
		rim.light_color = Color("#9bdcff") if side < 0 else Color("#ffba70")
		rim.light_energy = (6.5 if side < 0 else 4.2) * unit * unit
		_stage.add_child(rim)

func _draw() -> void:
	if has_focus() and get_viewport().gui_get_focus_owner() == self:
		draw_line(Vector2(0, size.y - 2), Vector2(size.x, size.y - 2), Color("#edce91"), 2.0)

func _sync_activity() -> void:
	_touch_id = -1
	set_process(is_visible_in_tree())
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	if is_visible_in_tree():
		turned.emit(sin(_turntable.rotation.y - _home))
	else:
		_finish_reveal()

func _finish_reveal() -> void:
	if _reveal:
		_reveal.kill()
	self_modulate = Color.WHITE

func reveal_model() -> void:
	_finish_reveal()
	if is_visible_in_tree():
		# Fade the rendered surface only. Pointer coordinates, bounds and
		# the pose clock of the live actor must not change during a swap.
		_reveal = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_reveal.tween_property(self, "self_modulate", Color.WHITE, 0.19).from(Color(1.13, 1.09, 1.0, 0.42))

func reset_view(angle: float) -> void:
	_home = angle
	_clock = 0.0
	_auto_spin = true
	_touch_id = -1
	_turntable.rotation.y = angle
	turned.emit(0.0)
	reveal_model()

func _process(delta: float) -> void:
	if _auto_spin:
		# Keep the front of a shield and the silhouette of a blade readable.
		_clock += delta
		_turntable.rotation.y = _home + 0.27 * sin(_clock * 0.65)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT, KEY_RIGHT]:
		_auto_spin = false
		_turntable.rotation.y += PI / 12.0 * (-1.0 if event.keycode == KEY_LEFT else 1.0)
		turned.emit(sin(_turntable.rotation.y - _home))
		accept_event()
		return
	var touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	if not touch and not (event is InputEventMouseMotion or
			(event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)):
		return
	var id: int = event.index if touch else -2
	if event is InputEventScreenDrag or event is InputEventMouseMotion:
		if _touch_id != id:
			return
		_turntable.rotation.y += (event.position.x - _last_x) * TAU / maxf(size.x, 1.0)
		turned.emit(sin(_turntable.rotation.y - _home))
		_last_x = event.position.x
	elif event.is_pressed() and _touch_id == -1:
		_touch_id = id
		_last_x = event.position.x
		_auto_spin = false
	elif not event.is_pressed() and id == _touch_id:
		_touch_id = -1
	accept_event()
