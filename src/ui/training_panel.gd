extends Control

## A single margin for the coach. The open centre is the live swipe surface,
## not a button; the three thumb controls keep the duel HUD's positions.
const UI := preload("res://src/ui/citadel_style.gd")
const Arena := preload("res://src/ui/training_arena.gd")
const Art := preload("res://src/ui/gear_art.gd")
const Glyph := preload("res://src/ui/effect_glyph.gd")
const Vital := preload("res://src/ui/vital_strip.gd")
const Feedback := preload("res://src/ui/duel_feedback.gd")
const Strokes := preload("res://src/ui/stroke_strip.gd")
const Icon := EBIbIconButton.IconKind
const WARDS := ["shd_frost_ward", "shd_ember_ward"]
enum Step { GUARD, FIRE, DODGE, PARRY, COUNTER, GEAR, PROOF }

const LESSONS := [
	["举盾格挡", "按住下方的盾牌，直到刀落。\n盾上的数字是剩余耐久。"],
	["烈焰穿盾", "再挡一刀，留意你的生命。\n木盾能挡刀锋，却挡不住火。"],
	["向右闪避", "红光会破盾，也不能招架。\n右箭头亮起时，点一下。"],
	["读招招架", "看他的横斩。等刀路亮起，\n沿线横划，反向也可以。"],
	["划刀反击", "末刀被拨开，他失了平衡。\n来回划三刀，不用抬手。"],
	["首次整备", "再接一刀烈焰。选一面盾，\n试试哪种抗性能护住你。"],
	["试盾", "按住盾牌，再接同一刀。\n盾挡刀锋，抗性挡元素。"],
]

var arena := Arena.new()
var feedback := Feedback.new()
var skip := UI.button("跳过教学" if OS.has_feature("mobile") else "跳过教学   Esc", Vector2(208, 78))
var shield := EBIbIconButton.new()
var left := EBIbIconButton.new()
var right := EBIbIconButton.new()
var choices: Dictionary[String, Button] = {}
var confirm := UI.button("试挡烈焰", Vector2(528, 84), UI.PRIMARY)
var _sky := ShaderMaterial.new()
var _hud := Control.new()
var _battle := Control.new()
var _note := Control.new()
var _gear := Control.new()
var _player := Vital.new(false)
var _enemy := Vital.new(true)
var _title: Label
var _hint: Label
var _status: Label
var _glyph := Glyph.new(Glyph.Kind.ELEMENT, EBTypes.Element.NONE, 32)
var _history := Strokes.new([], 46, UI.GOLD)
var _keys: Array[Label] = []
var _step := Step.GUARD
var _elapsed := 0.0
var _lit := false
var _fraction := 0.0
var _window := 0.0
var _settled := false

func _ready() -> void:
	theme = UI.theme()
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var sky := ColorRect.new()
	_sky.shader = preload("res://src/ui/armory_stage.gdshader")
	_sky.set_shader_parameter("landscape", load("res://assets/ui/overlook.webp"))
	sky.material = _sky
	sky.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(sky)
	sky.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(arena)
	feedback.z_index = 1
	add_child(feedback)
	_hud.z_index = 2
	for layer in [_hud, _battle, _note, _gear]:
		layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_hud)
	_hud.add_child(_battle)
	_hud.add_child(_note)
	_hud.add_child(skip)
	_battle.add_child(_player)
	_battle.add_child(_enemy)
	_enemy.caption.text = "城门守卫"
	_battle.draw.connect(_draw_cues)
	_note.draw.connect(_draw_progress)
	_label(_note, "刻碑人  ·  城门试剑", 26, UI.GOLD, Vector2.ZERO)
	_title = _label(_note, "", 64, UI.TEXT, Vector2(0, 52))
	_title.theme_type_variation = UI.HEADING
	_hint = _label(_note, "", 31, UI.TEXT, Vector2(0, 164))
	_hint.add_theme_constant_override("line_spacing", 9)
	_status = _label(_battle, "", 28, UI.ICE, Vector2.ZERO)
	_battle.add_child(_glyph)
	_battle.add_child(_history)
	_add_thumb(left, Icon.DODGE_LEFT, "左闪", "A")
	_add_thumb(shield, Icon.SHIELD, "举盾", "空格")
	_add_thumb(right, Icon.DODGE_RIGHT, "右闪", "D")
	_build_gear()
	resized.connect(_layout)
	_layout()

func _label(parent: Control, text: String, px: int, ink: Color, at: Vector2) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", ink)
	label.add_theme_color_override("font_shadow_color", Color("#02060add"))
	label.add_theme_constant_override("shadow_outline_size", 5)
	parent.add_child(label)
	return label

func _add_thumb(button: EBIbIconButton, kind: int, action: String, key: String) -> void:
	button.kind = kind
	button.size = Vector2.ONE * (172 if button == shield else 154)
	_battle.add_child(button)
	var text := action if OS.has_feature("mobile") else key + "   " + action
	var tip := _label(_battle, text, 24, UI.TEXT, Vector2.ZERO)
	tip.size = Vector2(200, 42)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_keys.append(tip)

func _build_gear() -> void:
	_note.add_child(_gear)
	_gear.position.y = 290
	for id: String in WARDS:
		var item := EBItemCatalog.get_item(id)
		var element: int = item.resistances[0]
		var ward := EBTypes.element_name_zh(element) + "抗性"
		var button := UI.button("", Vector2(528, 118), UI.ENTRY)
		button.position.y = choices.size() * 128
		button.accessibility_name = item.name_zh + "，" + ward
		button.add_theme_stylebox_override("normal", UI.rule(Color("#111e2aab"), UI.SEAM))
		var image := Art.thumbnail(id, 102)
		image.position = Vector2(10, 8)
		button.add_child(image)
		_label(button, item.name_zh, 30, UI.TEXT, Vector2(124, 18))
		_label(button, "盾防  %d" % item.shield, 24, UI.QUIET, Vector2(124, 65))
		var glyph := Glyph.new(Glyph.Kind.ELEMENT, element, 34)
		glyph.position = Vector2(350, 42)
		button.add_child(glyph)
		_label(button, ward, 24, Glyph.COLORS[element], Vector2(392, 41))
		choices[id] = button
		_gear.add_child(button)
	confirm.position.y = 282
	_gear.add_child(confirm)
	var loan := _label(_gear, "临时试装，离开教学时归还", 23, UI.QUIET, Vector2(0, 385))
	loan.size.x = 528
	loan.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _layout() -> void:
	if not size.x or not size.y:
		return
	var safe := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var pixels := Vector2(DisplayServer.window_get_size())
		var inset := Rect2(DisplayServer.get_display_safe_area()).intersection(Rect2(Vector2.ZERO, pixels))
		if inset.has_area():
			safe = Rect2(inset.position * size / pixels, inset.size * size / pixels)
	var unit := minf(safe.size.x / 1780.0, safe.size.y / 1080.0)
	_hud.position = safe.position
	_hud.scale = Vector2.ONE * unit
	_hud.size = safe.size / unit
	var w := _hud.size.x
	var h := _hud.size.y
	var fitting := _step == Step.GEAR
	var center := safe.position + safe.size * Vector2(0.672 if fitting else 0.625, 0.51)
	arena.size = Vector2(minf(w * 0.74, h * 1.46), minf(w * 0.60, h * 0.95)) * unit
	# Narrower lenses leave extra sky. Keep the guard's back foot on
	# the causeway instead of moving both actors up into the mist.
	center.y += (0.95 * safe.size.y - arena.size.y) * (0.18 if fitting else 0.35)
	arena.position = (center - arena.size * 0.5).round()
	_sky.set_shader_parameter("opening", Vector2(center.x / size.x, 0.62 if fitting else 0.736))
	_sky.set_shader_parameter("aspect", size.x / size.y)
	skip.position = Vector2(w - 272, 38)
	_battle.size = _hud.size
	var margin := 76.0 + 0.21 * maxf(0.0, w - 1920.0)
	_player.position = Vector2(margin - 2, 40)
	_enemy.position = Vector2(skip.position.x - 630, 40)
	_note.position = Vector2(margin, 0.5 * h - (356 if fitting else 192))
	_glyph.position = _note.position + Vector2(0, 316)
	_status.position = _glyph.position + Vector2(46, -5)
	_history.position = _note.position + Vector2(0, 366)
	for i in 3:
		var button: EBIbIconButton = [left, shield, right][i]
		var x: float = [124.0, w * 0.5, w - 124.0][i]
		button.position = Vector2(x, h - 136) - button.size * 0.5
		_keys[i].position = Vector2(x - 100, h - 53)
	_battle.queue_redraw()

func show_step(step: Step, shield_id: String) -> void:
	_step = step
	_settled = false
	_elapsed = 0.0
	_lit = false
	_title.text = LESSONS[step][0]
	_hint.text = LESSONS[step][1]
	_gear.visible = step == Step.GEAR
	_battle.visible = not _gear.visible
	_player.caption.text = "你   ·   " + EBItemCatalog.get_item(shield_id).name_zh
	_glyph.set_element(EBTypes.Element.FIRE if step in [Step.FIRE, Step.PROOF] else EBTypes.Element.NONE)
	_history.set_steps([])
	_history.visible = step == Step.COUNTER
	feedback.focus(0.85 if step == Step.COUNTER else 0.0)
	for button in [left, shield, right]:
		button.visible = step != Step.COUNTER
		button.self_modulate = Color.WHITE if button == _target() else Color("#ffffffb5")
	for tip in _keys:
		tip.visible = step != Step.COUNTER
	_note.queue_redraw()
	_layout()

func select_ward(id: String) -> void:
	for key in choices:
		choices[key].set_pressed_no_signal(key == id)
	confirm.disabled = not choices.has(id)

func vitals(battle: EBCombatEngine) -> void:
	_player.set_health(battle.player_hp, battle.player_max_hp, true)
	_enemy.set_health(battle.enemy_hp, battle.enemy_max_hp, true)
	shield.set_guard(battle.player_shield_hp, battle.player_shield_max, battle.is_blocking)

func hit(damage: int, force: float) -> void:
	feedback.hit(arena.chest(arena.foe), arena.chest(arena.hero), damage, force)
	# A tablet's taller viewport gives numbers a longer outward drift.
	var edge := _note.get_global_transform_with_canvas() * Vector2(520, 0)
	feedback._anchor.x = maxf(feedback._anchor.x, edge.x + absf(feedback._drift.x))

func message(text: String, ink: Color) -> void:
	if _status.text != text:
		_status.text = text
	if _status.get_theme_color("font_color") != ink:
		_status.add_theme_color_override("font_color", ink)

func result(text: String, passed: bool) -> void:
	_settled = true
	_lit = false
	_fraction = 1.0
	if _target():
		_target().self_modulate = Color.WHITE
	if passed and _step == Step.PROOF:
		_title.text = "试剑已成"
		_hint.text = "灰钟又响了。\n去城门找阿禾的下落吧。"
	var ink := Glyph.COLORS[EBTypes.Element.FIRE] if _step == Step.FIRE else UI.GAIN
	message(text, ink if passed else UI.LOSS)
	_battle.queue_redraw()

func _target() -> EBIbIconButton:
	if _step == Step.DODGE:
		return right
	return shield if _step in [Step.GUARD, Step.FIRE, Step.PROOF] else null

func cue(dt: float, fraction: float, window: float, lit: bool, strokes: Array) -> void:
	_elapsed += dt
	if _lit != lit and _target():
		_target().self_modulate = Color(1.35, 1.65, 1.9) if lit else Color.WHITE
	_lit = lit
	_fraction = fraction
	_window = window
	if _history.visible:
		_history.set_steps(strokes, 3)
	_battle.queue_redraw()

func _draw_progress() -> void:
	for i in Step.GEAR + 1:
		var x := 262.0 + 33.0 * i
		var ink := UI.GOLD if i <= _step else Color("#a3a49755")
		_note.draw_line(Vector2(x, 18), Vector2(x + 24, 18), ink, 4.0 if i == mini(_step, Step.GEAR) else 2.0)

func _draw_cues() -> void:
	var start := _note.position + Vector2(0, 289)
	var span := Vector2(446, 0)
	var end := start + span
	var ink := UI.GAIN if _settled else (UI.ICE if _lit else UI.GOLD)
	if _settled:
		ink = _status.get_theme_color("font_color")
	_battle.draw_line(start, end, Color("#8796a646"), 5)
	if _window > 0 and not _settled:
		_battle.draw_line(end - span * _window, end, Color(UI.ICE, 0.5), 8)
	var mark := start + span * _fraction
	_battle.draw_line(start, mark, ink, 3)
	_battle.draw_colored_polygon(PackedVector2Array([mark + Vector2.LEFT * 6, mark + Vector2.UP * 9,
		mark + Vector2.RIGHT * 6, mark + Vector2.DOWN * 9]), ink)
	if _settled or _step == Step.COUNTER:
		return
	var wave := 0.5 - 0.5 * cos(_elapsed * 6.0)
	if _step == Step.PARRY:
		if _lit:
			_draw_path(_hud.get_global_transform_with_canvas().affine_inverse() * arena.chest(arena.foe), wave)
		return
	var target := _target()
	if not target:
		return
	var center := target.get_rect().get_center()
	var radius := target.size.x * 0.5
	if _lit or target == shield:
		var strength := 1.0 if _lit else 0.52
		_battle.draw_circle(center, radius, Color(UI.ICE, strength * (0.10 + wave * 0.12)), true, -1, true)
		_battle.draw_arc(center, radius + 8.0 * wave, 0, TAU, 72, Color(UI.ICE, strength * (0.95 - wave * 0.35)), 3.2, true)

func _draw_path(center: Vector2, wave: float) -> void:
	# The real parry test is bidirectional. Never suggest a perpendicular
	# stroke or a tiny, mandatory target over the moving sword.
	for ink in [Color("#08121cd0"), UI.ICE]:
		var width := 9.0 if ink != UI.ICE else 4.0
		var span := Vector2.RIGHT * (142.0 + 12.0 * wave)
		_battle.draw_line(center - span, center + span, ink, width, true)
		for side: int in [-1, 1]:
			var tip := center + span * side
			var base := tip - Vector2.RIGHT * 25 * side
			_battle.draw_polyline(PackedVector2Array([base + Vector2.UP * 15, tip, base + Vector2.DOWN * 15]), ink, width, true)
