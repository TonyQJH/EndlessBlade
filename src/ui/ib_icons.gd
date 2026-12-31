class_name EBIbIconButton
extends Control

## Vector controls for duels and exploration.
## Crisp resolution-independent high-DPI canvas drawing for:
##  - Curved metallic Left/Right Dodge Arrows
##  - Forged Heater Shield with embossed durability integer & cracked-shield fissure state
##  - Circular Super Attack Sword-Burst Medallion with radial charge arc
##  - Circular Magic Arcane-Rune Medallion with radial charge arc
##  - Minimal Top-Center Pause || Medallion
##  - Bottom-Right Scout "!" & Cutscene Fast-Forward ">>" Medallions
##  - Pulsing Concentric Target Reticles (Exploration / Stab / Clash)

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

signal icon_pressed
signal icon_down
signal icon_up
signal shield_pointer(event: InputEvent)

var kind: int = IconKind.DODGE_LEFT
var charge_ratio: float = 1.0 # 0..1 for Super/Magic/Clash progress
var counter_value: int = 10   # Shield durability number
var is_cracked: bool = false  # Shield HP == 0
var is_ready: bool = true     # Enables pulsing ready halo
var accent_color: Color = Color(0.45, 0.85, 1.0)
var _pressed: bool = false
var _pulse: float = 0.0
var _active_touch_id: int = -1

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visibility_changed.connect(cancel_press)

func cancel_press() -> void:
	_active_touch_id = -1
	_pressed = false

func is_held() -> bool:
	return _pressed and is_visible_in_tree()

func _has_point(point: Vector2) -> bool:
	if kind == IconKind.STAB_RETICLE:
		return point.distance_to(size * 0.5) <= minf(size.x, size.y) * 0.45
	return Rect2(Vector2.ZERO, size).has_point(point)

func set_shield_held(held: bool) -> void:
	_pressed = held

func _process(delta: float) -> void:
	_pulse += delta * 4.0
	if is_visible_in_tree():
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

	match kind:
		IconKind.DODGE_LEFT:
			_draw_dodge_arrow(c, r, -1.0)
		IconKind.DODGE_RIGHT:
			_draw_dodge_arrow(c, r, 1.0)
		IconKind.SHIELD:
			_draw_heater_shield(c, r)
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
	var bg_col := Color(0.06, 0.09, 0.14, 0.58 if not _pressed else 0.85)
	var rim_col := Color(0.56, 0.86, 1.0, 0.98) if _pressed else Color(0.68, 0.78, 0.90, 0.82)
	var fill_col := Color(0.32, 0.74, 0.98, 0.92) if _pressed else Color(0.45, 0.56, 0.70, 0.76)

	# Subtle dark circular backplate
	draw_circle(c, r * 0.96, bg_col)
	draw_arc(c, r * 0.96, 0.0, TAU, 40, rim_col * Color(1, 1, 1, 0.45), 2.5, true)

	# Outer curved metallic chevron arrow pointing dir_x (-1 left, +1 right)
	var tip := c + Vector2(dir_x * r * 0.68, 0.0)
	var top_wing := c + Vector2(-dir_x * r * 0.18, -r * 0.56)
	var top_in := c + Vector2(-dir_x * r * 0.02, -r * 0.22)
	var tail_top := c + Vector2(-dir_x * r * 0.58, -r * 0.18)
	var tail_mid := c + Vector2(-dir_x * r * 0.42, 0.0)
	var tail_bot := c + Vector2(-dir_x * r * 0.58, r * 0.18)
	var bot_in := c + Vector2(-dir_x * r * 0.02, r * 0.22)
	var bot_wing := c + Vector2(-dir_x * r * 0.18, r * 0.56)

	var pts := PackedVector2Array([tip, top_wing, top_in, tail_top, tail_mid, tail_bot, bot_in, bot_wing])
	draw_colored_polygon(pts, fill_col)
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, rim_col, 3.0, true)

	# Inner bright steel highlight chevron
	var hi := PackedVector2Array([
		c + Vector2(dir_x * r * 0.46, 0.0),
		c + Vector2(-dir_x * r * 0.08, -r * 0.32),
		c + Vector2(dir_x * r * 0.12, 0.0),
		c + Vector2(-dir_x * r * 0.08, r * 0.32),
	])
	draw_colored_polygon(hi, Color(0.88, 0.96, 1.0, 0.62 if not _pressed else 0.95))

func _draw_heater_shield(c: Vector2, r: float) -> void:
	var w := r * 0.88
	var h := r * 1.04
	var pts := PackedVector2Array([
		c + Vector2(-w * 0.92, -h * 0.78),
		c + Vector2(0.0, -h * 0.96),
		c + Vector2(w * 0.92, -h * 0.78),
		c + Vector2(w * 0.86, h * 0.05),
		c + Vector2(w * 0.48, h * 0.62),
		c + Vector2(0.0, h * 0.96),
		c + Vector2(-w * 0.48, h * 0.62),
		c + Vector2(-w * 0.86, h * 0.05),
	])
	var body_col: Color
	var rim_col: Color
	if is_cracked:
		body_col = Color(0.18, 0.10, 0.10, 0.78)
		rim_col = Color(0.75, 0.28, 0.24, 0.88)
	elif _pressed:
		body_col = Color(0.16, 0.34, 0.56, 0.94)
		rim_col = Color(0.62, 0.90, 1.0, 1.0)
	else:
		body_col = Color(0.11, 0.15, 0.22, 0.84)
		rim_col = Color(0.76, 0.82, 0.90, 0.92)

	# Drop glow when actively blocking
	if _pressed and not is_cracked:
		draw_circle(c, r * 1.05, Color(0.32, 0.76, 1.0, 0.20))

	draw_colored_polygon(pts, body_col)
	# Vertical metallic split highlight on left half
	var half_pts := PackedVector2Array([
		pts[0], pts[1], c + Vector2(0, h * 0.96), pts[6], pts[7]
	])
	draw_colored_polygon(half_pts, Color(1, 1, 1, 0.07))

	# Outer steel border + inner bevel border
	var loop := pts.duplicate()
	loop.append(pts[0])
	draw_polyline(loop, rim_col, 4.0, true)

	# Rivet dots around top edge
	for rx in [-0.62, 0.0, 0.62]:
		draw_circle(c + Vector2(w * rx, -h * (0.76 if rx == 0.0 else 0.64)), 2.5, rim_col)

	if is_cracked:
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
		var font := ThemeDB.fallback_font
		var num_str := str(counter_value)
		var fsize := int(r * 0.72)
		var tsize := font.get_string_size(num_str, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
		var pos := c + Vector2(-tsize.x * 0.5, tsize.y * 0.30)
		draw_string(font, pos + Vector2(1.5, 2.0), num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0, 0, 0, 0.75))
		draw_string(font, pos, num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.95, 0.98, 1.0, 0.98))

func _draw_skill_medallion(c: Vector2, r: float, is_super: bool, glow_wave: float) -> void:
	var full := charge_ratio >= 0.999
	var main_col := Color(0.28, 0.78, 1.0) if is_super else Color(0.45, 0.68, 1.0)
	if full:
		main_col = Color(0.45, 0.92, 1.0) if is_super else Color(0.68, 0.85, 1.0)
		draw_circle(c, r * (1.06 + glow_wave * 0.08), Color(main_col.r, main_col.g, main_col.b, 0.22 + glow_wave * 0.16))

	# Dark forged medallion core
	draw_circle(c, r * 0.92, Color(0.06, 0.08, 0.13, 0.88))
	draw_arc(c, r * 0.92, 0.0, TAU, 48, Color(0.32, 0.38, 0.48, 0.80), 3.0, true)

	# Radial liquid charge arc (-PI/2 clockwise)
	if charge_ratio > 0.01:
		var end_ang := -PI * 0.5 + TAU * clampf(charge_ratio, 0.0, 1.0)
		draw_arc(c, r * 0.82, -PI * 0.5, end_ang, 48, main_col, 5.5, true)
		if full:
			draw_arc(c, r * 0.94, 0.0, TAU, 48, Color(0.88, 0.97, 1.0, 0.65 + glow_wave * 0.35), 2.5, true)

	var sym_col := Color(0.95, 0.99, 1.0, 0.98) if full else Color(0.55, 0.65, 0.78, 0.60)
	if is_super:
		# Iconic IB1 Super Sword + Burst Crest!
		var blade := PackedVector2Array([
			c + Vector2(0, -r * 0.58),
			c + Vector2(r * 0.11, -r * 0.32),
			c + Vector2(r * 0.07, r * 0.22),
			c + Vector2(-r * 0.07, r * 0.22),
			c + Vector2(-r * 0.11, -r * 0.32),
		])
		draw_colored_polygon(blade, sym_col)
		# Crossguard & pommel
		draw_line(c + Vector2(-r * 0.32, r * 0.20), c + Vector2(r * 0.32, r * 0.20), sym_col, 4.0, true)
		draw_line(c + Vector2(0, r * 0.22), c + Vector2(0, r * 0.52), sym_col, 3.5, true)
		draw_circle(c + Vector2(0, r * 0.55), 3.8, sym_col)
		# Energy rays
		for ang in [-2.35, -0.78, 2.35, 0.78]:
			var p1 := c + Vector2(cos(ang), sin(ang)) * (r * 0.28)
			var p2 := c + Vector2(cos(ang), sin(ang)) * (r * 0.52)
			draw_line(p1, p2, main_col * Color(1, 1, 1, 0.85 if full else 0.4), 2.2, true)
	else:
		# Iconic IB1 Arcane Magic Ring / 8-Point Star Crest!
		draw_arc(c, r * 0.44, 0.0, TAU, 32, sym_col, 2.6, true)
		for i in range(4):
			var a := float(i) * PI * 0.25
			var v := Vector2(cos(a), sin(a)) * (r * 0.56)
			draw_line(c - v, c + v, sym_col * Color(1, 1, 1, 0.85), 2.2 if i % 2 == 0 else 1.5, true)
		draw_circle(c, r * 0.16, main_col if full else sym_col)
		draw_circle(c, r * 0.08, Color(1, 1, 1, 0.95 if full else 0.5))

func _draw_pause_medallion(c: Vector2, r: float) -> void:
	draw_circle(c, r * 0.92, Color(0.07, 0.08, 0.12, 0.82))
	draw_arc(c, r * 0.92, 0.0, TAU, 32, Color(0.75, 0.66, 0.46, 0.88), 2.4, true)
	var bar_h := r * 0.48
	var bar_w := r * 0.18
	var col := Color(0.95, 0.88, 0.72, 0.95)
	draw_rect(Rect2(c + Vector2(-bar_w * 1.45, -bar_h), Vector2(bar_w, bar_h * 2.0)), col, true)
	draw_rect(Rect2(c + Vector2(bar_w * 0.45, -bar_h), Vector2(bar_w, bar_h * 2.0)), col, true)

func _draw_round_badge(c: Vector2, r: float, glyph: String, col: Color, glow_wave: float) -> void:
	draw_circle(c, r * (1.02 + glow_wave * 0.05), Color(col.r, col.g, col.b, 0.18 + glow_wave * 0.12))
	draw_circle(c, r * 0.90, Color(0.08, 0.07, 0.10, 0.88))
	draw_arc(c, r * 0.90, 0.0, TAU, 36, col, 3.0, true)
	var font := ThemeDB.fallback_font
	var fsize := int(r * 0.96)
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
