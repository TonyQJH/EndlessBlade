class_name EBGameHud
extends CanvasLayer

## 1:1 Infinity Blade I Landscape HUD + Proximity Pulsing Interactable Overlay
## + Floating Virtual Joystick + Scout (!) Card + Real-time Hand-Drawn Magic Rune Pad
## + Pause / Character / Shop / Bloodline Menu!

signal interact_clicked(interactable: EBInteractable)
signal dodge_pressed(side: int)
signal dodge_released()
signal block_changed(active: bool, finger: int, pos: Vector2)
signal super_clicked()
signal magic_clicked()
signal pause_clicked()
signal potion_clicked()
signal clash_tapped()
signal stab_tapped()
signal god_king_choice_selected(join_him: bool)
signal restart_battle_clicked()
signal resume_clicked()
signal stat_upgrade_clicked(stat_key: String)
signal equip_or_buy_clicked(item_id: String)
signal restart_bl1_clicked()

var _root: Control
var _overlay_draw: Control # Draws floating joystick, pulsing IB1 rings, swipe arc & rune ink!

# Top HUD bars
var _top_bar: Control
var _p_hp_bar: ProgressBar
var _p_hp_lbl: Label
var _e_hp_bar: ProgressBar
var _e_hp_lbl: Label
var _e_panel: Control
var _bloodline_lbl: Label
var _gold_lbl: Label
var _pause_btn: Button

# Combat buttons (exact IB1 landscape positions)
var _combat_ui: Control
var _dodge_l_btn: Button
var _dodge_r_btn: Button
var _shield_btn: Button
var _super_btn: Button
var _magic_btn: Button
var _feedback_lbl: Label
var _clash_btn: Button
var _stab_btn: Button
var _rune_hint_lbl: Label
var _hurt_flash: ColorRect

# Explore HUD
var _explore_ui: Control
var _potion_btn: Button
var _scout_btn: Button
var _scout_card: PanelContainer
var _scout_lbl: Label
var _toast_lbl: Label

# Modal panels (God King offer, Pause/Character/Store)
var _choice_modal: PanelContainer
var _pause_modal: PanelContainer
var _pause_content: VBoxContainer

# Render state for custom 2D drawing
var _input_router: EBInputRouter = null
var _camera: Camera3D = null
var _interactables: Array[EBInteractable] = []
var _player_pos: Vector3 = Vector3.ZERO
var _in_combat: bool = false
var _rune_mode: bool = false
var _swipe_preview: PackedVector2Array = PackedVector2Array()
var _rune_preview: PackedVector2Array = PackedVector2Array()
var _ring_hit_areas: Array[Dictionary] = [] # [{rect: Rect2, item: EBInteractable}]
var _nearby_enemy: EBInteractable = null
var _pulse_clock: float = 0.0
var _feedback_timer: float = 0.0
var _toast_timer: float = 0.0
var _hurt_alpha: float = 0.0

func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_hurt_flash = ColorRect.new()
	_hurt_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt_flash.color = Color(0.85, 0.06, 0.08, 0.0)
	_hurt_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hurt_flash)

	# Custom 2D canvas for IB1 pulsing circles, floating joystick, blade swipe arc & magic rune ink
	_overlay_draw = _HudCanvas.new(self)
	_overlay_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_overlay_draw)

	_build_top_bar()
	_build_explore_ui()
	_build_combat_ui()
	_build_choice_modal()
	_build_pause_modal()

func bind_world(router: EBInputRouter, cam: Camera3D) -> void:
	_input_router = router
	_camera = cam

func set_combat_mode(active: bool) -> void:
	_in_combat = active
	_combat_ui.visible = active
	_e_panel.visible = active
	_explore_ui.visible = not active
	_scout_card.visible = false
	_clash_btn.visible = false
	_stab_btn.visible = false
	if not active:
		_rune_mode = false
		_rune_hint_lbl.visible = false
		_swipe_preview.clear()
		_rune_preview.clear()

func set_rune_mode(active: bool, spells: Array) -> void:
	_rune_mode = active
	_rune_hint_lbl.visible = active
	if active:
		var hints: PackedStringArray = PackedStringArray()
		for sp in spells:
			hints.append(_spell_hint(int(sp["id"]), int(sp["level"])))
		_rune_hint_lbl.text = "✨ 在屏幕上画出魔法符文： " + "   |   ".join(hints)
	else:
		_rune_preview.clear()

func set_swipe_preview(pts: PackedVector2Array) -> void:
	_swipe_preview = pts

func set_rune_preview(pts: PackedVector2Array) -> void:
	_rune_preview = pts

func show_feedback(text: String, color: Color = Color(1.0, 0.88, 0.42), dur: float = 1.15) -> void:
	_feedback_lbl.text = text
	_feedback_lbl.add_theme_color_override("font_color", color)
	_feedback_lbl.visible = true
	_feedback_timer = dur

func show_toast(text: String, dur: float = 2.6) -> void:
	_toast_lbl.text = text
	_toast_lbl.visible = true
	_toast_timer = dur

func flash_hurt() -> void:
	_hurt_alpha = 0.42

func set_clash_visible(vis: bool, taps: int = 0, needed: int = 8) -> void:
	_clash_btn.visible = vis
	if vis:
		_clash_btn.text = "⚔️ 拼刀狂点！ (%d/%d)" % [taps, needed]

func set_stab_visible(vis: bool, left: int = 0) -> void:
	_stab_btn.visible = vis
	if vis:
		_stab_btn.text = "🎯 弱点突刺! (×%d)" % left

func show_god_king_choice(vis: bool) -> void:
	_choice_modal.visible = vis

func update_explore_state(prog: EBProgression, player_pos: Vector3, list: Array[EBInteractable]) -> void:
	_player_pos = player_pos
	_interactables = list
	var eff: Dictionary = prog.get_effective_stats()
	_p_hp_bar.max_value = int(eff["max_hp"])
	_p_hp_bar.value = int(eff["hp"])
	_p_hp_lbl.text = "Lv.%d  HP %d / %d" % [prog.level, int(eff["hp"]), int(eff["max_hp"])]
	var bl_txt: String = "血脉轮回 %d" % prog.bloodline if prog.bloodline >= 0 else "负轮回 %d (黑暗神装)" % prog.bloodline
	if prog.ng_plus_level > 0:
		bl_txt += " · NG+%d" % prog.ng_plus_level
	_bloodline_lbl.text = bl_txt
	_gold_lbl.text = "💰 %d" % prog.gold
	_potion_btn.text = "🧪 血瓶 ×%d" % prog.potions

	# Find nearest enemy for bottom-right Scout (!) button
	_nearby_enemy = null
	var best_d: float = 999.0
	for it in list:
		if it.kind == EBInteractable.Kind.ENEMY and it.is_in_range(player_pos):
			var d: float = it.distance_to_player(player_pos)
			if d < best_d:
				best_d = d
				_nearby_enemy = it
	_scout_btn.visible = (_nearby_enemy != null)
	if _nearby_enemy == null:
		_scout_card.visible = false

func update_combat_state(eng: EBCombatEngine) -> void:
	_p_hp_bar.max_value = eng.player_max_hp
	_p_hp_bar.value = eng.player_hp
	_p_hp_lbl.text = "Lv.%d  HP %d / %d" % [eng.player_level, eng.player_hp, eng.player_max_hp]

	_e_hp_bar.max_value = eng.enemy_max_hp
	_e_hp_bar.value = eng.enemy_hp
	var stun_tag: String = "  ⚡破防!" if eng.phase == EBTypes.CombatPhase.BREAK_WINDOW else ""
	_e_hp_lbl.text = "%s Lv.%d  (%d / %d)%s" % [
		String(eng.enemy.get("name_zh", "泰坦")), int(eng.enemy.get("level", 1)),
		eng.enemy_hp, eng.enemy_max_hp, stun_tag,
	]

	_shield_btn.text = "🛡 盾 %d/%d" % [eng.player_shield_hp, eng.player_shield_max]
	_shield_btn.disabled = (eng.player_shield_hp <= 0)
	_super_btn.text = "⚡ 必杀 %d%%" % int(eng.super_charge)
	_super_btn.disabled = (eng.super_charge < 100.0)
	_magic_btn.text = "✦ 魔法 %d%%" % int(eng.magic_charge)
	_magic_btn.disabled = (eng.magic_charge < 100.0 or eng.player_spells.is_empty())

	if _input_router != null:
		_input_router.set_shield_rect(_shield_btn.get_global_rect())

func open_pause_menu(prog: EBProgression, in_combat: bool) -> void:
	_pause_modal.visible = true
	for c in _pause_content.get_children():
		c.queue_free()

	var eff: Dictionary = prog.get_effective_stats()
	var title := Label.new()
	title.text = "⚔️ 角色 · 装备 · 商店（剩余技能点：%d ｜ 金币：%d）" % [prog.skill_points, prog.gold]
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.96, 0.85, 0.56))
	_pause_content.add_child(title)

	# 4 Stats allocation row
	var stat_row := HBoxContainer.new()
	stat_row.add_theme_constant_override("separation", 12)
	for pair in [
		["health", "体力 %d (+60HP)" % prog.stat_health],
		["attack", "攻击 %d (+1攻)" % prog.stat_attack],
		["shield", "盾防 %d (+1盾)" % prog.stat_shield],
		["magic", "魔法 %d (+10魔)" % prog.stat_magic],
	]:
		var btn := Button.new()
		btn.text = "+1 " + String(pair[1])
		btn.disabled = (prog.skill_points <= 0)
		var key: String = String(pair[0])
		btn.pressed.connect(func() -> void: stat_upgrade_clicked.emit(key))
		stat_row.add_child(btn)
	_pause_content.add_child(stat_row)

	var sum_lbl := Label.new()
	sum_lbl.text = "当前总属性：生命 %d ｜ 攻击 %d ｜ 护盾 %d ｜ 魔法 %d ｜ 血脉轮回 %d" % [
		eff["max_hp"], eff["attack"], eff["shield"], eff["magic"], prog.bloodline,
	]
	_pause_content.add_child(sum_lbl)

	# Quick Store & Equipment grid (scrollable)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(960, 320)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	_pause_content.add_child(scroll)

	for item in EBItemCatalog.all_items().values():
		var id: String = String(item["id"])
		var owned: bool = prog.owned_items.has(id)
		var eq_id: String = String(prog.equipped.get(int(item["slot"]), ""))
		var is_eq: bool = (eq_id == id)
		var buyable: bool = prog.is_item_purchasable(id)
		if not owned and not buyable:
			continue
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(305, 58)
		var mastered_tag: String = " ★精通" if prog.is_mastered(id) else ""
		if is_eq:
			btn.text = "✓ [已装备] %s%s" % [item["name_zh"], mastered_tag]
			btn.disabled = true
		elif owned:
			btn.text = "穿戴 · %s%s" % [item["name_zh"], mastered_tag]
			btn.disabled = prog.is_negative_bloodline()
		else:
			btn.text = "购买 %s (💰%d)" % [item["name_zh"], int(item["cost"])]
			btn.disabled = (prog.gold < int(item["cost"]))
		btn.pressed.connect(func() -> void: equip_or_buy_clicked.emit(id))
		grid.add_child(btn)

	# Bottom actions: Resume, Restart Battle (if in combat), Restart Bloodline 1
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 16)
	var resume_b := Button.new()
	resume_b.text = "▶ 继续游戏"
	resume_b.custom_minimum_size = Vector2(180, 48)
	resume_b.pressed.connect(func() -> void:
		_pause_modal.visible = false
		resume_clicked.emit()
	)
	act_row.add_child(resume_b)

	if in_combat:
		var rb := Button.new()
		rb.text = "↺ 重新开始本场战斗 (Restart Battle)"
		rb.custom_minimum_size = Vector2(300, 48)
		rb.pressed.connect(func() -> void:
			_pause_modal.visible = false
			restart_battle_clicked.emit()
		)
		act_row.add_child(rb)
	else:
		var rbl := Button.new()
		rbl.text = "🔄 重回轮回 1（保留等级/装备/金币）"
		rbl.custom_minimum_size = Vector2(310, 48)
		rbl.pressed.connect(func() -> void:
			_pause_modal.visible = false
			restart_bl1_clicked.emit()
		)
		act_row.add_child(rbl)
	_pause_content.add_child(act_row)

func close_pause_menu() -> void:
	_pause_modal.visible = false

func _process(dt: float) -> void:
	_pulse_clock += dt
	if _feedback_timer > 0.0:
		_feedback_timer -= dt
		if _feedback_timer <= 0.0:
			_feedback_lbl.visible = false
	if _toast_timer > 0.0:
		_toast_timer -= dt
		if _toast_timer <= 0.0:
			_toast_lbl.visible = false
	if _hurt_alpha > 0.0:
		_hurt_alpha = maxf(0.0, _hurt_alpha - dt * 1.4)
		_hurt_flash.color.a = _hurt_alpha
	_overlay_draw.queue_redraw()

func _input(event: InputEvent) -> void:
	# Handle clicking proximity-gated IB1 pulsing circles in exploration mode!
	if _in_combat or _pause_modal.visible or _choice_modal.visible:
		return
	var click_pos := Vector2(-1, -1)
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		click_pos = (event as InputEventScreenTouch).position
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		click_pos = (event as InputEventMouseButton).position
	if click_pos.x >= 0.0:
		for hit in _ring_hit_areas:
			if (hit["rect"] as Rect2).has_point(click_pos):
				get_viewport().set_input_as_handled()
				interact_clicked.emit(hit["item"])
				return

# ==================== UI CONSTRUCTION ====================
func _build_top_bar() -> void:
	_top_bar = Control.new()
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_bottom = 110
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_top_bar)

	# Player HP (top-left)
	var p_box := VBoxContainer.new()
	p_box.position = Vector2(36, 18)
	p_box.custom_minimum_size = Vector2(420, 68)
	_top_bar.add_child(p_box)

	_p_hp_lbl = Label.new()
	_p_hp_lbl.text = "Lv.1  HP 600 / 600"
	_p_hp_lbl.add_theme_font_size_override("font_size", 22)
	_p_hp_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	p_box.add_child(_p_hp_lbl)

	_p_hp_bar = ProgressBar.new()
	_p_hp_bar.custom_minimum_size = Vector2(420, 22)
	_p_hp_bar.show_percentage = false
	_style_bar(_p_hp_bar, Color(0.18, 0.72, 0.36))
	p_box.add_child(_p_hp_bar)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 20)
	_bloodline_lbl = Label.new()
	_bloodline_lbl.add_theme_font_size_override("font_size", 17)
	_bloodline_lbl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.92))
	_gold_lbl = Label.new()
	_gold_lbl.add_theme_font_size_override("font_size", 17)
	_gold_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.38))
	sub_row.add_child(_bloodline_lbl)
	sub_row.add_child(_gold_lbl)
	p_box.add_child(sub_row)

	# Pause / Character Menu button (top-center, classic IB1!)
	_pause_btn = _styled_btn("☰ 角色 / 商店", Vector2(210, 46))
	_pause_btn.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_pause_btn.offset_left = -105
	_pause_btn.offset_right = 105
	_pause_btn.offset_top = 16
	_pause_btn.offset_bottom = 62
	_pause_btn.pressed.connect(func() -> void: pause_clicked.emit())
	_top_bar.add_child(_pause_btn)

	# Enemy HP (top-right, visible during combat)
	_e_panel = VBoxContainer.new()
	_e_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_e_panel.offset_left = -460
	_e_panel.offset_right = -36
	_e_panel.offset_top = 18
	_e_panel.offset_bottom = 88
	_e_panel.visible = false
	_top_bar.add_child(_e_panel)

	_e_hp_lbl = Label.new()
	_e_hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_e_hp_lbl.add_theme_font_size_override("font_size", 22)
	_e_hp_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.78))
	_e_panel.add_child(_e_hp_lbl)

	_e_hp_bar = ProgressBar.new()
	_e_hp_bar.custom_minimum_size = Vector2(420, 22)
	_e_hp_bar.show_percentage = false
	_style_bar(_e_hp_bar, Color(0.84, 0.20, 0.22))
	_e_panel.add_child(_e_hp_bar)

func _build_explore_ui() -> void:
	_explore_ui = Control.new()
	_explore_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_explore_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_explore_ui)

	_potion_btn = _styled_btn("🧪 血瓶 ×2", Vector2(180, 56))
	_potion_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_potion_btn.offset_left = 36
	_potion_btn.offset_right = 216
	_potion_btn.offset_top = -84
	_potion_btn.offset_bottom = -28
	_potion_btn.pressed.connect(func() -> void: potion_clicked.emit())
	_explore_ui.add_child(_potion_btn)

	# Bottom-right Scout (!) button (classic IB1!)
	_scout_btn = _styled_btn("! 侦查敌人", Vector2(170, 58))
	_scout_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_scout_btn.offset_left = -206
	_scout_btn.offset_right = -36
	_scout_btn.offset_top = -86
	_scout_btn.offset_bottom = -28
	_scout_btn.visible = false
	_scout_btn.pressed.connect(_toggle_scout_card)
	_explore_ui.add_child(_scout_btn)

	_scout_card = PanelContainer.new()
	_scout_card.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_scout_card.offset_left = -460
	_scout_card.offset_right = -36
	_scout_card.offset_top = -280
	_scout_card.offset_bottom = -100
	_scout_card.visible = false
	_scout_lbl = Label.new()
	_scout_lbl.add_theme_font_size_override("font_size", 19)
	_scout_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scout_card.add_child(_scout_lbl)
	_explore_ui.add_child(_scout_card)

	_toast_lbl = Label.new()
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.offset_left = -420
	_toast_lbl.offset_right = 420
	_toast_lbl.offset_top = 86
	_toast_lbl.offset_bottom = 132
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 24)
	_toast_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.52))
	_toast_lbl.visible = false
	_root.add_child(_toast_lbl)

func _build_combat_ui() -> void:
	_combat_ui = Control.new()
	_combat_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_combat_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat_ui.visible = false
	_root.add_child(_combat_ui)

	# Super (upper-left) & Magic (upper-right) — exact IB1 positions!
	_super_btn = _styled_btn("⚡ 必杀 0%", Vector2(180, 62))
	_super_btn.position = Vector2(36, 118)
	_super_btn.pressed.connect(func() -> void: super_clicked.emit())
	_combat_ui.add_child(_super_btn)

	_magic_btn = _styled_btn("✦ 魔法 100%", Vector2(180, 62))
	_magic_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_magic_btn.offset_left = -216
	_magic_btn.offset_right = -36
	_magic_btn.offset_top = 118
	_magic_btn.offset_bottom = 180
	_magic_btn.pressed.connect(func() -> void: magic_clicked.emit())
	_combat_ui.add_child(_magic_btn)

	# Bottom-Left Dodge, Bottom-Center Shield, Bottom-Right Dodge!
	_dodge_l_btn = _styled_btn("◀ 左闪避", Vector2(210, 92))
	_dodge_l_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_dodge_l_btn.offset_left = 36
	_dodge_l_btn.offset_right = 246
	_dodge_l_btn.offset_top = -124
	_dodge_l_btn.offset_bottom = -32
	_dodge_l_btn.button_down.connect(func() -> void: dodge_pressed.emit(EBTypes.DodgeSide.LEFT))
	_dodge_l_btn.button_up.connect(func() -> void: dodge_released.emit())
	_combat_ui.add_child(_dodge_l_btn)

	_dodge_r_btn = _styled_btn("右闪避 ▶", Vector2(210, 92))
	_dodge_r_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_dodge_r_btn.offset_left = -246
	_dodge_r_btn.offset_right = -36
	_dodge_r_btn.offset_top = -124
	_dodge_r_btn.offset_bottom = -32
	_dodge_r_btn.button_down.connect(func() -> void: dodge_pressed.emit(EBTypes.DodgeSide.RIGHT))
	_dodge_r_btn.button_up.connect(func() -> void: dodge_released.emit())
	_combat_ui.add_child(_dodge_r_btn)

	_shield_btn = _styled_btn("🛡 盾 10/10", Vector2(250, 96))
	_shield_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_shield_btn.offset_left = -125
	_shield_btn.offset_right = 125
	_shield_btn.offset_top = -126
	_shield_btn.offset_bottom = -30
	_shield_btn.gui_input.connect(_on_shield_gui_input)
	_combat_ui.add_child(_shield_btn)

	_feedback_lbl = Label.new()
	_feedback_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_feedback_lbl.offset_left = -360
	_feedback_lbl.offset_right = 360
	_feedback_lbl.offset_top = 155
	_feedback_lbl.offset_bottom = 225
	_feedback_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_lbl.add_theme_font_size_override("font_size", 42)
	_feedback_lbl.visible = false
	_combat_ui.add_child(_feedback_lbl)

	_clash_btn = _styled_btn("⚔️ 拼刀狂点！", Vector2(360, 108))
	_clash_btn.set_anchors_preset(Control.PRESET_CENTER)
	_clash_btn.offset_left = -180
	_clash_btn.offset_right = 180
	_clash_btn.offset_top = -54
	_clash_btn.offset_bottom = 54
	_clash_btn.visible = false
	_clash_btn.pressed.connect(func() -> void: clash_tapped.emit())
	_combat_ui.add_child(_clash_btn)

	_stab_btn = _styled_btn("🎯 弱点突刺!", Vector2(280, 96))
	_stab_btn.set_anchors_preset(Control.PRESET_CENTER)
	_stab_btn.offset_left = -140
	_stab_btn.offset_right = 140
	_stab_btn.offset_top = -130
	_stab_btn.offset_bottom = -34
	_stab_btn.visible = false
	_stab_btn.pressed.connect(func() -> void: stab_tapped.emit())
	_combat_ui.add_child(_stab_btn)

	_rune_hint_lbl = Label.new()
	_rune_hint_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_rune_hint_lbl.offset_left = -520
	_rune_hint_lbl.offset_right = 520
	_rune_hint_lbl.offset_top = -190
	_rune_hint_lbl.offset_bottom = -140
	_rune_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rune_hint_lbl.add_theme_font_size_override("font_size", 24)
	_rune_hint_lbl.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0))
	_rune_hint_lbl.visible = false
	_combat_ui.add_child(_rune_hint_lbl)

func _build_choice_modal() -> void:
	_choice_modal = PanelContainer.new()
	_choice_modal.set_anchors_preset(Control.PRESET_CENTER)
	_choice_modal.offset_left = -360
	_choice_modal.offset_right = 360
	_choice_modal.offset_top = -140
	_choice_modal.offset_bottom = 140
	_choice_modal.visible = false
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	var lbl := Label.new()
	lbl.text = "👑 不死之王震飞了你的长剑：\n「跪下臣服于我，我将赐你永生与黑暗之力！」"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 24)
	vb.add_child(lbl)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 24)
	var b_fight := _styled_btn("⚔️ 拾起长剑，誓死一战！", Vector2(280, 64))
	b_fight.pressed.connect(func() -> void:
		_choice_modal.visible = false
		god_king_choice_selected.emit(false)
	)
	var b_join := _styled_btn("🖤 跪拜臣服（暗黑结局）", Vector2(280, 64))
	b_join.pressed.connect(func() -> void:
		_choice_modal.visible = false
		god_king_choice_selected.emit(true)
	)
	hb.add_child(b_fight)
	hb.add_child(b_join)
	vb.add_child(hb)
	_choice_modal.add_child(vb)
	_root.add_child(_choice_modal)

func _build_pause_modal() -> void:
	_pause_modal = PanelContainer.new()
	_pause_modal.set_anchors_preset(Control.PRESET_CENTER)
	_pause_modal.offset_left = -520
	_pause_modal.offset_right = 520
	_pause_modal.offset_top = -310
	_pause_modal.offset_bottom = 310
	_pause_modal.visible = false
	_pause_content = VBoxContainer.new()
	_pause_content.add_theme_constant_override("separation", 14)
	_pause_modal.add_child(_pause_content)
	_root.add_child(_pause_modal)

func _on_shield_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		block_changed.emit(e.pressed, e.index, _shield_btn.get_global_rect().position + e.position)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		block_changed.emit(mb.pressed, -2, _shield_btn.get_global_rect().position + mb.position)

func _toggle_scout_card() -> void:
	if _nearby_enemy == null:
		return
	_scout_card.visible = not _scout_card.visible
	if _scout_card.visible:
		var def: Dictionary = _nearby_enemy.payload["enemy_def"]
		var res_names: PackedStringArray = PackedStringArray()
		for r in def.get("resistances", []):
			res_names.append(EBTypes.element_name_zh(int(r)))
		var res_txt: String = "无" if res_names.is_empty() else "、".join(res_names)
		_scout_lbl.text = "【侦查情报】%s  Lv.%d\n生命：%d ｜ 攻击：%d (%s)\n元素免疫/抗性：%s" % [
			def["name_zh"], def["level"], def["max_hp"], def["attack"],
			EBTypes.element_name_zh(int(def["element"])), res_txt,
		]

func _styled_btn(text: String, sz: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = sz
	b.add_theme_font_size_override("font_size", 21)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.16, 0.84)
	sb.border_color = Color(0.76, 0.62, 0.34, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	b.add_theme_stylebox_override("normal", sb)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(0.16, 0.20, 0.30, 0.92)
	b.add_theme_stylebox_override("hover", sb_h)
	var sb_p := sb.duplicate() as StyleBoxFlat
	sb_p.bg_color = Color(0.32, 0.24, 0.14, 0.95)
	b.add_theme_stylebox_override("pressed", sb_p)
	var sb_d := sb.duplicate() as StyleBoxFlat
	sb_d.bg_color = Color(0.06, 0.07, 0.11, 0.72)
	sb_d.border_color = Color(0.42, 0.38, 0.30, 0.55)
	b.add_theme_stylebox_override("disabled", sb_d)
	return b

func _style_bar(bar: ProgressBar, fill_col: Color) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.07, 0.08, 0.12, 0.85)
	bg.border_color = Color(0.68, 0.56, 0.32, 0.7)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(6)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)

func _spell_hint(spell_id: int, lv: int) -> String:
	match spell_id:
		EBTypes.SpellId.FIRE: return "O 烈焰%d" % lv
		EBTypes.SpellId.ICE: return "┐ 寒冰%d" % lv
		EBTypes.SpellId.SHOCK: return "⚡ 雷霆%d" % lv
		EBTypes.SpellId.POISON: return "X_ 剧毒%d" % lv
		EBTypes.SpellId.HEAL: return "U 治愈%d" % lv
		EBTypes.SpellId.SHIELD: return "∩ 圣盾%d" % lv
		EBTypes.SpellId.LIGHT: return "A 圣光%d" % lv
		EBTypes.SpellId.DARK: return "V 暗影%d" % lv
		_: return ""

func _draw_custom_overlay(c: Control) -> void:
	_ring_hit_areas.clear()
	var font: Font = ThemeDB.fallback_font

	# 1. Floating Virtual Joystick (Explore mode on touch)
	if not _in_combat and _input_router != null and _input_router.joy_active:
		c.draw_arc(_input_router.joy_origin, EBInputRouter.JOY_MAX_RADIUS, 0, TAU, 36, Color(0.85, 0.76, 0.48, 0.55), 3.0)
		c.draw_circle(_input_router.joy_origin, EBInputRouter.JOY_MAX_RADIUS, Color(0.06, 0.08, 0.14, 0.25))
		c.draw_circle(_input_router.joy_current, 34.0, Color(0.92, 0.80, 0.45, 0.78))

	# 2. Proximity-gated IB1 Pulsing Interaction Rings!
	if not _in_combat and _camera != null and not _pause_modal.visible:
		var pulse: float = 0.5 + 0.5 * sin(_pulse_clock * 5.2)
		for it in _interactables:
			if it.consumed or it.locked:
				continue
			var wp: Vector3 = it.marker_world_pos()
			if _camera.is_position_behind(wp):
				continue
			var sp: Vector2 = _camera.unproject_position(wp)
			if it.is_in_range(_player_pos):
				# Close enough -> BIG pulsing clickable IB1 circle!
				var col := Color(1.0, 0.34, 0.28) if it.kind == EBInteractable.Kind.ENEMY else Color(0.98, 0.84, 0.38)
				var r: float = 34.0 + pulse * 7.0
				c.draw_circle(sp, r, Color(col.r, col.g, col.b, 0.22))
				c.draw_arc(sp, r, 0, TAU, 36, Color(col.r, col.g, col.b, 0.95), 4.0)
				c.draw_arc(sp, r + 10.0, 0, TAU, 36, Color(col.r, col.g, col.b, 0.35 * (1.0 - pulse)), 2.5)
				if font != null:
					c.draw_string(font, sp + Vector2(-130, r + 26), it.label_zh, HORIZONTAL_ALIGNMENT_CENTER, 260, 19, Color(1, 0.96, 0.88))
				_ring_hit_areas.append({"rect": Rect2(sp - Vector2(56, 56), Vector2(112, 112)), "item": it})
			elif it.is_in_guide_range(_player_pos):
				# Far away -> subtle dim guide glint (walk closer to unlock!)
				var dim_col := Color(0.95, 0.45, 0.40, 0.45) if it.kind == EBInteractable.Kind.ENEMY else Color(0.92, 0.80, 0.45, 0.42)
				c.draw_circle(sp, 7.0 + pulse * 2.5, dim_col)
				c.draw_arc(sp, 13.0, 0, TAU, 20, Color(dim_col.r, dim_col.g, dim_col.b, 0.35), 1.8)

	# 3. 2D Blade Swipe Arc during Combat
	if _in_combat and _swipe_preview.size() >= 2:
		c.draw_polyline(_swipe_preview, Color(0.55, 0.88, 1.0, 0.85), 7.0, true)
		c.draw_polyline(_swipe_preview, Color(1.0, 1.0, 1.0, 0.95), 2.5, true)

	# 4. Glowing Magic Rune Ink
	if _rune_mode:
		var vp: Vector2 = c.get_viewport_rect().size
		c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.03, 0.05, 0.14, 0.38))
		if _rune_preview.size() >= 2:
			c.draw_polyline(_rune_preview, Color(0.42, 0.86, 1.0, 0.90), 12.0, true)
			c.draw_polyline(_rune_preview, Color(1.0, 1.0, 1.0, 0.98), 4.0, true)

class _HudCanvas:
	extends Control
	var _owner_hud: EBGameHud
	func _init(owner_hud: EBGameHud) -> void:
		_owner_hud = owner_hud
	func _draw() -> void:
		if _owner_hud != null:
			_owner_hud._draw_custom_overlay(self)
