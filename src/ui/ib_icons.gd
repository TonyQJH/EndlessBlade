class_name EBIbIconButton
extends Control

## Fixed touch areas. The reliefs are static artwork; timing, charges,
## durability, press and contact feedback come from the live duel.

enum IconKind {
	DODGE_LEFT = 0,
	DODGE_RIGHT = 1,
	SHIELD = 2,
	SUPER = 3,
	MAGIC = 4,
	PAUSE = 5,
	SCOUT = 6,
	FAST_FORWARD = 7,
	STAB_RETICLE = 8,
	CLASH_RETICLE = 9,
	INTERACT_RING = 10,
}

const UI := preload("res://src/ui/citadel_style.gd")
const ACTIONS := ["向左闪避", "向右闪避", "格挡", "必杀", "画符", "暂停", "侦查", "按住快进", "突刺", "拼刀", "交互"]
enum Relief { WING, GUARD, SWORD, STAR, PAUSE, CREST }
static var _reliefs: Dictionary[int, AtlasTexture] = {}

static func relief(index: Relief) -> AtlasTexture:
	if not _reliefs.has(index):
		var image := AtlasTexture.new()
		image.atlas = load("res://assets/ui/battle-iron.svg")
		@warning_ignore("integer_division")
		image.region = Rect2((index % 3) * 320, (index / 3) * 320, 320, 320)
		image.filter_clip = true
		_reliefs[index] = image
	return _reliefs[index]

signal icon_pressed
signal icon_down
signal icon_up
signal shield_pointer(event: InputEvent)

var kind: int = IconKind.DODGE_LEFT
var charge_ratio: float = 1.0:
	set(value):
		if not is_equal_approx(value, charge_ratio):
			charge_ratio = value
			queue_redraw()
var counter_value: int = 10   # Shield durability number
var is_cracked: bool = false  # Shield HP == 0
var is_ready: bool = true     # Enables pulsing ready halo
var accent_color: Color = Color(0.45, 0.85, 1.0)
var _pressed: bool = false
var _pulse: float = 0.0
var _active_touch_id: int = -1
var _hover := false
var _contact := 0.0
var _capacity := 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	if accessibility_name.is_empty():
		accessibility_name = ACTIONS[kind]
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))
	visibility_changed.connect(cancel_press)

func _set_hover(enabled: bool) -> void:
	_hover = enabled
	queue_redraw()

func cancel_press() -> void:
	_active_touch_id = -1
	_pressed = false
	_hover = false
	_contact = 0.0
	queue_redraw()

func is_held() -> bool:
	return _pressed and is_visible_in_tree()

func _has_point(point: Vector2) -> bool:
	if kind == IconKind.STAB_RETICLE:
		return point.distance_to(size * 0.5) <= minf(size.x, size.y) * 0.45
	return Rect2(Vector2.ZERO, size).has_point(point)

func set_shield_held(held: bool) -> void:
	if _pressed != held:
		_pressed = held
		queue_redraw()

func set_guard(remaining: int, maximum: int, held: bool) -> void:
	if counter_value != remaining or _capacity != maximum:
		# Changing loadout is not an impact. Deflect only on real wear.
		if _capacity == maximum and remaining < counter_value:
			_contact = 1.0
		_capacity = maximum
		counter_value = remaining
		is_cracked = remaining <= 0
		accessibility_name = "盾已破" if is_cracked else "格挡，盾防 %d / %d" % [remaining, maximum]
		queue_redraw()
	set_shield_held(held and not is_cracked)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_pulse += delta * 4.0
	if _contact > 0.0:
		_contact = maxf(0.0, _contact - delta * 5.0)
		queue_redraw()
	elif kind in [IconKind.STAB_RETICLE, IconKind.CLASH_RETICLE, IconKind.INTERACT_RING, IconKind.SCOUT, IconKind.FAST_FORWARD] \
			or (kind in [IconKind.SUPER, IconKind.MAGIC] and is_ready):
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not can_process():
		return
	if kind == IconKind.SHIELD:
		# The router owns the whole gesture, including a drag outside the icon.
		shield_pointer.emit(event.xformed_by(get_global_transform_with_canvas()))
		accept_event()
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _active_touch_id == -1:
			_active_touch_id = st.index
			_pressed = true
			queue_redraw()
			icon_down.emit()
			icon_pressed.emit()
			accept_event()
		elif not st.pressed and st.index == _active_touch_id:
			cancel_press()
			icon_up.emit()
			accept_event()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and _active_touch_id == -1:
				_active_touch_id = -2
				_pressed = true
				queue_redraw()
				icon_down.emit()
				icon_pressed.emit()
				accept_event()
			elif not mb.pressed and _active_touch_id == -2:
				cancel_press()
				icon_up.emit()
				accept_event()

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.44
	var glow_wave := 0.5 + 0.5 * sin(_pulse)
	if kind != IconKind.STAB_RETICLE:
		r *= 0.93 if _pressed else (1.045 if _hover else 1.0)

	match kind:
		IconKind.DODGE_LEFT:
			_draw_dodge_arrow(c, r, -1.0)
		IconKind.DODGE_RIGHT:
			_draw_dodge_arrow(c, r, 1.0)
		IconKind.SHIELD:
			# Move the artwork, never the rect that owns a shield-to-swipe.
			_draw_heater_shield(c + Vector2.DOWN * 8.0 * _contact, r * (1.0 - 0.085 * _contact))
		IconKind.SUPER:
			_draw_skill_medallion(c, r, true, glow_wave)
		IconKind.MAGIC:
			_draw_skill_medallion(c, r, false, glow_wave)
		IconKind.PAUSE:
			_draw_pause_medallion(c, r)
		IconKind.SCOUT:
			_draw_round_badge(c, r, "!", Color(0.98, 0.78, 0.34), glow_wave)
		IconKind.FAST_FORWARD:
			_draw_fast_forward(c, r, glow_wave)
		IconKind.STAB_RETICLE:
			_draw_stab_reticle(c, r, glow_wave)
		IconKind.CLASH_RETICLE:
			_draw_clash_reticle(c, r, glow_wave)
		IconKind.INTERACT_RING:
			_draw_interact_ring(c, r, glow_wave)

func _draw_dodge_arrow(c: Vector2, r: float, dir_x: float) -> void:
	var ink := Color.WHITE if _hover else Color(1, 1, 1, 0.88)
	if _pressed:
		ink = Color(0.68, 1.12, 1.48)
		c.x += dir_x * r * 0.13
	draw_set_transform(c, 0.0, Vector2(-dir_x, 1.0))
	draw_texture_rect(relief(Relief.WING), Rect2(-r, -r, 2 * r, 2 * r), false, ink)
	draw_set_transform(Vector2.ZERO)

func _draw_heater_shield(c: Vector2, r: float) -> void:
	var ink := Color(1.08, 1.08, 1.08) if _hover else Color.WHITE
	if is_cracked:
		ink = Color(1.0, 0.36, 0.29, 0.92)
	elif _pressed:
		ink = Color(0.66, 1.25, 1.78)
		for i in 4:
			draw_circle(c, r * (1.06 - 0.1 * i), Color(0.32, 0.76, 1.0, 0.08), true, -1, true)
	ink = ink.lerp(Color(2.5, 2.8, 3.1), _contact)
	draw_texture_rect(relief(Relief.GUARD), Rect2(c - Vector2.ONE * r, Vector2.ONE * r * 2), false, ink)
	if is_cracked:
		var w := r * 0.88
		var h := r * 1.04
		# Cracks stay visible behind the counter at zero durability.
		var crack1 := PackedVector2Array([
			c + Vector2(-w * 0.45, -h * 0.58),
			c + Vector2(-w * 0.08, -h * 0.12),
			c + Vector2(-w * 0.24, h * 0.18),
			c + Vector2(w * 0.22, h * 0.58),
		])
		var crack2 := PackedVector2Array([
			c + Vector2(w * 0.42, -h * 0.45),
			c + Vector2(w * 0.05, -h * 0.06),
			c + Vector2(w * 0.36, h * 0.26),
		])
		draw_polyline(crack1, Color(1.0, 0.42, 0.32, 0.95), 3.2, true)
		draw_polyline(crack2, Color(1.0, 0.42, 0.32, 0.90), 2.5, true)
	else:
		# Bold embossed shield HP number centered on shield face
		var font := get_theme_font(&"font", UI.HEADING)
		var num_str := str(counter_value)
		var fsize := int(r * (0.45 if num_str.length() > 2 else 0.61))
		var tsize := font.get_string_size(num_str, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
		var pos := c + Vector2(-tsize.x * 0.5, (font.get_ascent(fsize) - font.get_descent(fsize)) * 0.5 - r * 0.05)
		draw_string(font, pos + Vector2(1.5, 2.0), num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0, 0, 0, 0.75))
		draw_string(font, pos, num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.95, 0.98, 1.0, 0.98))

func _draw_skill_medallion(c: Vector2, r: float, is_super: bool, glow_wave: float) -> void:
	var full := is_ready and charge_ratio >= 0.999
	var main_col := Color("#ffc875") if is_super else Color("#82edff")
	if full:
		for i in 4:
			draw_circle(c, r * (1.14 - 0.05 * i + glow_wave * 0.04), Color(main_col, 0.05 + glow_wave * 0.04), true, -1, true)
	var base := relief(Relief.SWORD if is_super else Relief.STAR)
	var tint := 1.15 if full or _hover else lerpf(0.5, 0.84, charge_ratio)
	draw_texture_rect(base, Rect2(c - Vector2.ONE * r, Vector2.ONE * r * 2), false, Color(tint, tint, tint))
	if charge_ratio > 0.01:
		var end_ang := -PI * 0.5 + TAU * clampf(charge_ratio, 0.0, 1.0)
		draw_arc(c, r * 0.81, -PI * 0.5, end_ang, 64, main_col, r * 0.117, true)
		draw_arc(c, r * 0.84, -PI * 0.5, end_ang, 64, Color.WHITE, 1.3, true)
		if not full:
			draw_circle(c + Vector2.from_angle(end_ang) * r * 0.81, 3.3, Color.WHITE, true, -1, true)

func _draw_pause_medallion(c: Vector2, r: float) -> void:
	draw_texture_rect(relief(Relief.PAUSE), Rect2(c - Vector2.ONE * r, Vector2.ONE * r * 2), false)

func _draw_round_badge(c: Vector2, r: float, glyph: String, col: Color, glow_wave: float) -> void:
	draw_circle(c, r * (1.02 + glow_wave * 0.05), Color(col.r, col.g, col.b, 0.18 + glow_wave * 0.12))
	draw_circle(c, r * 0.90, Color(0.08, 0.07, 0.10, 0.88))
	draw_arc(c, r * 0.90, 0.0, TAU, 36, col, 3.0, true)
	var font := get_theme_font(&"font", UI.HEADING)
	var fsize := int(r * 1.1)
	var ts := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
	draw_string(font, c + Vector2(-ts.x * 0.5, ts.y * 0.32), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)

func _draw_fast_forward(c: Vector2, r: float, glow_wave: float) -> void:
	draw_circle(c, r * 0.92, Color("#775628") if _pressed else Color(0.06, 0.08, 0.12, 0.82))
	var col := Color(0.95, 0.88, 0.68, 0.78 + glow_wave * 0.22)
	draw_arc(c, r * 0.92, 0.0, TAU, 36, col, 2.5, true)
	for ox in [-r * 0.22, r * 0.14]:
		var tri := PackedVector2Array([
			c + Vector2(ox - r * 0.16, -r * 0.34),
			c + Vector2(ox + r * 0.26, 0.0),
			c + Vector2(ox - r * 0.16, r * 0.34),
		])
		draw_colored_polygon(tri, col)

func _draw_stab_reticle(c: Vector2, r: float, glow_wave: float) -> void:
	# Keep the touch radius stationary. The inner ring contracts onto the
	# exposed joint, while the outer arc shows the actual remaining time.
	var radius := r * 0.95
	var width := maxf(2.5, r * 0.067)
	var inner := r * (0.34 + 0.32 * charge_ratio)
	draw_circle(c, radius, Color(0.01, 0.19, 0.34, 0.32))
	draw_arc(c, radius, 0.0, TAU, 56, Color("#052237"), width * 2.1, true)
	draw_arc(c, radius, -PI * 0.5, TAU * charge_ratio - PI * 0.5, 56, Color("#87ecff"), width, true)
	draw_arc(c, inner, 0.0, TAU, 48, Color(0.22, 0.71, 1.0, 0.36), width * 2.4, true)
	draw_arc(c, inner, 0.0, TAU, 48, Color.WHITE, width * 0.60, true)
	draw_circle(c, r * (0.16 + 0.09 * glow_wave), Color(0.1, 0.67, 1.0, 0.60))
	draw_circle(c, r * 0.10, Color.WHITE)
	for i in 4:
		var axis := Vector2.from_angle(PI * i * 0.5)
		draw_line(c + axis * (radius - width), c + axis * (radius + width), Color.WHITE, width, true)

func _draw_clash_reticle(c: Vector2, r: float, glow_wave: float) -> void:
	var pulse_r := r * (0.88 + glow_wave * 0.14)
	draw_circle(c, pulse_r, Color(1.0, 0.72, 0.22, 0.24))
	draw_arc(c, pulse_r, 0.0, TAU, 48, Color(1.0, 0.85, 0.38, 0.98), 4.0, true)
	# Tap progress ring
	if charge_ratio > 0.01:
		draw_arc(c, r * 0.72, -PI * 0.5, -PI * 0.5 + TAU * clampf(charge_ratio, 0.0, 1.0), 40, Color(1.0, 0.96, 0.72, 1.0), 6.0, true)
	# Crossed swords emblem
	draw_line(c + Vector2(-r * 0.36, -r * 0.36), c + Vector2(r * 0.36, r * 0.36), Color(1, 0.95, 0.82), 4.2, true)
	draw_line(c + Vector2(r * 0.36, -r * 0.36), c + Vector2(-r * 0.36, r * 0.36), Color(1, 0.95, 0.82), 4.2, true)

func _draw_interact_ring(c: Vector2, r: float, glow_wave: float) -> void:
	var pulse_r := r * (0.76 + glow_wave * 0.20)
	draw_circle(c, pulse_r, Color(accent_color.r, accent_color.g, accent_color.b, 0.16))
	draw_arc(c, pulse_r, 0.0, TAU, 40, Color(accent_color.r, accent_color.g, accent_color.b, 0.95), 3.4, true)
	draw_arc(c, r * 0.45, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.85), 2.2, true)
	draw_circle(c, r * 0.12, Color(1.0, 1.0, 1.0, 0.95))
