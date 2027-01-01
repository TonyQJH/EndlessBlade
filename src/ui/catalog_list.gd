extends "res://src/ui/touch_scroll.gd"

## Roster and inventory share finger capture, keyboard focus and reveal.
var column: Container
var buttons: Dictionary[String, Button] = {}
var selected_id := ""

func _init(grid := false) -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	follow_focus = true
	column = GridContainer.new() if grid else VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	if grid:
		column.add_theme_constant_override("v_separation", 10)
		column.add_theme_constant_override("h_separation", 10)
	else:
		column.add_theme_constant_override("separation", 4)
	add_child(column)

func _button_at(point: Vector2) -> Button:
	for button in buttons.values():
		if button.visible and button.get_global_rect().has_point(point):
			return button
	return null

func select_item(id: String, reveal: bool) -> void:
	if buttons.has(selected_id):
		buttons[selected_id].set_pressed_no_signal(false)
	selected_id = id
	if not buttons.has(id):
		return
	buttons[id].set_pressed_no_signal(true)
	if reveal:
		await get_tree().process_frame
		if is_visible_in_tree() and selected_id == id and buttons.has(id):
			var item := buttons[id]
			if item.position.y < scroll_vertical or item.position.y + item.size.y > scroll_vertical + size.y:
				var pitch := item.size.y + column.get_theme_constant("v_separation" if column is GridContainer else "separation")
				scroll_vertical = maxi(0, roundi(item.position.y - floorf(size.y * 0.5 / pitch) * pitch))
