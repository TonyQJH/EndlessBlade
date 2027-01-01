extends Control

## The same screen-space direction in the manual, move viewer and live
## counter history. A trail reports accepted swipes, never predicted input.
const NAMES := ["", "右", "右下", "下", "左下", "左", "左上", "上", "右上"]
var _directions: Array[int] = []
var _pitch: float
var _ink: Color
var outlined := false

func _init(steps: Array = [], pitch := 36.0, ink := Color("#f1cf92")) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_vertical = SIZE_SHRINK_CENTER
	_pitch = pitch
	_ink = ink
	set_steps(steps)

func set_steps(steps: Array, limit := 0) -> void:
	var count := mini(steps.size(), limit) if limit > 0 else steps.size()
	var start := steps.size() - count
	if count == _directions.size() and _matches(steps, start):
		return
	_directions.clear()
	var names := PackedStringArray()
	for i in range(start, steps.size()):
		_directions.append(steps[i])
		names.append(NAMES[steps[i]])
	accessibility_name = "、".join(names)
	custom_minimum_size = Vector2(count * _pitch, _pitch)
	if outlined:
		reset_size()
	queue_redraw()

func _matches(steps: Array, start: int) -> bool:
	for i in _directions.size():
		if _directions[i] != steps[start + i]:
			return false
	return true

func _draw() -> void:
	var length := _pitch * 0.37
	var width := maxf(2.2, _pitch * 0.078)
	for i in _directions.size():
		var c := Vector2(_pitch * (i + 0.5), size.y * 0.5)
		var axis := Vector2.from_angle(EBTypes.dir_to_angle(_directions[i]))
		var tip := c + axis * length
		var shoulder := tip - axis * length * 0.85
		var wing := axis.orthogonal() * length * 0.54
		if outlined:
			var shadow := Color("#04080ace")
			draw_line(c - axis * length, tip, shadow, width + 4.0, true)
			draw_polyline(PackedVector2Array([shoulder + wing, tip, shoulder - wing]), shadow, 5.0, true)
		draw_line(c - axis * length, tip - axis * length * 0.35, _ink, width, true)
		draw_colored_polygon(PackedVector2Array([
			tip, shoulder + wing, shoulder + axis * length * 0.20, shoulder - wing,
		]), _ink)
