class_name EBGameHud
extends CanvasLayer

## 1:1 Authentic Infinity Blade I Landscape HUD — Pure Forged-Metallic Icons!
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
signal shield_down
signal shield_up
signal super_pressed
signal magic_pressed
signal clash_tapped
signal stab_tapped
signal fast_forward_pressed
signal interact_tapped(interact_id: String)
signal scout_tapped
signal menu_toggled
signal restart_battle_pressed
signal god_king_choice(join_him: bool)
signal equip_item_requested(item_id: String)
signal buy_item_requested(item_id: String)
signal stat_point_requested(stat_key: String)
signal restat_requested
signal master_now_requested(item_id: String)
signal rune_stroke_completed(pts: PackedVector2Array)

var _combat_root: Control
var _explore_root: Control
var _cutscene_root: Control
var _top_bar: Control
var _menu_panel: Control
var _scout_panel: Control
var _god_king_modal: Control
var _victory_panel: Control

# Top bars
var _p_hp_bg: ColorRect
var _p_hp_fill: ColorRect
var _p_hp_lbl: Label
var _p_meta_lbl: Label
var _e_hp_box: Control
var _e_hp_fill: ColorRect
var _e_hp_lbl: Label
var _e_name_lbl: Label
var _e_stun_lbl: Label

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

# Exploration pulsing target ring & compact label
var _interact_ring_btn: EBIbIconButton
var _interact_lbl: Label
var _active_interact_id: String = ""
var _explore_hint: Label
var _gold_lbl: Label

# Floating combat callout (PARRY BREAK!! / HUGE HIT! / ULTRA HIT!)
var _callout_lbl: Label
var _callout_timer: float = 0.0

# Real-time translucent hand-drawn magic rune pad
var _rune_pad: Control
var _rune_hint_lbl: Label
var _rune_stroke: PackedVector2Array = PackedVector2Array()
var _rune_drawing: bool = false

# Virtual joystick visual overlay
var _joy_canvas: Control
var _joy_active: bool = false
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_pos: Vector2 = Vector2.ZERO
var _joy_sprint: bool = false

# Dynamic menu content + live 3D rotating item showcase!
var _menu_body: VBoxContainer
var _menu_tab: String = "equip"
var _shop_slot_filter: int = EBTypes.EquipSlot.WEAPON
var _item_preview: EBItemPreview3D
var _preview_lbl: Label
var _last_prog_ref: EBProgression = null
var _scout_body: Label
var _victory_body: Label

func _ready() -> void:
	layer = 10
	_build_ui()

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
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

	_btn_ff = _make_icon(EBIbIconButton.IconKind.FAST_FORWARD, Vector2(96, 96))
	_btn_ff.anchor_left = 1.0
	_btn_ff.anchor_right = 1.0
	_btn_ff.anchor_top = 1.0
	_btn_ff.anchor_bottom = 1.0
	_btn_ff.offset_left = -132
	_btn_ff.offset_right = -36
	_btn_ff.offset_top = -104
	_btn_ff.offset_bottom = -8
	_btn_ff.icon_pressed.connect(func(): fast_forward_pressed.emit())
	_cutscene_root.add_child(_btn_ff)

	# Virtual Joystick Visual Layer
	_joy_canvas = Control.new()
	_joy_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_joy_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_canvas.draw.connect(_draw_joystick)
	root.add_child(_joy_canvas)

	# ===================== TOP STATUS BAR (1:1 IB1) =====================
	_top_bar = Control.new()
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.custom_minimum_size = Vector2(0, 120)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_top_bar)

	# Top-Left: Player Carved Steel HP Bar
	var p_frame := Panel.new()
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
	_e_stun_lbl.size = Vector2(560, 28)
	_e_stun_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_e_stun_lbl.add_theme_font_size_override("font_size", 22)
	_e_stun_lbl.add_theme_color_override("font_color", Color(0.55, 0.94, 1.0))
	_e_stun_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_e_stun_lbl.add_theme_constant_override("outline_size", 4)
	_e_stun_lbl.visible = false
	_e_hp_box.add_child(_e_stun_lbl)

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

	# Authentic IB1 Pulsing Concentric Target Ring overlaid on world interactable!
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

	# Authentic IB1 Bottom-Right "!" Enemy Scout Medallion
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
	_explore_hint.text = "左摇杆/WASD 自由探索  ·  右半屏拖动转视角  ·  点击脉冲光环交互/决斗"
	_explore_root.add_child(_explore_hint)

	# ===================== COMBAT LAYER (1:1 IB1 PURE ICONS!) =====================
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
	_btn_shield.icon_down.connect(func(): shield_down.emit())
	_btn_shield.icon_up.connect(func(): shield_up.emit())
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
	_btn_clash.anchor_top = 0.5
	_btn_clash.anchor_bottom = 0.5
	_btn_clash.offset_left = -85
	_btn_clash.offset_right = 85
	_btn_clash.offset_top = -85
	_btn_clash.offset_bottom = 85
	_btn_clash.visible = false
	_btn_clash.icon_pressed.connect(func(): clash_tapped.emit())
	_combat_root.add_child(_btn_clash)

	_btn_stab = _make_icon(EBIbIconButton.IconKind.STAB_RETICLE, Vector2(150, 150))
	_btn_stab.anchor_left = 0.58
	_btn_stab.anchor_right = 0.58
	_btn_stab.anchor_top = 0.44
	_btn_stab.anchor_bottom = 0.44
	_btn_stab.offset_left = -75
	_btn_stab.offset_right = 75
	_btn_stab.offset_top = -75
	_btn_stab.offset_bottom = 75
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

	_rune_hint_lbl = Label.new()
	_rune_hint_lbl.anchor_left = 0.15
	_rune_hint_lbl.anchor_right = 0.85
	_rune_hint_lbl.anchor_top = 0.15
	_rune_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rune_hint_lbl.add_theme_font_size_override("font_size", 26)
	_rune_hint_lbl.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0))
	_rune_hint_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_rune_hint_lbl.add_theme_constant_override("outline_size", 5)
	_rune_pad.add_child(_rune_hint_lbl)

	# ===================== MODALS & OVERLAYS =====================
	_build_scout_panel(root)
	_build_god_king_modal(root)
	_build_victory_panel(root)
	_build_menu_panel(root)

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
	_scout_panel = _make_modal_box(root, Vector2(540, 320))
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 14)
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
	var close := _make_text_btn("关闭", Vector2(180, 48), Color(0.28, 0.30, 0.38))
	close.pressed.connect(func(): _scout_panel.visible = false)
	vb.add_child(close)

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
	var b_kneel := _make_text_btn("跪地效忠（隐藏结局 / 负轮回）", Vector2(300, 62), Color(0.45, 0.32, 0.14))
	b_kneel.pressed.connect(func():
		_god_king_modal.visible = false
		god_king_choice.emit(true)
	)
	var b_fight := _make_text_btn("紧握长剑 · 决战到底！", Vector2(280, 62), Color(0.62, 0.16, 0.18))
	b_fight.pressed.connect(func():
		_god_king_modal.visible = false
		god_king_choice.emit(false)
	)
	hb.add_child(b_kneel)
	hb.add_child(b_fight)

func _build_victory_panel(root: Control) -> void:
	_victory_panel = _make_modal_box(root, Vector2(620, 420))
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 14)
	_victory_panel.add_child(vb)
	var title := Label.new()
	title.text = "决斗胜利 · 战利品结算"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.40))
	vb.add_child(title)
	_victory_body = Label.new()
	_victory_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_victory_body.add_theme_font_size_override("font_size", 20)
	vb.add_child(_victory_body)
	var ok := _make_text_btn("继续探索城堡", Vector2(240, 56), Color(0.24, 0.42, 0.28))
	ok.pressed.connect(func(): _victory_panel.visible = false)
	vb.add_child(ok)

func _build_menu_panel(root: Control) -> void:
	_menu_panel = _make_modal_box(root, Vector2(1140, 720))
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 12)
	_menu_panel.add_child(vb)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 14)
	vb.add_child(top_row)
	for tab_def in [["equip", "装备库"], ["shop", "铁匠铺"], ["stats", "属性与洗点"], ["sys", "系统与选项"]]:
		var tb := _make_text_btn(tab_def[1], Vector2(190, 48), Color(0.22, 0.26, 0.36))
		var key: String = tab_def[0]
		tb.pressed.connect(func():
			_menu_tab = key
			menu_toggled.emit()
			menu_toggled.emit()
		)
		top_row.add_child(tb)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(spacer)
	var b_restart := _make_text_btn("重开本场战斗", Vector2(180, 48), Color(0.55, 0.24, 0.16))
	b_restart.pressed.connect(func():
		_menu_panel.visible = false
		restart_battle_pressed.emit()
	)
	top_row.add_child(b_restart)
	var b_close := _make_text_btn("返回", Vector2(110, 48), Color(0.32, 0.16, 0.18))
	b_close.pressed.connect(func(): _menu_panel.visible = false)
	top_row.add_child(b_close)

	var content_row := HBoxContainer.new()
	content_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_row.add_theme_constant_override("separation", 18)
	vb.add_child(content_row)

	# Left Live 3D Rotating Armory Showcase!
	var prev_col := VBoxContainer.new()
	prev_col.custom_minimum_size = Vector2(280, 0)
	prev_col.add_theme_constant_override("separation", 10)
	content_row.add_child(prev_col)
	_item_preview = EBItemPreview3D.new()
	_item_preview.custom_minimum_size = Vector2(276, 300)
	prev_col.add_child(_item_preview)
	_preview_lbl = Label.new()
	_preview_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_lbl.add_theme_font_size_override("font_size", 18)
	_preview_lbl.add_theme_color_override("font_color", Color(0.95, 0.88, 0.65))
	prev_col.add_child(_preview_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_row.add_child(scroll)
	_menu_body = VBoxContainer.new()
	_menu_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_menu_body)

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
	_combat_root.visible = in_combat
	_e_hp_box.visible = in_combat
	_explore_root.visible = not in_combat
	_gold_lbl.visible = not in_combat
	if not in_combat:
		_btn_clash.visible = false
		_btn_stab.visible = false
		_rune_pad.visible = false
		_cutscene_root.visible = false

func set_cutscene_active(active: bool, caption: String = "") -> void:
	_cutscene_root.visible = active
	_cutscene_caption.text = caption
	# Hide combat buttons during cinematic 2/3 HP, 1/3 HP & Death Execution cut-ins
	_btn_dodge_l.visible = not active
	_btn_dodge_r.visible = not active
	_btn_shield.visible = not active
	_btn_super.visible = not active
	_btn_magic.visible = not active

func get_shield_rect() -> Rect2:
	return _btn_shield.get_global_rect() if _btn_shield != null else Rect2()

func update_explore_status(prog: EBProgression) -> void:
	var eff := prog.get_effective_stats()
	var max_hp: int = int(eff["max_hp"])
	_p_hp_fill.size.x = 552.0
	_p_hp_fill.color = Color(0.18, 0.72, 0.36)
	_p_hp_lbl.text = "%d / %d" % [prog.current_hp, max_hp]
	_p_meta_lbl.text = "Lv.%d · 第 %d 轮回 · 攻击 %d · 盾 %d" % [prog.level, prog.bloodline, int(eff["attack"]), int(eff["shield"])]
	_gold_lbl.text = "%d G" % prog.gold

func update_combat_status(eng: EBCombatEngine, prog: EBProgression) -> void:
	var pr := clampf(float(eng.player_hp) / float(maxi(1, eng.player_max_hp)), 0.0, 1.0)
	_p_hp_fill.size.x = 552.0 * pr
	_p_hp_fill.color = Color(0.18, 0.72, 0.36) if pr > 0.35 else Color(0.86, 0.22, 0.18)
	_p_hp_lbl.text = "%d / %d" % [eng.player_hp, eng.player_max_hp]
	_p_meta_lbl.text = "Lv.%d · 第 %d 轮回" % [prog.level, prog.bloodline]

	var er := clampf(float(eng.enemy_hp) / float(maxi(1, eng.enemy_max_hp)), 0.0, 1.0)
	_e_hp_fill.size.x = 552.0 * er
	_e_hp_lbl.text = "%d / %d" % [eng.enemy_hp, eng.enemy_max_hp]
	_e_name_lbl.text = "%s  Lv.%d  [P%d]" % [str(eng.enemy.get("name_zh", "泰坦")), int(eng.enemy.get("level", 1)), eng.enemy_stage]

	# Enemy Stunned Dizzy Indicator
	if eng.phase == EBTypes.CombatPhase.BREAK_WINDOW:
		_e_stun_lbl.visible = true
		_e_stun_lbl.text = "✦ 破防硬直 %.1fs ✦" % maxf(0.0, eng.phase_timer)
	else:
		_e_stun_lbl.visible = false

	# Update forged metallic icon states (ZERO text clutter!)
	_btn_shield.counter_value = eng.player_shield_hp
	_btn_shield.is_cracked = eng.player_shield_hp <= 0

	_btn_super.charge_ratio = eng.super_charge / 100.0
	_btn_super.is_ready = eng.super_charge >= 100.0

	_btn_magic.charge_ratio = eng.magic_charge / 100.0
	_btn_magic.is_ready = eng.magic_charge >= 100.0 and not eng.player_spells.is_empty()

	_btn_clash.visible = eng.phase == EBTypes.CombatPhase.CLASH_QTE
	if _btn_clash.visible:
		_btn_clash.charge_ratio = float(eng.clash_taps) / float(EBCombatEngine.CLASH_TAPS_NEEDED)

	_btn_stab.visible = eng.phase == EBTypes.CombatPhase.STAB_QTE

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
	_interact_ring_btn.position = screen_pos - _interact_ring_btn.size * 0.5
	_interact_lbl.visible = true
	_interact_lbl.text = it.label_zh
	_interact_lbl.position = Vector2(screen_pos.x - _interact_lbl.size.x * 0.5, screen_pos.y + 52.0)

func show_callout(text: String, col: Color = Color(1.0, 0.90, 0.45), dur: float = 1.15) -> void:
	_callout_lbl.text = text
	_callout_lbl.add_theme_color_override("font_color", col)
	_callout_lbl.visible = true
	_callout_timer = dur

func show_scout_info(enemy_def: Dictionary) -> void:
	var el_id: int = int(enemy_def.get("element", EBTypes.Element.NONE))
	var res_names: Array[String] = []
	for r in enemy_def.get("resistances", []):
		res_names.append(EBTypes.element_name_zh(int(r)))
	var res_str := "无抗性" if res_names.is_empty() else "、".join(res_names)
	_scout_body.text = "目标：%s (Lv.%d)\n生命：%d   攻击：%d\n武器属性：%s\n元素抗性：%s\n战斗阶段：3 阶段（2/3血 与 1/3血 触发过场切入与狂暴后撤）" % [
		str(enemy_def.get("name_zh", "")), int(enemy_def.get("level", 1)),
		int(enemy_def.get("max_hp", 0)), int(enemy_def.get("attack", 0)),
		EBTypes.element_name_zh(el_id), res_str,
	]
	_scout_panel.visible = true

func show_god_king_choice() -> void:
	_god_king_modal.visible = true

func show_victory_summary(rewards: Dictionary, prog: EBProgression) -> void:
	_victory_body.text = (
		"基础经验：+%d   盾牌奖励：+%d   速度奖励：+%d\n"
		+ "魔法奖励：+%d   连击奖励：+%d\n"
		+ "战利品金币：+%d G   （当前金币：%d G）\n"
		+ "角色等级：Lv.%d   可用属性点：%d"
	) % [
		int(rewards.get("base_xp", 0)), int(rewards.get("shield_bonus_xp", 0)),
		int(rewards.get("speed_bonus_xp", 0)), int(rewards.get("magic_bonus_xp", 0)),
		int(rewards.get("combo_bonus_xp", 0)), int(rewards.get("base_gold", 0)),
		prog.gold, prog.level, prog.unspent_stat_points,
	]
	_victory_panel.visible = true

func _rune_glyph_hint(sid: int) -> String:
	match sid:
		EBTypes.SpellId.FIRE: return "○ 圆"
		EBTypes.SpellId.ICE: return "┐ 折角"
		EBTypes.SpellId.SHOCK: return "⚡ 闪电"
		EBTypes.SpellId.POISON: return "∞ 沙漏"
		EBTypes.SpellId.HEAL: return "U 开口向上"
		EBTypes.SpellId.SHIELD: return "∩ 开口向下"
		EBTypes.SpellId.DARK: return "V 字"
		EBTypes.SpellId.LIGHT: return "A 字"
	return "?"

func open_rune_pad(spells: Array) -> void:
	var hints: Array[String] = []
	for sp in spells:
		var sid: int = int(sp["id"])
		hints.append("%s (%s)" % [EBTypes.spell_name_zh(sid), _rune_glyph_hint(sid)])
	_rune_hint_lbl.text = "实时一笔画释放魔法（受击会打断！）：\n" + "   |   ".join(hints)
	_rune_stroke.clear()
	_rune_drawing = false
	_rune_pad.visible = true
	_rune_pad.queue_redraw()

func close_rune_pad() -> void:
	_rune_pad.visible = false
	_rune_stroke.clear()
	_rune_drawing = false

func toggle_menu(prog: EBProgression) -> void:
	_menu_panel.visible = not _menu_panel.visible
	if _menu_panel.visible:
		refresh_menu(prog)

func refresh_menu(prog: EBProgression) -> void:
	_last_prog_ref = prog
	for c in _menu_body.get_children():
		c.queue_free()
	var w_eq: String = str(prog.equipped.get(EBTypes.EquipSlot.WEAPON, "wpn_oathborn"))
	if _item_preview != null:
		_item_preview.show_item(w_eq)
		var w_it := EBItemCatalog.get_item(w_eq)
		_preview_lbl.text = "%s\n%s" % [str(w_it.get("name_zh", "")), _stat_desc(w_it)]

	if _menu_tab == "equip":
		var eff := prog.get_effective_stats()
		var hdr := Label.new()
		hdr.text = "当前穿戴  |  攻击 %d  |  护盾 %d  |  最大生命 %d  |  魔法 %d" % [
			int(eff["attack"]), int(eff["shield"]), int(eff["max_hp"]), int(eff["magic"])
		]
		hdr.add_theme_font_size_override("font_size", 21)
		hdr.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
		_menu_body.add_child(hdr)
		for iid in prog.owned_items:
			var item: Dictionary = EBItemCatalog.get_item(iid)
			if item.is_empty():
				continue
			var mastered: bool = prog.is_mastered(iid)
			var is_eq: bool = _is_equipped(prog, iid)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var l := Label.new()
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.add_theme_font_size_override("font_size", 18)
			var xp_str := "★已精通" if mastered else "XP %d/%d" % [int(prog.item_xp.get(iid, 0)), prog.required_mastery_xp(iid)]
			l.text = "%s%s  (%s)  [%s]" % ["[已装备] " if is_eq else "", item["name_zh"], _stat_desc(item), xp_str]
			row.add_child(l)
			var bp := _make_text_btn("3D预览", Vector2(90, 40), Color(0.24, 0.30, 0.44))
			var cap_p: String = iid
			bp.pressed.connect(func():
				_item_preview.show_item(cap_p)
				var pi := EBItemCatalog.get_item(cap_p)
				_preview_lbl.text = "%s\n%s" % [str(pi.get("name_zh", "")), _stat_desc(pi)]
			)
			row.add_child(bp)
			if not is_eq:
				var be := _make_text_btn("装备", Vector2(88, 40), Color(0.24, 0.44, 0.30))
				var cap_id: String = iid
				be.pressed.connect(func(): equip_item_requested.emit(cap_id))
				row.add_child(be)
			if not mastered:
				var cost := prog.instant_master_cost(iid)
				var bm := _make_text_btn("^ 精通(%dG)" % cost, Vector2(140, 40), Color(0.46, 0.36, 0.16))
				var cap_id2: String = iid
				bm.pressed.connect(func(): master_now_requested.emit(cap_id2))
				row.add_child(bm)
			_menu_body.add_child(row)
	elif _menu_tab == "shop":
		var hdr := Label.new()
		hdr.text = "城堡铁匠铺（146 件全图鉴）  |  持有金币：%d G" % prog.gold
		hdr.add_theme_font_size_override("font_size", 21)
		hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.40))
		_menu_body.add_child(hdr)
		var slot_bar := HBoxContainer.new()
		slot_bar.add_theme_constant_override("separation", 8)
		for sd in [
			[EBTypes.EquipSlot.WEAPON, "武器(54)"],
			[EBTypes.EquipSlot.SHIELD, "盾牌(29)"],
			[EBTypes.EquipSlot.HELM, "头盔(31)"],
			[EBTypes.EquipSlot.ARMOR, "盔甲(9)"],
			[EBTypes.EquipSlot.RING, "戒指(23)"],
		]:
			var sb := _make_text_btn(sd[1], Vector2(120, 40), Color(0.38, 0.30, 0.18) if _shop_slot_filter == int(sd[0]) else Color(0.18, 0.22, 0.30))
			var s_id: int = int(sd[0])
			sb.pressed.connect(func():
				_shop_slot_filter = s_id
				if _last_prog_ref != null:
					refresh_menu(_last_prog_ref)
			)
			slot_bar.add_child(sb)
		_menu_body.add_child(slot_bar)
		for item in EBItemCatalog.items_by_slot(_shop_slot_filter):
			var iid: String = item["id"]
			if prog.owned_items.has(iid) or int(item.get("cost", 0)) <= 0:
				continue
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var l := Label.new()
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.add_theme_font_size_override("font_size", 18)
			l.text = "%s  —  %s  |  %d G" % [item["name_zh"], _stat_desc(item), int(item["cost"])]
			row.add_child(l)
			var bp := _make_text_btn("3D", Vector2(64, 40), Color(0.24, 0.30, 0.44))
			var cap_p: String = iid
			bp.pressed.connect(func():
				_item_preview.show_item(cap_p)
				var pi := EBItemCatalog.get_item(cap_p)
				_preview_lbl.text = "%s\n%s\n%d G" % [str(pi.get("name_zh", "")), _stat_desc(pi), int(pi.get("cost", 0))]
			)
			row.add_child(bp)
			var bb := _make_text_btn("购买", Vector2(96, 40), Color(0.32, 0.44, 0.22))
			bb.disabled = prog.gold < int(item["cost"]) or not prog.is_item_purchasable(iid)
			var cap_id: String = iid
			bb.pressed.connect(func(): buy_item_requested.emit(cap_id))
			row.add_child(bb)
			_menu_body.add_child(row)
	elif _menu_tab == "stats":
		var hdr := Label.new()
		hdr.text = "角色属性加点（可用点数：%d）" % prog.unspent_stat_points
		hdr.add_theme_font_size_override("font_size", 24)
		hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
		_menu_body.add_child(hdr)
		for sdef in [
			["health", "生命 Health (+60 HP/点)", prog.stat_health],
			["attack", "攻击 Attack (+2 攻击/点)", prog.stat_attack],
			["shield", "盾牌 Shield (+1 盾牌耐久/点)", prog.stat_shield],
			["magic", "魔法 Magic (+法强与充能速度)", prog.stat_magic],
		]:
			var row := HBoxContainer.new()
			var l := Label.new()
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.add_theme_font_size_override("font_size", 21)
			l.text = "%s：当前 %d" % [sdef[1], int(sdef[2])]
			row.add_child(l)
			var bp := _make_text_btn("+1", Vector2(90, 44), Color(0.24, 0.44, 0.28))
			bp.disabled = prog.unspent_stat_points <= 0
			var sk: String = sdef[0]
			bp.pressed.connect(func(): stat_point_requested.emit(sk))
			row.add_child(bp)
			_menu_body.add_child(row)
		var br := _make_text_btn("免费洗点（重置全部属性点）", Vector2(300, 50), Color(0.42, 0.26, 0.16))
		br.pressed.connect(func(): restat_requested.emit())
		_menu_body.add_child(br)
	else:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 20)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.text = "EndlessBlade（永劫之刃）— 1:1 致敬无尽之剑 I 开源免费非商用项目\n\n操作提示：\n• 探索：左半屏虚拟摇杆 / WASD 自由行走与冲刺，右半屏 / 鼠标拖动自由环视\n• 战斗：沿来刀方向划屏触发招架弹反（PARRY BREAK!!）与拼刀/突刺\n• 敌人血量每降到 2/3 与 1/3 时触发电影级过场切入动画与后撤狂暴连段（可点右下 >> 快进）\n• 所有 3D 模型、纹理与音效均为 100% CC0 公共领域素材"
		_menu_body.add_child(l)

func _is_equipped(prog: EBProgression, iid: String) -> bool:
	for k in prog.equipped.keys():
		if str(prog.equipped[k]) == iid:
			return true
	return false

func _stat_desc(item: Dictionary) -> String:
	var parts: Array[String] = []
	if int(item.get("attack", 0)) > 0: parts.append("攻+%d" % int(item["attack"]))
	if int(item.get("shield", 0)) > 0: parts.append("盾+%d" % int(item["shield"]))
	if int(item.get("health", 0)) > 0: parts.append("血+%d" % int(item["health"]))
	if int(item.get("magic", 0)) > 0: parts.append("魔+%d" % int(item["magic"]))
	if int(item.get("element", 0)) > 0: parts.append(EBTypes.element_name_zh(int(item["element"])))
	return " ".join(parts)

func set_joystick_visual(active: bool, origin: Vector2, cur: Vector2, sprinting: bool) -> void:
	_joy_active = active
	_joy_origin = origin
	_joy_pos = cur
	_joy_sprint = sprinting
	_joy_canvas.queue_redraw()

func _draw_joystick() -> void:
	if not _joy_active:
		return
	var rim_col := Color(1.0, 0.78, 0.36, 0.75) if _joy_sprint else Color(0.85, 0.90, 0.96, 0.45)
	_joy_canvas.draw_arc(_joy_origin, 110.0, 0.0, TAU, 48, rim_col, 3.0)
	_joy_canvas.draw_circle(_joy_pos, 38.0, Color(0.95, 0.88, 0.72, 0.55))

func _draw_rune_pad() -> void:
	_rune_pad.draw_rect(Rect2(Vector2.ZERO, _rune_pad.size), Color(0.03, 0.05, 0.12, 0.50), true)
	if _rune_stroke.size() >= 2:
		_rune_pad.draw_polyline(_rune_stroke, Color(0.45, 0.88, 1.0, 0.95), 9.0, true)
		_rune_pad.draw_polyline(_rune_stroke, Color(1.0, 1.0, 1.0, 0.92), 3.5, true)

func _on_rune_pad_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_rune_drawing = true
			_rune_stroke = PackedVector2Array([st.position])
		elif _rune_drawing:
			_rune_drawing = false
			rune_stroke_completed.emit(_rune_stroke.duplicate())
		_rune_pad.queue_redraw()
	elif event is InputEventScreenDrag and _rune_drawing:
		_rune_stroke.append((event as InputEventScreenDrag).position)
		_rune_pad.queue_redraw()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_rune_drawing = true
			_rune_stroke = PackedVector2Array([mb.position])
		elif _rune_drawing:
			_rune_drawing = false
			rune_stroke_completed.emit(_rune_stroke.duplicate())
		_rune_pad.queue_redraw()
	elif event is InputEventMouseMotion and _rune_drawing:
		_rune_stroke.append((event as InputEventMouseMotion).position)
		_rune_pad.queue_redraw()

func _process(delta: float) -> void:
	if _callout_timer > 0.0:
		_callout_timer -= delta
		if _callout_timer <= 0.0:
			_callout_lbl.visible = false
