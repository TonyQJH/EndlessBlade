extends ScrollContainer

## The game disables mouse emulation for simultaneous guard/swipe input.
## Capture a finger before the row's Button does, and commit its tap only
## on release. Mouse wheels, keyboard focus and the native scrollbar remain
## handled by ScrollContainer.
const DEAD_ZONE := 16.0
var _finger := -1
var _origin := Vector2.ZERO
var _start_scroll := 0.0
var _swiping := false
var _velocity := 0.0
var _row: Button

func _ready() -> void:
	visibility_changed.connect(cancel_scroll)
	cancel_scroll()

func cancel_scroll() -> void:
	_finger = -1
	_row = null
	_swiping = false
	_velocity = 0.0
	set_process(false)
	set_process_input(is_visible_in_tree())

func _button_at(_position: Vector2) -> Button:
	return null

func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag) or not is_visible_in_tree():
		return
	var local: Vector2 = get_global_transform().affine_inverse() * event.position
	var inside := Rect2(Vector2.ZERO, size).has_point(local)
	if event is InputEventScreenTouch and event.pressed:
		var scroll_bar := get_v_scroll_bar()
		if not inside or (scroll_bar.is_visible_in_tree() and scroll_bar.get_global_rect().has_point(event.position)):
			return
		get_viewport().set_input_as_handled()
		if _finger != -1:
			return
		cancel_scroll()
		_finger = event.index
		_origin = local
		_start_scroll = scroll_vertical
		_row = _button_at(event.position)
		return
	if event.index != _finger:
		return
	get_viewport().set_input_as_handled()
	var delta := _origin - local
	_swiping = _swiping or delta.length() > DEAD_ZONE
	if _swiping:
		scroll_vertical = roundi(_start_scroll + delta.y)
	if event is InputEventScreenDrag:
		_velocity = clampf(-event.velocity.y / get_global_transform().y.length(), -2900.0, 2900.0)
		return
	var tap := inside and not _swiping and not event.is_canceled() and is_instance_valid(_row)
	var selected := _row
	_row = null
	_finger = -1
	if tap and selected.is_visible_in_tree() and not selected.disabled and selected.get_global_rect().has_point(event.position):
		selected.pressed.emit()
	elif _swiping and not event.is_canceled() and absf(_velocity) > 150.0:
		set_process(true)

func _process(dt: float) -> void:
	var previous := scroll_vertical
	scroll_vertical += roundi(dt * _velocity)
	_velocity *= exp(-7.0 * dt)
	if previous == scroll_vertical or absf(_velocity) < 25.0:
		set_process(false)
