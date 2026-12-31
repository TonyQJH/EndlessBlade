extends SubViewportContainer

## One pointer owns the turntable until release. Hidden previews have neither
## a draw pass nor a live drag; their model and chosen angle stay mounted.
var _viewport: SubViewport
var _stage: Node3D
var _turntable: Node3D
var _cam: Camera3D
var _touch_id := -1
var _last_x := 0.0
var _auto_spin := true
var _home := 0.0
var _clock := 0.0

func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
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
	_stage.add_child(env)
	_turntable = Node3D.new()
	_stage.add_child(_turntable)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_stage.add_child(_cam)
	visibility_changed.connect(_sync_activity)
	_sync_activity()

func _sync_activity() -> void:
	_touch_id = -1
	set_process(is_visible_in_tree())
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if is_visible_in_tree() else SubViewport.UPDATE_DISABLED

func reset_view(angle: float) -> void:
	_home = angle
	_clock = 0.0
	_auto_spin = true
	_touch_id = -1
	_turntable.rotation.y = angle

func _process(delta: float) -> void:
	if _auto_spin:
		# Keep the front of a shield and the silhouette of a blade readable.
		_clock += delta
		_turntable.rotation.y = _home + 0.27 * sin(_clock * 0.65)

func _gui_input(event: InputEvent) -> void:
	var touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	if not touch and not (event is InputEventMouseMotion or
			(event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)):
		return
	var id: int = event.index if touch else -2
	if event is InputEventScreenDrag or event is InputEventMouseMotion:
		if _touch_id != id:
			return
		_turntable.rotation.y += (event.position.x - _last_x) * TAU / maxf(size.x, 1.0)
		_last_x = event.position.x
	elif event.is_pressed() and _touch_id == -1:
		_touch_id = id
		_last_x = event.position.x
		_auto_spin = false
	elif not event.is_pressed() and id == _touch_id:
		_touch_id = -1
	accept_event()
