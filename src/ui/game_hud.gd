class_name EBGameHud
extends CanvasLayer

## Landscape duel, exploration and reward overlays.
##  - Top-Left: Carved-iron Player HP Bar + Circular Super Attack Sword-Burst Crest
##  - Top-Center: Minimal Medieval Pause/Character || Medallion
##  - Top-Right: Carved-iron Enemy HP Bar (with 1/3 & 2/3 phase notches!) + Circular Magic Arcane Crest
##  - Bottom-Left / Bottom-Right: Forged Steel Curved Dodge Arrows (ZERO text!)
##  - Bottom-Center: Forged Heater Shield Emblem with centered durability integer & cracked state (slide-off-shield!)
##  - World-Space: Pulsing blue Stab Reticle, golden Clash Reticle, Exploration pulsing target ring, "!" Scout, ">>" Fast-Forward!

signal dodge_left_down
signal dodge_left_up
signal dodge_right_down
signal dodge_right_up
signal shield_pointer(event: InputEvent, rect: Rect2)
signal super_pressed
signal magic_pressed
signal clash_tapped
signal stab_tapped
signal reward_gear_requested(item_id: String)
signal mastery_preview_requested
signal stats_requested
signal interact_tapped(interact_id: String)
signal scout_tapped
signal inspect_opponent_requested(id: String)
signal menu_toggled
signal overlay_changed
signal combat_resume_pressed
signal restart_battle_pressed
signal retreat_battle_pressed
signal combat_setting_toggled(key: String)
signal god_king_choice(join_him: bool)
signal rune_stroke_completed(pts: PackedVector2Array)

const Glyph := preload("res://src/ui/effect_glyph.gd")

const GearArt := preload("res://src/ui/gear_art.gd")
const EXPLORE_HINT := "向前探索   ·   靠近目标后点击光环交互"

var _combat_root: Control
var _explore_root: Control
var _cutscene_root: Control
var _top_bar: Control
var armory_menu: EBArmoryMenu
var _modal_blocker: Control
var _combat_pause_modal: PanelContainer
var practice_rate := 0.0
var practice_result := ""
var _cp_title: Label
var _cp_resume: Button
var _cp_restart: Button
var _cp_retreat: Button
var _cp_mute_btn: Button
var _cp_inv_btn: Button
var _scout_panel: Control
var _god_king_modal: Control
var _victory_panel: Control

# Top bars
var _player_frame: Panel
var _p_hp_bg: ColorRect
var _p_hp_fill: ColorRect
var _p_hp_lbl: Label
var _p_meta_lbl: Label
var _e_hp_box: Control
var _e_hp_fill: ColorRect
var _e_hp_lbl: Label
var _e_chill_lbl: Label
var _e_dot_lbl: Label
var _e_name_lbl: Label
var _e_stun_lbl: Label
var _hit_result: Label
var _hit_left := 0.0

# Pure forged-metallic IB1 icon buttons!
var _btn_dodge_l: EBIbIconButton
var _btn_dodge_r: EBIbIconButton
var _btn_shield: EBIbIconButton
var _btn_super: EBIbIconButton
var _btn_magic: EBIbIconButton
var _btn_pause: EBIbIconButton
var _btn_scout: EBIbIconButton
var _btn_ff: EBIbIconButton
var _btn_clash: EBIbIconButton
var _btn_stab: EBIbIconButton

# Widescreen cinematic letterbox bars for 2/3 HP, 1/3 HP & Death Execution cutscenes
var _letterbox_top: ColorRect
var _letterbox_bot: ColorRect
var _cutscene_caption: Label
var _dialogue := HBoxContainer.new()
var _speaker := Label.new()
var _subtitle := Label.new()

# Exploration pulsing target ring & compact label
var _interact_ring_btn: EBIbIconButton
var _interact_lbl: Label
var _active_interact_id: String = ""
var _explore_hint: Label
var _gold_lbl: Label
var _explore_stats: Button
var _guides: Control
var _guide_points := PackedVector2Array()
var _guide_kinds := PackedInt32Array()

# Floating combat callout (PARRY BREAK!! / HUGE HIT! / ULTRA HIT!)
var _callout_lbl: Label
var _callout_timer: float = 0.0

# Real-time translucent hand-drawn magic rune pad
var _rune_pad: Control
var _rune_guides: HBoxContainer
var _rune_stroke: PackedVector2Array = PackedVector2Array()
var _rune_finger: int = -1
var _pen_time := 0.0

# Virtual joystick visual overlay
const JOY_RIM := 110.0
const JOY_KNOB := 38.0
var _joy_canvas: Control
var _joy_active: bool = false
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_pos: Vector2 = Vector2.ZERO
var _joy_sprint: bool = false

var _scout_body: Label
var _scout_effects: GridContainer
var _scout_id := ""
var _scout_inspect: Button
var _victory_title: Label
var _victory_body: Label
var _victory_stats: Button
var _victory_alternative: Button
var _victory_level: Label
var _victory_loot: Label
var _victory_items: VBoxContainer
var _victory_xp: Label
var _reward_item := ""

func _ready() -> void:
	layer = 10
	_build_ui()
	if OS.has_feature("mobile"):
		get_viewport().size_changed.connect(_fit_safe_area)
		_fit_safe_area()

func _fit_safe_area() -> void:
	_apply_safe_area(Vector2(DisplayServer.window_get_size()), Rect2(DisplayServer.get_display_safe_area()))

func _apply_safe_area(pixels: Vector2, safe: Rect2) -> void:
	if pixels.x <= 0.0 or pixels.y <= 0.0:
		return
	var window := Rect2(Vector2.ZERO, pixels)
	safe = safe.intersection(window)
	if not safe.has_area():
		safe = window
	var scale := get_viewport().get_visible_rect().size / pixels
	for node in [_top_bar, _combat_root, _explore_root, _cutscene_root, armory_menu]:
		node.offset_left = safe.position.x * scale.x
		node.offset_right = (safe.end.x - pixels.x) * scale.x
		node.offset_top = safe.position.y * scale.y
		if node != _top_bar:
			node.offset_bottom = (safe.end.y - pixels.y) * scale.y

func _build_ui() -> void:
	var root := Control.new()
	# Attach after import. A project-wide font setting asks the editor for
	# a .fontdata file before it exists on a fresh checkout.
	root.theme = Theme.new()
	root.theme.default_font = load("res://assets/ui/citadel-sc.ttf")
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Cinematic Letterbox Bars (hidden unless in 2/3 HP, 1/3 HP, or Death Execution cutscene!)
	_cutscene_root = Control.new()
	_cutscene_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cutscene_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutscene_root.visible = false
	root.add_child(_cutscene_root)

	_letterbox_top = ColorRect.new()
	_letterbox_top.color = Color(0.02, 0.02, 0.03, 0.94)
	_letterbox_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_letterbox_top.custom_minimum_size = Vector2(0, 86)
	_letterbox_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutscene_root.add_child(_letterbox_top)

	_letterbox_bot = ColorRect.new()
	_letterbox_bot.color = Color(0.02, 0.02, 0.03, 0.94)
	_letterbox_bot.anchor_left = 0.0
	_letterbox_bot.anchor_right = 1.0
	_letterbox_bot.anchor_top = 1.0
	_letterbox_bot.anchor_bottom = 1.0
	_letterbox_bot.offset_top = -86
	_letterbox_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutscene_root.add_child(_letterbox_bot)

	_cutscene_caption = Label.new()
	_cutscene_caption.anchor_left = 0.20
	_cutscene_caption.anchor_right = 0.80
	_cutscene_caption.anchor_top = 1.0
	_cutscene_caption.anchor_bottom = 1.0
	_cutscene_caption.offset_top = -64
	_cutscene_caption.offset_bottom = -16
	_cutscene_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cutscene_caption.add_theme_font_size_override("font_size", 26)
	_cutscene_caption.add_theme_color_override("font_color", Color(0.98, 0.86, 0.56))
	_cutscene_root.add_child(_cutscene_caption)

	_dialogue.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_dialogue.offset_left = 132
	_dialogue.offset_right = -132
	_dialogue.offset_top = -86
	_dialogue.alignment = BoxContainer.ALIGNMENT_CENTER
	_dialogue.add_theme_constant_override("separation", 28)
	_dialogue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialogue.hide()
	_cutscene_root.add_child(_dialogue)
	for line in [_speaker, _subtitle]:
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dialogue.add_child(line)
	_speaker.add_theme_font_size_override("font_size", 25)
	_speaker.add_theme_color_override("font_color", Color("#f2cd81"))
	_subtitle.add_theme_font_size_override("font_size", 34)
	_subtitle.add_theme_color_override("font_color", Color("#fff9e9"))

	_btn_ff = _make_icon(EBIbIconButton.IconKind.FAST_FORWARD, Vector2(96, 96))
	_btn_ff.anchor_left = 1.0
	_btn_ff.anchor_right = 1.0
	_btn_ff.anchor_top = 1.0
	_btn_ff.anchor_bottom = 1.0
	_btn_ff.offset_left = -132
	_btn_ff.offset_right = -36
	_btn_ff.offset_top = -104
	_btn_ff.offset_bottom = -8
	_btn_ff.accessibility_name = "按住快进"
	_cutscene_root.add_child(_btn_ff)

	# Virtual Joystick Visual Layer
	_joy_canvas = Control.new()
	_joy_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_joy_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_canvas.draw.connect(_draw_joystick)
	root.add_child(_joy_canvas)

	# Top status bar
	_top_bar = Control.new()
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.custom_minimum_size = Vector2(0, 120)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_top_bar)

	# Top-Left: Player Carved Steel HP Bar
	var p_frame := Panel.new()
	_player_frame = p_frame
	p_frame.position = Vector2(28, 18)
	p_frame.size = Vector2(560, 40)
	p_frame.add_theme_stylebox_override("panel", _steel_frame_style(Color(0.55, 0.64, 0.78)))
	_top_bar.add_child(p_frame)

	_p_hp_bg = ColorRect.new()
	_p_hp_bg.position = Vector2(4, 4)
	_p_hp_bg.size = Vector2(552, 32)
	_p_hp_bg.color = Color(0.06, 0.08, 0.11, 0.94)
	p_frame.add_child(_p_hp_bg)

	_p_hp_fill = ColorRect.new()
	_p_hp_fill.position = Vector2(4, 4)
	_p_hp_fill.size = Vector2(552, 32)
	_p_hp_fill.color = Color(0.18, 0.72, 0.36)
	p_frame.add_child(_p_hp_fill)

	_p_hp_lbl = Label.new()
	_p_hp_lbl.position = Vector2(16, 4)
	_p_hp_lbl.size = Vector2(360, 32)
	_p_hp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_p_hp_lbl.add_theme_font_size_override("font_size", 21)
	_p_hp_lbl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	_p_hp_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_p_hp_lbl.add_theme_constant_override("outline_size", 4)
	p_frame.add_child(_p_hp_lbl)

	_p_meta_lbl = Label.new()
	_p_meta_lbl.position = Vector2(32, 62)
	_p_meta_lbl.add_theme_font_size_override("font_size", 18)
	_p_meta_lbl.add_theme_color_override("font_color", Color(0.94, 0.85, 0.60))
	_p_meta_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_p_meta_lbl.add_theme_constant_override("outline_size", 3)
	_top_bar.add_child(_p_meta_lbl)

	# Top-Center: Minimal Forged Pause || Medallion
	_btn_pause = _make_icon(EBIbIconButton.IconKind.PAUSE, Vector2(68, 68))
	_btn_pause.anchor_left = 0.5
	_btn_pause.anchor_right = 0.5
	_btn_pause.offset_left = -34
	_btn_pause.offset_right = 34
	_btn_pause.offset_top = 12
	_btn_pause.offset_bottom = 80
	_btn_pause.icon_pressed.connect(func(): menu_toggled.emit())
	_top_bar.add_child(_btn_pause)

	# Top-Right: Enemy Carved Steel HP Bar (with 1/3 & 2/3 Phase Threshold Notches!)
	_e_hp_box = Control.new()
	_e_hp_box.anchor_left = 1.0
	_e_hp_box.anchor_right = 1.0
	_e_hp_box.offset_left = -588
	_e_hp_box.offset_right = -28
	_e_hp_box.offset_top = 18
	_e_hp_box.offset_bottom = 110
	_e_hp_box.visible = false
	_top_bar.add_child(_e_hp_box)

	var e_frame := Panel.new()
	e_frame.position = Vector2.ZERO
	e_frame.size = Vector2(560, 40)
	e_frame.add_theme_stylebox_override("panel", _steel_frame_style(Color(0.84, 0.36, 0.32)))
	_e_hp_box.add_child(e_frame)

	var e_bg := ColorRect.new()
	e_bg.position = Vector2(4, 4)
	e_bg.size = Vector2(552, 32)
	e_bg.color = Color(0.08, 0.04, 0.05, 0.94)
	e_frame.add_child(e_bg)

	_e_hp_fill = ColorRect.new()
	_e_hp_fill.position = Vector2(4, 4)
	_e_hp_fill.size = Vector2(552, 32)
	_e_hp_fill.color = Color(0.82, 0.16, 0.18)
	e_frame.add_child(_e_hp_fill)

	# Etched golden phase notches at 1/3 (33.3%) and 2/3 (66.7%) HP!
	for frac in [0.333, 0.667]:
		var notch := ColorRect.new()
		notch.position = Vector2(4.0 + 552.0 * frac - 1.5, 2.0)
		notch.size = Vector2(3.0, 36.0)
		notch.color = Color(1.0, 0.85, 0.44, 0.88)
		e_frame.add_child(notch)

	_e_hp_lbl = Label.new()
	_e_hp_lbl.position = Vector2(16, 4)
	_e_hp_lbl.size = Vector2(528, 32)
	_e_hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_e_hp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_e_hp_lbl.add_theme_font_size_override("font_size", 21)
	_e_hp_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.92))
	_e_hp_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_e_hp_lbl.add_theme_constant_override("outline_size", 4)
	e_frame.add_child(_e_hp_lbl)

	# Use the first two health-bar segments, clear of the HP value, the
	# incoming-attack warning and the charged spell button below it.
	_e_chill_lbl = _hint_label("", 21)
	_e_dot_lbl = _hint_label("", 21)
	for status in [_e_chill_lbl, _e_dot_lbl]:
		status.position = Vector2(4, 4)
		status.size = Vector2(184, 32)
		status.hide()
		e_frame.add_child(status)
	_e_chill_lbl.modulate = Glyph.rune_color(EBTypes.SpellId.ICE).lightened(0.35)

	_e_name_lbl = Label.new()
	_e_name_lbl.position = Vector2(0, 44)
	_e_name_lbl.size = Vector2(560, 26)
	_e_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_e_name_lbl.add_theme_font_size_override("font_size", 20)
	_e_name_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.56))
	_e_name_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_e_name_lbl.add_theme_constant_override("outline_size", 3)
	_e_hp_box.add_child(_e_name_lbl)

	_e_stun_lbl = Label.new()
	_e_stun_lbl.position = Vector2(0, 72)
	# Keep both warning lines clear of the charged spell button and its halo.
	_e_stun_lbl.size = Vector2(430, 28)
	_e_stun_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_e_stun_lbl.add_theme_font_size_override("font_size", 22)
	_e_stun_lbl.add_theme_color_override("font_color", Color(0.55, 0.94, 1.0))
	_e_stun_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_e_stun_lbl.add_theme_constant_override("outline_size", 4)
	_e_stun_lbl.visible = false
	_e_hp_box.add_child(_e_stun_lbl)
	_hit_result = _hint_label("", 26)
	_hit_result.position = Vector2(0, 106)
	_hit_result.size = Vector2(_e_stun_lbl.size.x, 42)
	_hit_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hit_result.hide()
	_e_hp_box.add_child(_hit_result)

	# Exploration Gold pill (top-right when NOT in combat)
	_gold_lbl = Label.new()
	_gold_lbl.anchor_left = 1.0
	_gold_lbl.anchor_right = 1.0
	_gold_lbl.offset_left = -360
	_gold_lbl.offset_right = -30
	_gold_lbl.offset_top = 24
	_gold_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_gold_lbl.add_theme_font_size_override("font_size", 25)
	_gold_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36))
	_gold_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_gold_lbl.add_theme_constant_override("outline_size", 4)
	_top_bar.add_child(_gold_lbl)

	# ===================== EXPLORATION LAYER =====================
	_explore_root = Control.new()
	_explore_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_explore_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_explore_root)

	_explore_stats = _make_text_btn("", Vector2(216, 72), Color("#60421e"))
	_explore_root.add_child(_explore_stats)
	_explore_stats.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_explore_stats.offset_left = -498
	_explore_stats.offset_right = -282
	_explore_stats.offset_top = 12
	_explore_stats.offset_bottom = 84
	_explore_stats.pressed.connect(stats_requested.emit)
	_explore_stats.hide()

	_guides = Control.new()
	_guides.set_anchors_preset(Control.PRESET_FULL_RECT)
	_guides.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guides.draw.connect(_draw_guides)
	_explore_root.add_child(_guides)

	_interact_ring_btn = _make_icon(EBIbIconButton.IconKind.INTERACT_RING, Vector2(108, 108))
	_interact_ring_btn.visible = false
	_interact_ring_btn.icon_pressed.connect(func():
		if not _active_interact_id.is_empty():
			interact_tapped.emit(_active_interact_id)
	)
	_explore_root.add_child(_interact_ring_btn)

	_interact_lbl = Label.new()
	_interact_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interact_lbl.size = Vector2(280, 32)
	_interact_lbl.add_theme_font_size_override("font_size", 21)
	_interact_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.80))
	_interact_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.90))
	_interact_lbl.add_theme_constant_override("outline_size", 5)
	_interact_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_lbl.visible = false
	_explore_root.add_child(_interact_lbl)

	# Enemy scout
	_btn_scout = _make_icon(EBIbIconButton.IconKind.SCOUT, Vector2(88, 88))
	_btn_scout.anchor_left = 1.0
	_btn_scout.anchor_right = 1.0
	_btn_scout.anchor_top = 1.0
	_btn_scout.anchor_bottom = 1.0
	_btn_scout.offset_left = -124
	_btn_scout.offset_right = -36
	_btn_scout.offset_top = -124
	_btn_scout.offset_bottom = -36
	_btn_scout.visible = false
	_btn_scout.icon_pressed.connect(func(): scout_tapped.emit())
	_explore_root.add_child(_btn_scout)

	_explore_hint = Label.new()
	_explore_hint.anchor_left = 0.0
	_explore_hint.anchor_top = 1.0
	_explore_hint.anchor_bottom = 1.0
	_explore_hint.offset_left = 30
	_explore_hint.offset_top = -50
	_explore_hint.offset_right = 900
	_explore_hint.add_theme_font_size_override("font_size", 17)
	_explore_hint.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94, 0.72))
	_explore_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_explore_hint.add_theme_constant_override("outline_size", 3)
	_explore_hint.text = EXPLORE_HINT
	_explore_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_explore_root.add_child(_explore_hint)

	# Combat layer
	_combat_root = Control.new()
	_combat_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_combat_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_root.visible = false
	root.add_child(_combat_root)

	# Top-Left (below Player HP): Circular Super Attack Sword Crest
	_btn_super = _make_icon(EBIbIconButton.IconKind.SUPER, Vector2(102, 102))
	_btn_super.position = Vector2(30, 106)
	_btn_super.charge_ratio = 0.0
	_btn_super.icon_pressed.connect(func(): super_pressed.emit())
	_combat_root.add_child(_btn_super)

	# Top-Right (below Enemy HP): Circular Magic Arcane Rune Crest
	_btn_magic = _make_icon(EBIbIconButton.IconKind.MAGIC, Vector2(102, 102))
	_btn_magic.anchor_left = 1.0
	_btn_magic.anchor_right = 1.0
	_btn_magic.offset_left = -132
	_btn_magic.offset_right = -30
	_btn_magic.offset_top = 106
	_btn_magic.offset_bottom = 208
	_btn_magic.charge_ratio = 1.0
	_btn_magic.icon_pressed.connect(func(): magic_pressed.emit())
	_combat_root.add_child(_btn_magic)

	# Bottom-Left: Pure Curved Metallic Left Dodge Arrow (NO TEXT!)
	_btn_dodge_l = _make_icon(EBIbIconButton.IconKind.DODGE_LEFT, Vector2(150, 150))
	_btn_dodge_l.anchor_left = 0.0
	_btn_dodge_l.anchor_top = 1.0
	_btn_dodge_l.anchor_bottom = 1.0
	_btn_dodge_l.offset_left = 40
	_btn_dodge_l.offset_right = 190
	_btn_dodge_l.offset_top = -182
	_btn_dodge_l.offset_bottom = -32
	_btn_dodge_l.icon_down.connect(func(): dodge_left_down.emit())
	_btn_dodge_l.icon_up.connect(func(): dodge_left_up.emit())
	_combat_root.add_child(_btn_dodge_l)

	# Bottom-Center: Pure Forged Heater Shield Emblem with Durability Integer (NO TEXT!)
	_btn_shield = _make_icon(EBIbIconButton.IconKind.SHIELD, Vector2(168, 168))
	_btn_shield.anchor_left = 0.5
	_btn_shield.anchor_right = 0.5
	_btn_shield.anchor_top = 1.0
	_btn_shield.anchor_bottom = 1.0
	_btn_shield.offset_left = -84
	_btn_shield.offset_right = 84
	_btn_shield.offset_top = -190
	_btn_shield.offset_bottom = -22
	_btn_shield.shield_pointer.connect(func(event: InputEvent): shield_pointer.emit(event, get_shield_rect()))
	_combat_root.add_child(_btn_shield)

	# Bottom-Right: Pure Curved Metallic Right Dodge Arrow (NO TEXT!)
	_btn_dodge_r = _make_icon(EBIbIconButton.IconKind.DODGE_RIGHT, Vector2(150, 150))
	_btn_dodge_r.anchor_left = 1.0
	_btn_dodge_r.anchor_right = 1.0
	_btn_dodge_r.anchor_top = 1.0
	_btn_dodge_r.anchor_bottom = 1.0
	_btn_dodge_r.offset_left = -190
	_btn_dodge_r.offset_right = -40
	_btn_dodge_r.offset_top = -182
	_btn_dodge_r.offset_bottom = -32
	_btn_dodge_r.icon_down.connect(func(): dodge_right_down.emit())
	_btn_dodge_r.icon_up.connect(func(): dodge_right_up.emit())
	_combat_root.add_child(_btn_dodge_r)

	# Center World-Space Sword Clash & Stab Reticles (Pure Icons!)
	_btn_clash = _make_icon(EBIbIconButton.IconKind.CLASH_RETICLE, Vector2(170, 170))
	_btn_clash.anchor_left = 0.5
	_btn_clash.anchor_right = 0.5
	_btn_clash.anchor_top = 0.67
	_btn_clash.anchor_bottom = 0.67
	_btn_clash.offset_left = -85
	_btn_clash.offset_right = 85
	_btn_clash.offset_top = -85
	_btn_clash.offset_bottom = 85
	_btn_clash.visible = false
	_btn_clash.icon_pressed.connect(func(): clash_tapped.emit())
	_combat_root.add_child(_btn_clash)

	_btn_stab = _make_icon(EBIbIconButton.IconKind.STAB_RETICLE, Vector2(150, 150))
	_btn_stab.visible = false
	_btn_stab.icon_pressed.connect(func(): stab_tapped.emit())
	_combat_root.add_child(_btn_stab)

	# Center Callout Banner (PARRY BREAK!! / HUGE HIT! / ULTRA HIT!)
	_callout_lbl = Label.new()
	_callout_lbl.anchor_left = 0.22
	_callout_lbl.anchor_right = 0.78
	_callout_lbl.anchor_top = 0.16
	_callout_lbl.anchor_bottom = 0.27
	_callout_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_callout_lbl.add_theme_font_size_override("font_size", 42)
	_callout_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.45))
	_callout_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 0.94))
	_callout_lbl.add_theme_constant_override("outline_size", 8)
	_callout_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_callout_lbl.visible = false
	root.add_child(_callout_lbl)

	# ===================== REAL-TIME HAND-DRAWN RUNE PAD =====================
	_rune_pad = Control.new()
	_rune_pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rune_pad.mouse_filter = Control.MOUSE_FILTER_STOP
	_rune_pad.visible = false
	_rune_pad.draw.connect(_draw_rune_pad)
	_rune_pad.gui_input.connect(_on_rune_pad_input)
	root.add_child(_rune_pad)
	# The pad captures the open arena, but not pause, dodge or guard.
	root.move_child(_rune_pad, _top_bar.get_index())
	# Back only the equipped runes. Bright blades can cross them mid-stroke.
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.anchor_left = 0.12
	center.anchor_right = 0.88
	center.anchor_top = 0.096
	center.anchor_bottom = 0.096
	_rune_pad.add_child(center)
	var strip := PanelContainer.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color(0.015, 0.032, 0.055, 0.76)
	backing.set_corner_radius_all(6)
	backing.set_content_margin_all(8)
	backing.content_margin_left = 20
	backing.content_margin_right = 20
	strip.add_theme_stylebox_override("panel", backing)
	center.add_child(strip)
	var hints := VBoxContainer.new()
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(hints)
	_rune_guides = HBoxContainer.new()
	_rune_guides.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rune_guides.alignment = BoxContainer.ALIGNMENT_CENTER
	_rune_guides.add_theme_constant_override("separation", 32)
	hints.add_child(_rune_guides)
	hints.add_child(_hint_label("从亮点起笔，一笔画完。受击会打断施法。", 22))

	# ===================== MODALS & OVERLAYS =====================
	# Catch presses outside the panels before they reach the HUD underneath.
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.035, 0.56)
	_modal_blocker = shade
	_modal_blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_blocker.process_mode = Node.PROCESS_MODE_ALWAYS
	_modal_blocker.visible = false
	root.add_child(_modal_blocker)
	_build_scout_panel(root)
	_build_god_king_modal(root)
	_build_victory_panel(root)
	_build_menu_panel(root)
	for panel in [_scout_panel, _god_king_modal, _victory_panel, _combat_pause_modal, armory_menu]:
		panel.visibility_changed.connect(_on_overlay_changed)

func _on_overlay_changed() -> void:
	_modal_blocker.visible = is_any_overlay_open()
	_explore_stats.visible = not _explore_stats.disabled and not _modal_blocker.visible
	if _modal_blocker.visible:
		_cancel_presses()
	overlay_changed.emit()

func _cancel_presses() -> void:
	for button in [_btn_dodge_l, _btn_dodge_r, _btn_shield, _btn_super, _btn_magic,
			_btn_pause, _btn_scout, _btn_ff, _btn_clash, _btn_stab, _interact_ring_btn]:
		button.cancel_press()

func _make_icon(icon_kind: int, sz: Vector2) -> EBIbIconButton:
	var b := EBIbIconButton.new()
	b.kind = icon_kind
	b.custom_minimum_size = sz
	b.size = sz
	return b

func _steel_frame_style(border_col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.09, 0.92)
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 6
	return sb

func _build_scout_panel(root: Control) -> void:
	_scout_panel = _make_modal_box(root, Vector2(610, 428))
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 12)
	_scout_panel.add_child(vb)
	var title := Label.new()
	title.text = "敌人侦查情报"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.48))
	vb.add_child(title)
	_scout_body = Label.new()
	_scout_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scout_body.add_theme_font_size_override("font_size", 20)
	vb.add_child(_scout_body)
	_scout_effects = GridContainer.new()
	_scout_effects.columns = 2
	_scout_effects.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scout_effects.add_theme_constant_override("h_separation", 22)
	_scout_effects.add_theme_constant_override("v_separation", 8)
	vb.add_child(_scout_effects)
	var phases := Label.new()
	phases.text = "剩余生命降至 2/3、1/3 时切换阶段"
	phases.add_theme_font_size_override("font_size", 19)
	phases.add_theme_color_override("font_color", Color("#c0cfe9"))
	vb.add_child(phases)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	vb.add_child(buttons)
	var close := _make_text_btn("关闭", Vector2(0, 76), Color("#243444"))
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close.pressed.connect(_scout_panel.hide)
	buttons.add_child(close)
	_scout_inspect = _make_text_btn("查看招式", Vector2(0, 76), Color("#765123"))
	_scout_inspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scout_inspect.pressed.connect(func(): inspect_opponent_requested.emit(_scout_id))
	buttons.add_child(_scout_inspect)

func _build_god_king_modal(root: Control) -> void:
	_god_king_modal = _make_modal_box(root, Vector2(720, 340))
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 18)
	_god_king_modal.add_child(vb)
	var title := Label.new()
	title.text = "不死之王 · 瑞德里亚的抉择"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36))
	vb.add_child(title)
	var body := Label.new()
	body.text = "「在所有胆敢直面我的人中，你是第一个配得上这把剑的战士。向我效忠，领悟力量的真谛——你今日不必殒命。」"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_theme_font_size_override("font_size", 21)
	vb.add_child(body)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 34)
	vb.add_child(hb)
	var b_kneel := _make_text_btn("收剑，结束决斗", Vector2(280, 62), Color(0.45, 0.32, 0.14))
	b_kneel.pressed.connect(func(): god_king_choice.emit(true))
	var b_fight := _make_text_btn("紧握长剑 · 决战到底！", Vector2(280, 62), Color(0.62, 0.16, 0.18))
	b_fight.pressed.connect(func(): god_king_choice.emit(false))
	hb.add_child(b_kneel)
	hb.add_child(b_fight)

func _build_victory_panel(root: Control) -> void:
	_victory_panel = _make_modal_box(root, Vector2(980, 796))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_victory_panel.add_child(vb)
	_victory_title = _hint_label("决斗胜利", 36)
	_victory_title.add_theme_color_override("font_color", Color("#ffdc91"))
	vb.add_child(_victory_title)
	_victory_loot = _hint_label("", 25)
	_victory_loot.add_theme_color_override("font_color", Color("#efcd88"))
	vb.add_child(_victory_loot)
	_victory_xp = _hint_label("", 21)
	_victory_xp.add_theme_color_override("font_color", Color("#b8cbd8"))
	vb.add_child(_victory_xp)
	_victory_items = VBoxContainer.new()
	_victory_items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_victory_items.add_theme_constant_override("separation", 6)
	vb.add_child(_victory_items)
	_victory_level = _hint_label("", 23)
	vb.add_child(_victory_level)
	_victory_body = _hint_label("", 24)
	_victory_body.add_theme_color_override("font_color", Color("#ffdc91"))
	vb.add_child(_victory_body)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	vb.add_child(buttons)
	var equip := _make_text_btn("整理装备", Vector2(0, 82), Color("#243444"))
	equip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equip.pressed.connect(func(): reward_gear_requested.emit(_reward_item))
	buttons.add_child(equip)
	_victory_alternative = _make_text_btn("", Vector2(0, 82), Color("#254150"))
	_victory_alternative.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_victory_alternative.pressed.connect(mastery_preview_requested.emit)
	buttons.add_child(_victory_alternative)
	_victory_stats = _make_text_btn("分配属性点", Vector2(0, 82), Color("#765123"))
	_victory_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_victory_stats.pressed.connect(stats_requested.emit)
	buttons.add_child(_victory_stats)
	var ok := _make_text_btn("继续探索", Vector2(0, 82), Color("#30485a"))
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok.pressed.connect(_victory_panel.hide)
	buttons.add_child(ok)

func _build_menu_panel(root: Control) -> void:
	_combat_pause_modal = _make_modal_box(root, Vector2(540, 426))
	_combat_pause_modal.process_mode = Node.PROCESS_MODE_ALWAYS
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 16)
	_combat_pause_modal.add_child(vb)

	_cp_title = Label.new()
	_cp_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cp_title.add_theme_font_size_override("font_size", 28)
	_cp_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	vb.add_child(_cp_title)
	_cp_resume = _make_text_btn("继续战斗", Vector2(0, 62), Color(0.20, 0.46, 0.28))
	_cp_resume.pressed.connect(combat_resume_pressed.emit)
	vb.add_child(_cp_resume)
	_cp_restart = _make_text_btn("", Vector2(0, 62), Color(0.48, 0.34, 0.16))
	_cp_restart.pressed.connect(restart_battle_pressed.emit)
	vb.add_child(_cp_restart)
	_cp_retreat = _make_text_btn("", Vector2(0, 62), Color(0.52, 0.18, 0.18))
	_cp_retreat.pressed.connect(retreat_battle_pressed.emit)
	vb.add_child(_cp_retreat)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 2)
	sep.color = Color(0.76, 0.62, 0.34, 0.45)
	vb.add_child(sep)

	var opt_row := HBoxContainer.new()
	opt_row.add_theme_constant_override("separation", 12)
	vb.add_child(opt_row)
	_cp_mute_btn = _make_text_btn("", Vector2(0, 56), Color(0.20, 0.25, 0.35))
	_cp_mute_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cp_mute_btn.pressed.connect(func(): combat_setting_toggled.emit("muted"))
	opt_row.add_child(_cp_mute_btn)

	_cp_inv_btn = _make_text_btn("", Vector2(0, 56), Color(0.20, 0.25, 0.35))
	_cp_inv_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cp_inv_btn.pressed.connect(func(): combat_setting_toggled.emit("practice_speed" if practice_rate > 0 else "invert_y"))
	opt_row.add_child(_cp_inv_btn)

	# 2) Full 5-Page Non-Combat Armory & Character Suite (Character/Equip + Stats + 146 Store + Codex + Options)
	armory_menu = EBArmoryMenu.new()
	root.add_child(armory_menu)

func _make_modal_box(root: Control, sz: Vector2) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.anchor_left = 0.5
	pc.anchor_right = 0.5
	pc.anchor_top = 0.5
	pc.anchor_bottom = 0.5
	pc.offset_left = -sz.x * 0.5
	pc.offset_right = sz.x * 0.5
	pc.offset_top = -sz.y * 0.5
	pc.offset_bottom = sz.y * 0.5
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.10, 0.94)
	sb.border_color = Color(0.76, 0.62, 0.34, 0.92)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(22)
	pc.add_theme_stylebox_override("panel", sb)
	pc.visible = false
	root.add_child(pc)
	return pc

func _make_text_btn(txt: String, sz: Vector2, bg: Color) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = sz
	b.add_theme_font_size_override("font_size", 20)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = bg.lightened(0.35)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	b.add_theme_stylebox_override("normal", sb)
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = bg.lightened(0.16)
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("pressed", sbh)
	b.add_theme_color_override("font_color", Color(0.97, 0.95, 0.90))
	return b

# ===================== PUBLIC HUD API =====================
func set_mode_combat(in_combat: bool) -> void:
	practice_result = ""
	_cancel_presses()
	close_rune_pad()
	set_cutscene_active(false)
	_combat_pause_modal.visible = false
	_scout_panel.visible = false
	_god_king_modal.visible = false
	_victory_panel.visible = false
	_btn_clash.visible = false
	_btn_stab.visible = false
	_e_stun_lbl.visible = false
	_e_chill_lbl.hide()
	_e_dot_lbl.hide()
	_hit_result.hide()
	_hit_left = 0.0
	update_guides(PackedVector2Array(), PackedInt32Array(), "")
	_callout_timer = 0.0
	_callout_lbl.visible = false
	update_interact_prompt(null, Vector2.ZERO, false, false)
	set_joystick_visual(false, Vector2.ZERO, Vector2.ZERO, false)
	_combat_root.visible = in_combat
	_e_hp_box.visible = in_combat
	_explore_root.visible = not in_combat
	_gold_lbl.visible = not in_combat

func set_cutscene_active(active: bool, caption: String = "", can_skip: bool = true) -> void:
	_cutscene_root.visible = active
	_cutscene_caption.text = caption
	set_dialogue("", "")
	_btn_ff.visible = active and can_skip
	_player_frame.visible = not active
	_p_meta_lbl.visible = not active
	_e_hp_box.visible = not active and _combat_root.visible
	if active:
		_cancel_presses()
		_callout_lbl.hide()
		_callout_timer = 0.0
		_hit_result.hide()
		_hit_left = 0.0
		_btn_clash.visible = false
		_btn_stab.visible = false
		_e_stun_lbl.visible = false
	# Hide combat buttons during cinematic 2/3 HP, 1/3 HP & Death Execution cut-ins
	_btn_dodge_l.visible = not active
	_btn_dodge_r.visible = not active
	_btn_shield.visible = not active
	_btn_super.visible = not active
	_btn_magic.visible = not active

func set_dialogue(speaker: String, text: String) -> void:
	_dialogue.visible = _cutscene_root.visible and not text.is_empty()
	_cutscene_caption.visible = not _dialogue.visible
	_speaker.text = speaker
	_subtitle.text = text

func fast_forward_held() -> bool:
	return _btn_ff.is_held()

func set_large_dodge(enabled: bool) -> void:
	var extent := 208.0 if enabled else 150.0
	for b in [_btn_dodge_l, _btn_dodge_r]:
		b.custom_minimum_size = Vector2.ONE * extent
		b.offset_top = -32.0 - extent
		b.offset_bottom = -32.0
	_btn_dodge_l.offset_right = 40.0 + extent
	_btn_dodge_r.offset_left = -40.0 - extent
	_btn_dodge_r.offset_right = -40.0

func track_stab(screen_pos: Vector2, ratio: float, optional := false) -> void:
	# A windup opening is optional. Route through swipe classification so
	# a parry that begins on the marker still works. A won QTE owns presses.
	_btn_stab.mouse_filter = Control.MOUSE_FILTER_IGNORE if optional else Control.MOUSE_FILTER_STOP
	_btn_stab.charge_ratio = clampf(ratio, 0.0, 1.0)
	_btn_stab.global_position = screen_pos - _btn_stab.size * 0.5
	_btn_stab.visible = not _cutscene_root.visible

func hide_stab() -> void:
	_btn_stab.hide()

func stab_visible() -> bool:
	return _btn_stab.is_visible_in_tree()

func stab_contains(screen_pos: Vector2) -> bool:
	return stab_visible() and _btn_stab._has_point(screen_pos - _btn_stab.global_position)

func get_shield_rect() -> Rect2:
	return _btn_shield.get_global_rect() if _btn_shield != null else Rect2()

func update_explore_status(prog: EBProgression) -> void:
	var eff := prog.get_effective_stats()
	var max_hp: int = int(eff["max_hp"])
	_p_hp_fill.size.x = 552.0 * clampf(float(prog.current_hp) / float(maxi(1, max_hp)), 0.0, 1.0)
	_p_hp_fill.color = Color(0.18, 0.72, 0.36)
	_p_hp_lbl.text = "%d / %d" % [prog.current_hp, max_hp]
	_p_meta_lbl.text = "Lv.%d · 第 %d 轮回 · 攻击 %d · 盾 %d" % [prog.level, prog.bloodline, int(eff["attack"]), int(eff["shield"])]
	_gold_lbl.text = "%d G" % prog.gold
	_explore_stats.disabled = prog.skill_points <= 0
	_explore_stats.visible = not _explore_stats.disabled and not is_any_overlay_open()
	_explore_stats.text = "属性加点   %d" % prog.skill_points

func update_combat_health(eng: EBCombatEngine, pending_cut: Dictionary = {}) -> void:
	# The engine accepts the cut inside the break window. Show just its HP
	# deltas on blade contact; intervening spell ticks must still be visible.
	var player_hp := eng.player_hp - int(pending_cut.get("healed", 0))
	var enemy_hp := eng.enemy_hp + int(pending_cut.get("damage", 0))
	var pr := clampf(float(player_hp) / float(maxi(1, eng.player_max_hp)), 0.0, 1.0)
	_p_hp_fill.size.x = 552.0 * pr
	_p_hp_fill.color = Color(0.18, 0.72, 0.36) if pr > 0.35 else Color(0.86, 0.22, 0.18)
	_p_hp_lbl.text = "%d / %d" % [player_hp, eng.player_max_hp]
	var er := clampf(float(enemy_hp) / float(maxi(1, eng.enemy_max_hp)), 0.0, 1.0)
	_e_hp_fill.size.x = 552.0 * er
	_e_hp_lbl.text = "%d / %d" % [enemy_hp, eng.enemy_max_hp]

func update_combat_status(eng: EBCombatEngine, prog: EBProgression, pending_cut: Dictionary = {}) -> void:
	update_combat_health(eng, pending_cut)
	_p_meta_lbl.text = "Lv.%d · 第 %d 轮回" % [prog.level, prog.bloodline]
	if practice_rate > 0:
		_p_meta_lbl.text = "试战  ·  %s  ·  不计进度" % ("半速" if practice_rate < 1.0 else "常速")

	_e_name_lbl.text = "%s   Lv.%d    ·    阶段 %d" % [str(eng.enemy.get("name_zh", "泰坦")), int(eng.enemy.get("level", 1)), eng.enemy_stage]
	_update_enemy_effects(eng)

	# Convey exceptional attack properties with words as well as light.
	_e_stun_lbl.hide()
	if eng.phase == EBTypes.CombatPhase.BREAK_WINDOW:
		_e_stun_lbl.show()
		_e_stun_lbl.add_theme_color_override("font_color", Color("#93e3ff"))
		var label := "麻痹 · 可反击" if eng.break_kind == EBTypes.BreakKind.SHOCK else "反击窗口"
		_e_stun_lbl.text = "%s  %.1f 秒" % [label, maxf(0.0, eng.phase_timer)]
	elif eng.phase in [EBTypes.CombatPhase.ENEMY_WINDUP, EBTypes.CombatPhase.ENEMY_ACTIVE]:
		var move := eng.current_move
		var warning := ""
		if not move.dodgeable:
			warning = "无法闪避" if eng.player_shield_hp > 0 else "盾已破，必须招架"
		elif not move.blockable:
			warning = "破盾重击   ·   只能闪避"
		elif not move.parryable:
			var evade := "闪避"
			if move.dodge_safe != EBTypes.DodgeSide.EITHER:
				evade = "向左闪" if move.dodge_safe == EBTypes.DodgeSide.LEFT else "向右闪"
			warning = ("无法招架   ·   格挡或" if eng.player_shield_hp > 0 else "盾已破，") + evade
		var ink := Color("#ffd087") if move.blockable else Color("#ff9586")
		if eng.opening_ratio() > 0.0:
			warning = "点蓝圈打断" if move.blockable else "点蓝圈打断   ·   或闪避"
			ink = Color("#85e9ff")
		_e_stun_lbl.text = warning
		_e_stun_lbl.add_theme_color_override("font_color", ink)
		_e_stun_lbl.visible = not warning.is_empty()

	# Update forged metallic icon states (ZERO text clutter!)
	_btn_shield.counter_value = eng.player_shield_hp
	_btn_shield.is_cracked = eng.player_shield_hp <= 0
	_btn_shield.set_shield_held(eng.is_blocking and not _btn_shield.is_cracked)

	_btn_super.charge_ratio = eng.super_charge / 100.0
	_btn_super.is_ready = eng.super_charge >= 100.0

	_btn_magic.charge_ratio = eng.magic_charge / 100.0
	_btn_magic.is_ready = eng.magic_charge >= 100.0 and not eng.player_spells.is_empty()

	_btn_clash.visible = eng.phase == EBTypes.CombatPhase.CLASH_QTE
	if _btn_clash.visible:
		_btn_clash.charge_ratio = float(eng.clash_taps) / float(EBCombatEngine.CLASH_TAPS_NEEDED)
	var regular := not _cutscene_root.visible and eng.phase not in [EBTypes.CombatPhase.CLASH_QTE, EBTypes.CombatPhase.STAB_QTE]
	for button in [_btn_shield, _btn_dodge_l, _btn_dodge_r, _btn_magic, _btn_super]:
		button.visible = regular

	if eng.stab_spot() == 0:
		hide_stab()

func _update_enemy_effects(eng: EBCombatEngine) -> void:
	var chill := eng.chilled_moves_left()
	_e_chill_lbl.visible = chill > 0
	if chill > 0:
		_e_chill_lbl.text = "减速  %d 招" % chill
	_e_dot_lbl.visible = not eng.active_dots.is_empty()
	if not _e_dot_lbl.visible:
		return
	var title := "持续伤害"
	var color := Color.WHITE
	var ticks := 0
	for dot in eng.active_dots:
		ticks += int(dot.ticks_left)
	if eng.active_dots.size() == 1:
		var el: int = eng.active_dots[0].element
		color = Glyph.COLORS[el]
		match el:
			EBTypes.Element.FIRE: title = "灼烧"
			EBTypes.Element.SHOCK: title = "感电"
			EBTypes.Element.POISON: title = "中毒"
			_: title = EBTypes.element_name_zh(el)
	_e_dot_lbl.position.x = 188 if chill > 0 else 4
	_e_dot_lbl.modulate = color.lightened(0.45)
	_e_dot_lbl.text = "%s  ×%d" % [title, ticks]

func show_hit_result(text: String) -> void:
	_hit_result.text = text
	_hit_left = 0.55
	_hit_result.show()

func update_guides(points: PackedVector2Array, kinds: PackedInt32Array, locked: String) -> void:
	_guide_points = points
	_guide_kinds = kinds
	_explore_hint.text = EXPLORE_HINT if locked.is_empty() else locked
	_guides.queue_redraw()

func _draw_guides() -> void:
	for i in _guide_points.size():
		var p := _guide_points[i] - _guides.global_position
		if not Rect2(Vector2.ZERO, _guides.size).grow(-16).has_point(p) or p.y < 105.0:
			continue
		var ink := Color("#ffd78a")
		if _guide_kinds[i] == EBInteractable.Kind.ENEMY:
			ink = Color("#ff9272")
		elif _guide_kinds[i] == EBInteractable.Kind.PORTAL:
			ink = Color("#8dd6ff")
		_guides.draw_circle(p, 13, Color(0.01, 0.02, 0.03, 0.54), true, -1, true)
		_guides.draw_polyline(PackedVector2Array([p + Vector2.UP * 10, p + Vector2.RIGHT * 7,
			p + Vector2.DOWN * 10, p + Vector2.LEFT * 7, p + Vector2.UP * 10]), ink, 2.0, true)
		_guides.draw_circle(p, 2.7, ink, true, -1, true)

func update_interact_prompt(it: EBInteractable, screen_pos: Vector2, on_screen: bool, can_scout: bool) -> void:
	_btn_scout.visible = can_scout
	if it == null or not on_screen:
		_interact_ring_btn.visible = false
		_interact_lbl.visible = false
		_active_interact_id = ""
		return
	_active_interact_id = it.interact_id
	_interact_ring_btn.visible = true
	_interact_ring_btn.accent_color = Color(1.0, 0.36, 0.32) if it.kind == EBInteractable.Kind.ENEMY else Color(0.50, 0.88, 1.0)
	var local := screen_pos - _explore_root.global_position
	var center := local.clamp(Vector2(62, 140), _explore_root.size - Vector2(62, 94))
	# Both the action and its caption must clear the independently tappable scout.
	if can_scout and center.x + _interact_lbl.size.x * 0.5 >= _btn_scout.position.x:
		center.y = minf(center.y, _btn_scout.position.y - 94.0)
	_interact_ring_btn.position = center - _interact_ring_btn.size * 0.5
	_interact_lbl.visible = true
	_interact_lbl.text = it.label_zh
	_interact_lbl.position = Vector2(clampf(center.x - _interact_lbl.size.x * 0.5, 8.0, _explore_root.size.x - _interact_lbl.size.x - 8), center.y + 52.0)

func show_callout(text: String, col: Color = Color(1.0, 0.90, 0.45), dur: float = 1.15) -> void:
	if _cutscene_root.visible:
		return
	_callout_lbl.text = text
	_callout_lbl.add_theme_color_override("font_color", col)
	_callout_lbl.visible = true
	_callout_timer = dur

func show_scout_info(enemy_def: Dictionary) -> void:
	_scout_id = enemy_def.id
	var el_id: int = int(enemy_def.get("element", EBTypes.Element.NONE))
	var resistances: Array = enemy_def.get("resistances", [])
	_scout_body.text = "%s   Lv.%d\n生命 %d      攻击 %d" % [
		str(enemy_def.get("name_zh", "")), int(enemy_def.get("level", 1)),
		int(enemy_def.get("max_hp", 0)), int(enemy_def.get("attack", 0)),
	]
	for child in _scout_effects.get_children():
		child.free()
	_scout_row("武器属性", [el_id])
	_scout_row("元素抗性", resistances)
	_scout_row("元素弱点", EBEnemyCatalog.weaknesses(enemy_def))
	_scout_panel.visible = true

func _scout_row(title: String, elements: Array) -> void:
	var label := _hint_label(title, 20)
	label.add_theme_color_override("font_color", Color("#c0cfe9"))
	_scout_effects.add_child(label)
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 30
	row.add_theme_constant_override("separation", 8)
	_scout_effects.add_child(row)
	if elements.is_empty():
		row.add_child(_hint_label("无", 20))
	for el in elements:
		row.add_child(Glyph.new(Glyph.Kind.ELEMENT, el))
		row.add_child(_hint_label(EBTypes.element_name_zh(el), 20))

func show_god_king_choice() -> void:
	_god_king_modal.visible = true

func hide_god_king_choice() -> void:
	_god_king_modal.visible = false

func loot_text(receipt: Dictionary) -> String:
	var parts := ["+%d G" % receipt.gold_gained]
	if receipt.bonus_bag > 0:
		parts[0] += "（含钱袋 %d）" % receipt.bonus_bag
	if receipt.potions_gained > 0:
		parts.append("药水 +%d" % receipt.potions_gained)
	if not receipt.dropped_item.is_empty():
		parts.append(EBItemCatalog.get_item(receipt.dropped_item).name_zh)
	elif receipt.get("item_pool_empty", false):
		parts.append("此处可掉落的装备均已拥有")
	return "   ·   ".join(parts)

func show_victory_summary(rewards: Dictionary, receipt: Dictionary, prog: EBProgression, new_cycle := false) -> void:
	_victory_title.text = "决斗胜利   ·   第 %d 轮回开启" % prog.bloodline if new_cycle else "决斗胜利"
	_victory_loot.text = loot_text(receipt)
	var share: int = receipt.share_per_slot
	_victory_xp.text = "基础 %d   +   战绩 %d    ·    共 %d 经验    ·    每件最多吸收 %d\n战绩明细（加成前）   盾防 %d    速胜 %d    魔法 %d    连击 %d" % [
		receipt.base_xp_earned, receipt.bonus_xp_earned, receipt.total_xp_pool, share,
		rewards.shield_bonus_xp, rewards.speed_bonus_xp, rewards.magic_bonus_xp, rewards.combo_bonus_xp]
	_reward_item = receipt.dropped_item
	if _reward_item.is_empty() and not receipt.newly_mastered.is_empty():
		_reward_item = receipt.newly_mastered[0]
	for child in _victory_items.get_children():
		child.free()
	for id in receipt.xp_by_item:
		var line := HBoxContainer.new()
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		line.add_theme_constant_override("separation", 18)
		_victory_items.add_child(line)
		line.add_child(GearArt.thumbnail(id, 62))
		var item := _hint_label(EBItemCatalog.get_item(id).name_zh, 22)
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.custom_minimum_size.x = 220
		line.add_child(item)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size.y = 10
		bar.max_value = prog.required_mastery_xp(id)
		bar.value = bar.max_value if prog.is_mastered(id) else int(prog.item_xp.get(id, 0))
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("#efc779") if prog.is_mastered(id) else Color("#78cdea")
		bar.add_theme_stylebox_override("fill", fill)
		line.add_child(bar)
		var amount := "+%d 经验" % receipt.xp_by_item[id]
		if receipt.newly_mastered.has(id):
			amount = "+%d   ·   精通 +%d 属性点" % [receipt.xp_by_item[id], EBProgression.POINTS_PER_MASTERY]
		elif prog.is_mastered(id):
			amount = "已精通   ·   不再获得经验"
			if _reward_item.is_empty():
				_reward_item = id
		var status := _hint_label(amount, 21)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		status.custom_minimum_size.x = 264
		status.add_theme_color_override("font_color", fill.bg_color)
		line.add_child(status)
	var level_up := "（升 %d 级）" % receipt.levels_gained if receipt.levels_gained > 0 else ""
	_victory_level.text = "角色经验  +%d    ·    Lv.%d %s    ·    距升级还差 %d" % [
		receipt.char_xp_gained, prog.level, level_up, prog.xp_for_next_level() - prog.char_xp]
	if receipt.char_xp_gained == 0 and share > 0:
		_victory_level.text = "角色经验 +0    ·    现装均已精通，换装后可继续获取经验"
		if prog.is_negative_bloodline():
			_victory_level.text = "角色经验 +0    ·    现装均已精通，负轮回期间无法换装"
	var alternative := prog.mastery_alternative()
	_victory_alternative.visible = not alternative.is_empty()
	if _victory_alternative.visible:
		var item := EBItemCatalog.get_item(alternative)
		var source := "背包已有" if prog.owned_items.has(alternative) else "铁匠铺 · %d G" % item.cost
		var verb := "比较" if item.slot == EBTypes.EquipSlot.RING else "试装"
		_victory_alternative.text = "%s%s\n%s" % [verb, item.name_zh, source]
	var sources := PackedStringArray()
	if receipt.mastery_points_gained:
		sources.append("装备精通 +%d" % receipt.mastery_points_gained)
	if receipt.level_points_gained:
		sources.append("升级 +%d" % receipt.level_points_gained)
	sources.append("可用属性点  %d" % prog.skill_points)
	_victory_body.text = "    ·    ".join(sources)
	_victory_stats.visible = prog.skill_points > 0
	_victory_panel.visible = true

func _hint_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 3)
	return label

func open_rune_pad(spells: Array) -> void:
	for child in _rune_guides.get_children():
		child.free()
	for sp in spells:
		var sid: int = int(sp["id"])
		var choice := HBoxContainer.new()
		choice.mouse_filter = Control.MOUSE_FILTER_IGNORE
		choice.add_theme_constant_override("separation", 10)
		choice.add_child(Glyph.new(Glyph.Kind.RUNE, sid, 64))
		var info := VBoxContainer.new()
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_theme_constant_override("separation", 0)
		choice.add_child(info)
		var title := _hint_label("%s %d级" % [EBTypes.spell_name_zh(sid), sp.get("level", 1)], 25)
		title.add_theme_color_override("font_color", Glyph.rune_color(sid).lightened(0.25))
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		info.add_child(title)
		var detail := _hint_label(Glyph.rune_effect(sid), 21)
		detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		info.add_child(detail)
		_rune_guides.add_child(choice)
	_rune_stroke.clear()
	_pen_time = 0.0
	_rune_finger = -1
	_rune_pad.visible = true
	_rune_pad.queue_redraw()

func close_rune_pad() -> void:
	_rune_pad.visible = false
	_rune_stroke.clear()
	_rune_finger = -1

func set_combat_pause_visible(show_pause: bool, settings: Dictionary = {}) -> void:
	_combat_pause_modal.visible = show_pause
	if show_pause:
		close_rune_pad()
		armory_menu.visible = false
		var training := practice_rate > 0.0
		_cp_title.text = "试战已暂停" if training else "战斗已暂停"
		if not practice_result.is_empty():
			_cp_title.text = practice_result
		_cp_resume.visible = practice_result.is_empty()
		_cp_restart.text = "再练一次" if training else "重新开始本场战斗"
		_cp_retreat.text = "返回图鉴" if training else "退出战斗，返回城堡"
		_cp_mute_btn.visible = not training
		if training:
			_cp_inv_btn.text = "切换至半速  0.5×" if practice_rate == 1.0 else "切换至常速  1×"
			return
		_cp_mute_btn.text = "声音：关闭" if bool(settings.get("muted", false)) else "声音：开启"
		_cp_inv_btn.text = "反转 Y 轴：开" if bool(settings.get("invert_y", false)) else "反转 Y 轴：关"

func is_any_overlay_open() -> bool:
	return armory_menu.visible or is_dialog_open()

func is_dialog_open() -> bool:
	return _combat_pause_modal.visible or _scout_panel.visible or _god_king_modal.visible or _victory_panel.visible

func set_joystick_visual(active: bool, origin: Vector2, cur: Vector2, sprinting: bool) -> void:
	_joy_active = active
	# Shift the drawing only. The first touch remains the movement origin,
	# so touching a corner never makes the player move before a drag.
	var margin := maxf(JOY_RIM + 2.0, EBInputRouter.JOY_MAX_RADIUS + JOY_KNOB)
	var bounds := _explore_root.get_global_rect().grow(-margin)
	_joy_origin = origin.clamp(bounds.position, bounds.end) if active and bounds.has_area() else origin
	_joy_pos = _joy_origin + (cur - origin)
	_joy_sprint = sprinting
	_joy_canvas.queue_redraw()

func _draw_joystick() -> void:
	if not _joy_active:
		return
	var rim_col := Color(1.0, 0.78, 0.36, 0.75) if _joy_sprint else Color(0.85, 0.90, 0.96, 0.45)
	_joy_canvas.draw_arc(_joy_origin, JOY_RIM, 0.0, TAU, 48, rim_col, 3.0)
	_joy_canvas.draw_circle(_joy_pos, JOY_KNOB, Color(0.95, 0.88, 0.72, 0.55))

func _draw_rune_pad() -> void:
	# Keep the windup visible: time still advances underneath the stroke.
	_rune_pad.draw_rect(Rect2(Vector2.ZERO, _rune_pad.size), Color(0.02, 0.04, 0.09, 0.24), true)
	if _rune_stroke.is_empty():
		return
	if _rune_stroke.size() >= 2:
		_rune_pad.draw_polyline(_rune_stroke, Color(0.13, 0.49, 1.0, 0.18), 36.0, true)
		_rune_pad.draw_polyline(_rune_stroke, Color(0.21, 0.71, 1.0, 0.40), 19.0, true)
		_rune_pad.draw_polyline(_rune_stroke, Color(0.45, 0.88, 1.0, 0.98), 10.0, true)
		_rune_pad.draw_polyline(_rune_stroke, Color.WHITE, 4.0, true)
	var nib := _rune_stroke[-1]
	for i in 5:
		_rune_pad.draw_circle(nib, 13.0 + 6.0 * i, Color(0.35, 0.80, 1.0, 0.24 - 0.043 * i))
	for i in 9:
		var u := fposmod(_pen_time * 2.8 + i * 0.42, 1.0)
		var dir := Vector2.from_angle(i * 2.4 + 0.48 * _pen_time)
		_rune_pad.draw_circle(nib + dir * (14.0 + u * 40.0), 3.3 - 2.0 * u, Color(0.78, 0.96, 1, 1.0 - u))
	_rune_pad.draw_circle(nib, 8.0, Color.WHITE, true, -1.0, true)

func _on_rune_pad_input(event: InputEvent) -> void:
	if not _rune_pad.visible or is_any_overlay_open() or not can_process():
		return
	var is_touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	if not is_touch and not (event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)):
		return
	var finger: int = event.index if is_touch else -2
	if event is InputEventScreenDrag or event is InputEventMouseMotion:
		if finger == _rune_finger:
			_rune_stroke.append(event.position)
	elif event.is_pressed() and _rune_finger == -1:
		_rune_finger = finger
		_rune_stroke = PackedVector2Array([event.position])
	elif not event.is_pressed() and finger == _rune_finger:
		_rune_finger = -1
		if not event.is_canceled():
			rune_stroke_completed.emit(_rune_stroke.duplicate())
		_rune_stroke.clear()
	_rune_pad.queue_redraw()

func _process(delta: float) -> void:
	if _rune_pad.visible and _rune_finger != -1:
		_pen_time += delta
		_rune_pad.queue_redraw()
	if _hit_left > 0.0:
		_hit_left -= delta
		_hit_result.visible = _hit_left > 0.0
	if _callout_timer > 0.0:
		_callout_timer -= delta
		if _callout_timer <= 0.0:
			_callout_lbl.visible = false
