class_name EBArmoryMenu
extends Control

## Complete 1:1 Infinity Blade I NON-COMBAT Character, Equipment, Store (146 items),
## Stats/Restat, Bestiary Codex & Options Suite!
## STRICTLY unavailable during combat (combat uses the dedicated CombatPauseModal).

signal closed
signal equip_requested(item_id: String)
signal sell_requested(item_id: String)
signal buy_requested(item_id: String, auto_equip: bool)
signal master_now_requested(item_id: String)
signal use_potion_requested
signal stat_upgrade_requested(stat_key: String)
signal restat_requested
signal restart_bl1_requested
signal reset_character_requested
signal save_slot_changed(slot_idx: int)
signal setting_changed(key: String, value: Variant)

var _prog: EBProgression = null
var _active_tab: String = "character" # character | stats | store | codex | options
var _equip_slot_filter: int = EBTypes.EquipSlot.WEAPON
var _store_slot_filter: int = EBTypes.EquipSlot.WEAPON
var _selected_owned_id: String = ""
var _selected_store_id: String = ""
var _confirm_reset_armed: bool = false
var _confirm_bl1_armed: bool = false

# Header
var _hdr_info: Label
var _tab_btns: Dictionary = {}
var _page_host: Control

# Persistent 3D viewports so SubViewports don't tear down/re-init on every refresh!
var _char_preview: EBCharacterPreview3D
var _store_preview: EBItemPreview3D

var _settings: Dictionary = {
	"muted": false,
	"invert_y": false,
	"large_dodge": false,
	"slot_idx": 0,
}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_shell()

func _exit_tree() -> void:
	if _char_preview != null and is_instance_valid(_char_preview) and _char_preview.get_parent() == null:
		_char_preview.free()
	if _store_preview != null and is_instance_valid(_store_preview) and _store_preview.get_parent() == null:
		_store_preview.free()

func _build_shell() -> void:
	# Dark forged-steel full-screen backdrop covering 100% of viewport cleanly
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.04, 0.07, 0.96)
	add_child(bg)

	var frame := PanelContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 36
	frame.offset_right = -36
	frame.offset_top = 24
	frame.offset_bottom = -24
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.11, 0.98)
	sb.border_color = Color(0.76, 0.62, 0.34, 0.94)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(20)
	frame.add_theme_stylebox_override("panel", sb)
	add_child(frame)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 12)
	frame.add_child(root_vb)

	# Top Bar: 5 Tabs + Status + Close
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	root_vb.add_child(top)

	for tdef in [
		["character", "⚔️ 装备与角色"],
		["stats", "📈 属性与洗点"],
		["store", "⚒️ 铁匠铺 (146)"],
		["codex", "📖 图鉴与战绩"],
		["options", "⚙ 设置与存档"],
	]:
		var key: String = tdef[0]
		var b := _btn(tdef[1], Vector2(168, 46), Color(0.18, 0.22, 0.30))
		b.pressed.connect(func():
			_active_tab = key
			_confirm_reset_armed = false
			_confirm_bl1_armed = false
			_rebuild_page()
		)
		_tab_btns[key] = b
		top.add_child(b)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)

	_hdr_info = Label.new()
	_hdr_info.add_theme_font_size_override("font_size", 20)
	_hdr_info.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42))
	top.add_child(_hdr_info)

	var b_close := _btn("返回城堡", Vector2(126, 46), Color(0.46, 0.16, 0.18))
	b_close.pressed.connect(func():
		visible = false
		closed.emit()
	)
	top.add_child(b_close)

	# Divider line
	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 2)
	sep.color = Color(0.76, 0.62, 0.34, 0.45)
	root_vb.add_child(sep)

	# Page host container
	_page_host = Control.new()
	_page_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vb.add_child(_page_host)

	# Persistent 3D preview containers (re-parented cleanly or toggled)
	_char_preview = EBCharacterPreview3D.new()
	_store_preview = EBItemPreview3D.new()

func open_menu(prog: EBProgression, settings: Dictionary, start_tab: String = "character") -> void:
	_prog = prog
	_settings = settings.duplicate()
	_active_tab = start_tab
	_confirm_reset_armed = false
	_confirm_bl1_armed = false
	visible = true
	_rebuild_page()

func refresh(prog: EBProgression, settings: Dictionary = {}) -> void:
	_prog = prog
	if not settings.is_empty():
		_settings = settings.duplicate()
	if visible:
		_rebuild_page()

func _update_header() -> void:
	if _prog == null:
		return
	var bl_str := "负轮回 %d" % _prog.bloodline if _prog.bloodline < 0 else ("NG+%d · 轮回 %d" % [_prog.ng_plus_level, _prog.bloodline] if _prog.ng_plus_level > 0 else "第 %d 轮回" % _prog.bloodline)
	_hdr_info.text = "Lv.%d  ·  %s  ·  💰 %d G" % [_prog.level, bl_str, _prog.gold]
	for k in _tab_btns.keys():
		var b: Button = _tab_btns[k]
		var col := Color(0.46, 0.34, 0.16) if k == _active_tab else Color(0.18, 0.22, 0.30)
		_restyle_btn(b, col)

func _clear_page() -> void:
	# Detach persistent 3D preview widgets safely before clearing old page children
	if _char_preview.get_parent() != null:
		_char_preview.get_parent().remove_child(_char_preview)
	if _store_preview.get_parent() != null:
		_store_preview.get_parent().remove_child(_store_preview)
	for c in _page_host.get_children():
		c.queue_free()

func _rebuild_page() -> void:
	if _prog == null:
		return
	_update_header()
	_clear_page()
	match _active_tab:
		"character": _build_character_page()
		"stats":     _build_stats_page()
		"store":     _build_store_page()
		"codex":     _build_codex_page()
		"options":   _build_options_page()

# ==================== PAGE 1: 1:1 CHARACTER & EQUIPMENT PAGE ====================
func _build_character_page() -> void:
	var eff := _prog.get_effective_stats()
	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override("separation", 18)
	_page_host.add_child(hbox)

	# LEFT COLUMN: 360° Live 3D Knight + Total Stats + Non-Combat Health Potion!
	var col_l := VBoxContainer.new()
	col_l.custom_minimum_size = Vector2(310, 0)
	col_l.add_theme_constant_override("separation", 8)
	hbox.add_child(col_l)

	var drag_hint := Label.new()
	drag_hint.text = "拖动 3D 角色可 360° 检视全身穿戴"
	drag_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	drag_hint.add_theme_font_size_override("font_size", 15)
	drag_hint.add_theme_color_override("font_color", Color(0.75, 0.82, 0.92))
	col_l.add_child(drag_hint)

	_char_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col_l.add_child(_char_preview)
	_char_preview.refresh_loadout(_prog.equipped)

	var stat_box := _card_panel(Color(0.10, 0.12, 0.17, 0.95), Color(0.45, 0.50, 0.62))
	col_l.add_child(stat_box)
	var st_lbl := Label.new()
	st_lbl.add_theme_font_size_override("font_size", 17)
	st_lbl.text = "生命：%d / %d    攻击：%d\n盾防：%d    魔法：%d\n武器属性：%s" % [
		_prog.current_hp, int(eff["max_hp"]), int(eff["attack"]),
		int(eff["shield"]), int(eff["magic"]), EBTypes.element_name_zh(int(eff["element"]))
	]
	stat_box.add_child(st_lbl)

	var pot_btn := _btn("🧪 饮用生命药水 (剩 %d 瓶 · 仅非战态)" % _prog.potions, Vector2(0, 44), Color(0.55, 0.16, 0.22))
	pot_btn.disabled = _prog.potions <= 0 or _prog.current_hp >= int(eff["max_hp"])
	pot_btn.pressed.connect(func(): use_potion_requested.emit())
	col_l.add_child(pot_btn)

	# CENTER COLUMN: 5 Iconic Equipped Slots + Mastery XP Bars + "^" Instant Master!
	var col_m := VBoxContainer.new()
	col_m.custom_minimum_size = Vector2(360, 0)
	col_m.add_theme_constant_override("separation", 10)
	hbox.add_child(col_m)

	var m_hdr := Label.new()
	m_hdr.text = "当前穿戴 5 槽位（点击槽位切换右侧背包）"
	m_hdr.add_theme_font_size_override("font_size", 18)
	m_hdr.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
	col_m.add_child(m_hdr)

	var slot_meta := [
		[EBTypes.EquipSlot.WEAPON, "⚔️ 武器"],
		[EBTypes.EquipSlot.SHIELD, "🛡 盾牌"],
		[EBTypes.EquipSlot.HELM,   "🪖 头盔"],
		[EBTypes.EquipSlot.ARMOR,  "🦺 盔甲"],
		[EBTypes.EquipSlot.RING,   "💍 戒指"],
	]
	for sm in slot_meta:
		var slot_id: int = int(sm[0])
		var slot_name: String = String(sm[1])
		var iid: String = str(_prog.equipped.get(slot_id, ""))
		var item: Dictionary = EBItemCatalog.get_item(iid)
		var is_sel := (_equip_slot_filter == slot_id)
		var card := _card_panel(
			Color(0.16, 0.14, 0.10, 0.96) if is_sel else Color(0.09, 0.11, 0.16, 0.92),
			Color(0.95, 0.78, 0.36) if is_sel else Color(0.32, 0.38, 0.48)
		)
		col_m.add_child(card)
		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 6)
		card.add_child(cvb)

		var top_r := HBoxContainer.new()
		cvb.add_child(top_r)
		var sb := _btn("%s：%s" % [slot_name, str(item.get("name_zh", "未装备"))], Vector2(0, 36), Color(0.24, 0.28, 0.38) if not is_sel else Color(0.45, 0.34, 0.16))
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_slot := slot_id
		sb.pressed.connect(func():
			_equip_slot_filter = cap_slot
			_selected_owned_id = ""
			_rebuild_page()
		)
		top_r.add_child(sb)

		if not item.is_empty():
			var mastered := _prog.is_mastered(iid)
			var req_xp := maxi(1, _prog.required_mastery_xp(iid))
			var cur_xp := mini(req_xp, int(_prog.item_xp.get(iid, 0)))
			var stat_r := HBoxContainer.new()
			stat_r.add_theme_constant_override("separation", 8)
			cvb.add_child(stat_r)
			var sl := Label.new()
			sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sl.add_theme_font_size_override("font_size", 15)
			sl.text = "%s  |  %s" % [_stat_summary(item), "★ 已精通 (+1技能点 · 售价×2)" if mastered else "精通 %d / %d XP" % [cur_xp, req_xp]]
			sl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.40) if mastered else Color(0.84, 0.90, 0.98))
			stat_r.add_child(sl)
			if not mastered:
				var m_cost := _prog.instant_master_cost(iid)
				var bm := _btn("^ 精通(%dG)" % m_cost, Vector2(118, 30), Color(0.46, 0.34, 0.14))
				bm.disabled = _prog.gold < m_cost
				var cap_mid := iid
				bm.pressed.connect(func(): master_now_requested.emit(cap_mid))
				stat_r.add_child(bm)

			# Crisp Mastery XP Bar
			var bar_bg := ColorRect.new()
			bar_bg.custom_minimum_size = Vector2(0, 7)
			bar_bg.color = Color(0.05, 0.06, 0.09)
			cvb.add_child(bar_bg)
			var bar_f := ColorRect.new()
			bar_f.anchor_left = 0.0
			bar_f.anchor_top = 0.0
			bar_f.anchor_bottom = 1.0
			bar_f.anchor_right = 1.0 if mastered else clampf(float(cur_xp) / float(req_xp), 0.0, 1.0)
			bar_f.color = Color(1.0, 0.82, 0.30) if mastered else Color(0.32, 0.78, 1.0)
			bar_bg.add_child(bar_f)

	# RIGHT COLUMN: Owned Inventory for Active Slot + Compare Diff + Equip / Sell!
	var col_r := VBoxContainer.new()
	col_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_r.add_theme_constant_override("separation", 10)
	hbox.add_child(col_r)

	var r_hdr := Label.new()
	r_hdr.text = "已拥有背包 · 点击任意装备进行 Compare 属性对比、穿戴或出售"
	r_hdr.add_theme_font_size_override("font_size", 18)
	r_hdr.add_theme_color_override("font_color", Color(0.75, 0.90, 1.0))
	col_r.add_child(r_hdr)

	var owned_in_slot: Array[String] = []
	for iid in _prog.owned_items:
		var it := EBItemCatalog.get_item(iid)
		if not it.is_empty() and int(it["slot"]) == _equip_slot_filter:
			owned_in_slot.append(iid)
	if _selected_owned_id.is_empty() or not owned_in_slot.has(_selected_owned_id):
		_selected_owned_id = owned_in_slot[0] if not owned_in_slot.is_empty() else ""

	# Compare & Action Panel for selected owned item
	if not _selected_owned_id.is_empty():
		var sel_item := EBItemCatalog.get_item(_selected_owned_id)
		var is_cur_eq: bool = str(_prog.equipped.get(_equip_slot_filter, "")) == _selected_owned_id
		var cmp_card := _card_panel(Color(0.09, 0.12, 0.18, 0.96), Color(0.45, 0.78, 1.0))
		col_r.add_child(cmp_card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 8)
		cmp_card.add_child(cv)
		var cl := RichTextLabel.new()
		cl.bbcode_enabled = true
		cl.fit_content = true
		cl.custom_minimum_size = Vector2(0, 96)
		cl.add_theme_font_size_override("normal_font_size", 17)
		cl.text = _format_compare_bbcode(_selected_owned_id)
		cv.add_child(cl)

		var act_row := HBoxContainer.new()
		act_row.add_theme_constant_override("separation", 10)
		cv.add_child(act_row)
		var b_eq := _btn("✓ 已装备" if is_cur_eq else "⚔️ 立即装备", Vector2(140, 40), Color(0.20, 0.46, 0.28))
		b_eq.disabled = is_cur_eq or _prog.is_negative_bloodline()
		var cap_e := _selected_owned_id
		b_eq.pressed.connect(func(): equip_requested.emit(cap_e))
		act_row.add_child(b_eq)

		if not _prog.is_mastered(_selected_owned_id):
			var mc := _prog.instant_master_cost(_selected_owned_id)
			var b_m := _btn("^ 瞬间精通 (%dG)" % mc, Vector2(170, 40), Color(0.48, 0.36, 0.14))
			b_m.disabled = _prog.gold < mc
			var cap_m := _selected_owned_id
			b_m.pressed.connect(func(): master_now_requested.emit(cap_m))
			act_row.add_child(b_m)

		var sell_g := _prog.sell_value(_selected_owned_id)
		var b_sell := _btn("💰 出售 (+%dG)" % sell_g, Vector2(150, 40), Color(0.48, 0.20, 0.18))
		b_sell.disabled = is_cur_eq or sell_g <= 0
		var cap_s := _selected_owned_id
		b_sell.pressed.connect(func(): sell_requested.emit(cap_s))
		act_row.add_child(b_sell)

	# Scroll list of owned items in this slot
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col_r.add_child(sc)
	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 8)
	sc.add_child(list_vb)

	for iid in owned_in_slot:
		var it := EBItemCatalog.get_item(iid)
		var is_eq: bool = str(_prog.equipped.get(_equip_slot_filter, "")) == iid
		var is_sel: bool = (iid == _selected_owned_id)
		var mast := _prog.is_mastered(iid)
		var tag := ("[已装备] " if is_eq else "") + ("★ " if mast else "")
		var rb := _btn("%s%s  —  %s" % [tag, str(it["name_zh"]), _stat_summary(it)], Vector2(0, 42),
			Color(0.32, 0.38, 0.52) if is_sel else Color(0.14, 0.17, 0.24))
		rb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var cap_i := iid
		rb.pressed.connect(func():
			_selected_owned_id = cap_i
			_rebuild_page()
		)
		list_vb.add_child(rb)

# ==================== PAGE 2: CHARACTER STATS & RESTAT ====================
func _build_stats_page() -> void:
	var eff := _prog.get_effective_stats()
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 16)
	_page_host.add_child(vb)

	var top_card := _card_panel(Color(0.10, 0.12, 0.18, 0.96), Color(0.84, 0.68, 0.36))
	vb.add_child(top_card)
	var tl := Label.new()
	tl.add_theme_font_size_override("font_size", 22)
	tl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.48))
	tl.text = "角色等级 Lv.%d   |   经验 %d / %d   |   未分配属性点：%d   |   不死之王击杀数：%d" % [
		_prog.level, _prog.xp, _prog.xp_for_next_level(), _prog.unspent_stat_points, _prog.god_king_kills
	]
	top_card.add_child(tl)

	var rows := [
		["health", "❤️ 体力 Health", _prog.stat_health, "每点 +60 最大生命（当前总生命：%d）" % int(eff["max_hp"])],
		["attack", "⚔️ 攻击 Attack", _prog.stat_attack, "每点 +1 基础物攻（当前总攻击：%d）" % int(eff["attack"])],
		["shield", "🛡 盾防 Shield", _prog.stat_shield, "每点 +1 盾牌耐久且降低高阶敌人穿透伤害（当前总盾防：%d）" % int(eff["shield"])],
		["magic",  "✦ 魔法 Magic",  _prog.stat_magic,  "每点 +10 魔伤并加速魔法充能，10点以上额外百分比增伤（当前总魔力：%d）" % int(eff["magic"])],
	]
	for r in rows:
		var card := _card_panel(Color(0.09, 0.11, 0.16, 0.95), Color(0.32, 0.38, 0.48))
		vb.add_child(card)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 16)
		card.add_child(hb)
		var l := Label.new()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("font_size", 20)
		l.text = "%s ：当前 %d 点\n%s" % [String(r[1]), int(r[2]), String(r[3])]
		hb.add_child(l)
		var b := _btn("+1 属性点", Vector2(140, 52), Color(0.22, 0.48, 0.28))
		b.disabled = _prog.unspent_stat_points <= 0
		var sk: String = String(r[0])
		b.pressed.connect(func(): stat_upgrade_requested.emit(sk))
		hb.add_child(b)

	var restat_cost := _prog.restat_cost()
	var br := _btn("🔄 重新分配全部属性点（洗点费用：%d G · 递增阶梯 10万→25万→50万…）" % restat_cost, Vector2(0, 54), Color(0.46, 0.26, 0.16))
	br.disabled = _prog.gold < restat_cost
	br.pressed.connect(func(): restat_requested.emit())
	vb.add_child(br)

# ==================== PAGE 3: FULL 146-ITEM STORE + 3D PREVIEW + COMPARE ====================
func _build_store_page() -> void:
	var outer := VBoxContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("separation", 12)
	_page_host.add_child(outer)

	# 5 Category Filter Tabs (exact IB1 counts!)
	var slot_bar := HBoxContainer.new()
	slot_bar.add_theme_constant_override("separation", 10)
	outer.add_child(slot_bar)
	for sd in [
		[EBTypes.EquipSlot.WEAPON, "⚔️ 武器 (54)"],
		[EBTypes.EquipSlot.SHIELD, "🛡 盾牌 (29)"],
		[EBTypes.EquipSlot.HELM,   "🪖 头盔 (31)"],
		[EBTypes.EquipSlot.ARMOR,  "🦺 盔甲 (9)"],
		[EBTypes.EquipSlot.RING,   "💍 戒指 (23)"],
	]:
		var s_id: int = int(sd[0])
		var sb := _btn(sd[1], Vector2(150, 42), Color(0.46, 0.34, 0.16) if _store_slot_filter == s_id else Color(0.16, 0.20, 0.28))
		sb.pressed.connect(func():
			_store_slot_filter = s_id
			_selected_store_id = ""
			_rebuild_page()
		)
		slot_bar.add_child(sb)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	outer.add_child(body)

	var slot_items := EBItemCatalog.items_by_slot(_store_slot_filter)
	if _selected_store_id.is_empty():
		for it in slot_items:
			if int(it["cost"]) > 0:
				_selected_store_id = String(it["id"])
				break
		if _selected_store_id.is_empty() and not slot_items.is_empty():
			_selected_store_id = String(slot_items[0]["id"])

	# LEFT SIDE: Live 3D Rotating Item Showcase + Full Side-by-Side Compare Card + Buy!
	var col_l := VBoxContainer.new()
	col_l.custom_minimum_size = Vector2(460, 0)
	col_l.add_theme_constant_override("separation", 12)
	body.add_child(col_l)

	_store_preview.custom_minimum_size = Vector2(450, 340)
	col_l.add_child(_store_preview)
	if not _selected_store_id.is_empty():
		_store_preview.show_item(_selected_store_id)

	var cmp_box := _card_panel(Color(0.09, 0.12, 0.18, 0.96), Color(0.76, 0.62, 0.34))
	cmp_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cmp_box.custom_minimum_size = Vector2(0, 260)
	col_l.add_child(cmp_box)
	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 10)
	cmp_box.add_child(cvb)

	if not _selected_store_id.is_empty():
		var sel := EBItemCatalog.get_item(_selected_store_id)
		var rtl := RichTextLabel.new()
		rtl.bbcode_enabled = true
		rtl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		rtl.custom_minimum_size = Vector2(0, 175)
		rtl.add_theme_font_size_override("normal_font_size", 18)
		rtl.text = _format_compare_bbcode(_selected_store_id, true)
		cvb.add_child(rtl)

		var owned := _prog.owned_items.has(_selected_store_id)
		var purchasable := _prog.is_item_purchasable(_selected_store_id)
		var cost := int(sel.get("cost", 0))
		var brow := HBoxContainer.new()
		brow.add_theme_constant_override("separation", 10)
		cvb.add_child(brow)
		if owned:
			var be := _btn("✓ 已拥有 · 立即装备", Vector2(0, 44), Color(0.20, 0.44, 0.30))
			be.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			be.disabled = _prog.is_negative_bloodline()
			var cid := _selected_store_id
			be.pressed.connect(func(): equip_requested.emit(cid))
			brow.add_child(be)
		else:
			var bb := _btn("💰 购买并装备 (%d G)" % cost if purchasable else _unlock_reason(sel), Vector2(0, 44), Color(0.30, 0.46, 0.22) if purchasable else Color(0.26, 0.24, 0.28))
			bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bb.disabled = (not purchasable) or (_prog.gold < cost)
			var cid := _selected_store_id
			bb.pressed.connect(func(): buy_requested.emit(cid, true))
			brow.add_child(bb)

	# RIGHT SIDE: Scrollable Complete Store List
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(sc)
	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 7)
	sc.add_child(list_vb)

	for it in slot_items:
		var iid: String = String(it["id"])
		var owned := _prog.owned_items.has(iid)
		var mast := _prog.is_mastered(iid)
		var purch := _prog.is_item_purchasable(iid)
		var is_sel := (iid == _selected_store_id)
		var badge := "★已精通" if mast else ("✓已拥有" if owned else ("%d G" % int(it["cost"]) if purch else _unlock_reason(it)))
		var b := _btn("%s  (%s)   [%s]" % [str(it["name_zh"]), _stat_summary(it), badge], Vector2(0, 42),
			Color(0.34, 0.38, 0.52) if is_sel else (Color(0.14, 0.22, 0.18) if owned else Color(0.13, 0.16, 0.23)))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var cap_id := iid
		b.pressed.connect(func():
			_selected_store_id = cap_id
			_rebuild_page()
		)
		list_vb.add_child(b)

# ==================== PAGE 4: CODEX & RECORDS ====================
func _build_codex_page() -> void:
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 12)
	_page_host.add_child(vb)

	var mast_total := _prog.mastered_items.size()
	var owned_total := _prog.owned_items.size()
	var hdr := Label.new()
	hdr.add_theme_font_size_override("font_size", 21)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
	hdr.text = "全图鉴收集进度：已拥有 %d / 146 件  ·  已精通 %d / 146 件  ·  全城堡敌人图鉴：28 常规泰坦 + 7 大 Boss 档案" % [owned_total, mast_total]
	vb.add_child(hdr)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sc)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	sc.add_child(grid)

	var all_e: Array[String] = []
	all_e.append_array(EBEnemyCatalog.all_boss_ids())
	all_e.append_array(EBEnemyCatalog.all_standard_enemy_ids())
	for eid in all_e:
		var def := EBEnemyCatalog.build_enemy(eid, _prog.bloodline, _prog.god_king_kills, _prog.level)
		var card := _card_panel(Color(0.14, 0.10, 0.12, 0.94) if bool(def["is_boss"]) else Color(0.09, 0.11, 0.16, 0.92),
			Color(0.95, 0.72, 0.30) if bool(def["is_boss"]) else Color(0.32, 0.38, 0.48))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 16)
		var res_names: Array[String] = []
		for r in def.get("resistances", []): res_names.append(EBTypes.element_name_zh(int(r)))
		l.text = "%s%s (%s)  ·  Lv.%d\n攻击属性：%s  |  抗性：%s" % [
			"👑 [BOSS] " if bool(def["is_boss"]) else "",
			str(def["name_zh"]), str(def["name_en"]), int(def["level"]),
			EBTypes.element_name_zh(int(def["element"])),
			"无" if res_names.is_empty() else "、".join(res_names)
		]
		card.add_child(l)
		grid.add_child(card)

# ==================== PAGE 5: OPTIONS & SAVE SLOTS ====================
func _build_options_page() -> void:
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 14)
	_page_host.add_child(vb)

	var mute_btn := _btn("🔊 音频状态：%s（点击切换）" % ("已静音" if bool(_settings.get("muted", false)) else "开启中"), Vector2(460, 48), Color(0.22, 0.28, 0.38))
	mute_btn.pressed.connect(func():
		_settings["muted"] = not bool(_settings.get("muted", false))
		setting_changed.emit("muted", _settings["muted"])
		_rebuild_page()
	)
	vb.add_child(mute_btn)

	var inv_btn := _btn("🎥 探索视角 Y 轴反转：%s（点击切换）" % ("开启" if bool(_settings.get("invert_y", false)) else "关闭"), Vector2(460, 48), Color(0.22, 0.28, 0.38))
	inv_btn.pressed.connect(func():
		_settings["invert_y"] = not bool(_settings.get("invert_y", false))
		setting_changed.emit("invert_y", _settings["invert_y"])
		_rebuild_page()
	)
	vb.add_child(inv_btn)

	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 12)
	vb.add_child(slot_row)
	var sl_lbl := Label.new()
	sl_lbl.text = "多存档槽位切换："
	sl_lbl.add_theme_font_size_override("font_size", 20)
	slot_row.add_child(sl_lbl)
	for si in range(3):
		var cur_s := int(_settings.get("slot_idx", 0))
		var sb := _btn("存档槽 %d%s" % [si + 1, " (当前)" if si == cur_s else ""], Vector2(160, 46), Color(0.46, 0.34, 0.16) if si == cur_s else Color(0.18, 0.22, 0.30))
		var cap_si := si
		sb.pressed.connect(func():
			_settings["slot_idx"] = cap_si
			save_slot_changed.emit(cap_si)
		)
		slot_row.add_child(sb)

	var bl1 := _btn(
		"⚠️ 再次点击确认重开轮回 1（保留全部等级、装备与金币！）" if _confirm_bl1_armed else "🔄 重回血脉轮回 1（Restart Bloodline 1 · 保留等级装备金币）",
		Vector2(620, 50), Color(0.56, 0.34, 0.14) if _confirm_bl1_armed else Color(0.36, 0.26, 0.16)
	)
	bl1.pressed.connect(func():
		if not _confirm_bl1_armed:
			_confirm_bl1_armed = true
			_rebuild_page()
		else:
			_confirm_bl1_armed = false
			visible = false
			restart_bl1_requested.emit()
	)
	vb.add_child(bl1)

	var rst := _btn(
		"☠️ 警告！再次点击将彻底清空本槽位全部存档（不可撤销）！" if _confirm_reset_armed else "🗑 彻底重置角色（Reset Character · 清空本槽位重头开始）",
		Vector2(620, 50), Color(0.72, 0.14, 0.16) if _confirm_reset_armed else Color(0.42, 0.16, 0.18)
	)
	rst.pressed.connect(func():
		if not _confirm_reset_armed:
			_confirm_reset_armed = true
			_rebuild_page()
		else:
			_confirm_reset_armed = false
			visible = false
			reset_character_requested.emit()
	)
	vb.add_child(rst)

# ==================== COMPARE DIFF & FORMATTING HELPERS ====================
func _format_compare_bbcode(item_id: String, show_price: bool = false) -> String:
	var it := EBItemCatalog.get_item(item_id)
	if it.is_empty():
		return ""
	var cmp := _prog.compare_item(item_id)
	var lines: Array[String] = []
	lines.append("[b][color=#ffe088]%s[/color][/b] [color=#9aa8bd](%s)[/color]" % [str(it["name_zh"]), str(it["name_en"])])
	if show_price and int(it.get("cost", 0)) > 0:
		lines.append("价格：[color=#ffd966]%d G[/color]   |   精通需求：%d XP" % [int(it["cost"]), _prog.required_mastery_xp(item_id)])

	var diffs: Array[String] = []
	for pair in [["attack", "攻击"], ["shield", "盾防"], ["health", "生命"], ["magic", "魔法"]]:
		var k: String = pair[0]
		var zh: String = pair[1]
		var val: int = int(it.get(k, 0))
		var d: int = int(cmp.get(k + "_delta", 0))
		if val > 0 or d != 0:
			var d_txt := ""
			if d > 0: d_txt = " [color=#5ce68a](+%d)[/color]" % d
			elif d < 0: d_txt = " [color=#ff6b6b](%d)[/color]" % d
			diffs.append("%s %d%s" % [zh, val, d_txt])
	lines.append("Compare 对比：" + ("  ·  ".join(diffs) if not diffs.is_empty() else "无基础数值变化"))

	var el_id := int(it.get("element", 0))
	if el_id > 0:
		lines.append("元素攻击：[color=#7ae0ff]%s +%d[/color]" % [EBTypes.element_name_zh(el_id), int(it.get("element_power", 0))])
	var resists: Array = it.get("resistances", [])
	if not resists.is_empty():
		var rn: Array[String] = []
		for r in resists: rn.append(EBTypes.element_name_zh(int(r)))
		lines.append("盾牌免疫：[color=#95f0a8]%s[/color]" % "、".join(rn))
	var spells: Array = it.get("spells", [])
	if not spells.is_empty():
		var sn: Array[String] = []
		for sp in spells: sn.append("%s Lv.%d" % [EBTypes.spell_name_zh(int(sp["id"])), int(sp["level"])])
		lines.append("蕴含法术：[color=#a8c8ff]%s[/color]" % " / ".join(sn))
	var bonuses: Dictionary = it.get("bonuses", {})
	if not bonuses.is_empty():
		var bn: Array[String] = []
		for bk in bonuses.keys():
			var stars := "+".repeat(int(bonuses[bk]))
			bn.append("%s%s" % [_bonus_name(int(bk)), stars])
		lines.append("副词条：[color=#ffda75]%s[/color]" % " · ".join(bn))
	return "\n".join(lines)

func _bonus_name(bt: int) -> String:
	match bt:
		EBTypes.BonusType.GOLD: return "金币"
		EBTypes.BonusType.GOLD_DROP: return "掉金"
		EBTypes.BonusType.XP: return "经验"
		EBTypes.BonusType.XP_GAIN: return "战绩经验"
		EBTypes.BonusType.ITEM_DROP: return "掉宝"
		EBTypes.BonusType.LIFE_DROP: return "生命球"
	return "词条"

func _unlock_reason(it: Dictionary) -> String:
	match str(it.get("unlock", "store")):
		"god_king": return "🔒 击败不死之王解锁"
		"boss_drop": return "🔒 地下神王专属掉落"
		"ng_plus": return "🔒 NG+ 解锁"
		"dark_neg10": return "🔒 负轮回 -10 解锁"
	return "🔒 未解锁"

func _stat_summary(item: Dictionary) -> String:
	var parts: Array[String] = []
	if int(item.get("attack", 0)) > 0: parts.append("攻+%d" % int(item["attack"]))
	if int(item.get("shield", 0)) > 0: parts.append("盾+%d" % int(item["shield"]))
	if int(item.get("health", 0)) > 0: parts.append("体+%d" % int(item["health"]))
	if int(item.get("magic", 0)) > 0: parts.append("魔+%d" % int(item["magic"]))
	if int(item.get("element", 0)) > 0: parts.append("%s+%d" % [EBTypes.element_name_zh(int(item["element"])), int(item.get("element_power", 0))])
	return " ".join(parts) if not parts.is_empty() else "特殊"

func _card_panel(bg: Color, border: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	pc.add_theme_stylebox_override("panel", sb)
	return pc

func _btn(txt: String, sz: Vector2, bg: Color) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = sz
	b.add_theme_font_size_override("font_size", 17)
	_restyle_btn(b, bg)
	return b

func _restyle_btn(b: Button, bg: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = bg.lightened(0.32)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(7)
	sb.set_content_margin_all(6)
	b.add_theme_stylebox_override("normal", sb)
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = bg.lightened(0.16)
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("pressed", sbh)
	var sbd := sb.duplicate() as StyleBoxFlat
	sbd.bg_color = bg.darkened(0.45)
	sbd.border_color = Color(0.28, 0.30, 0.35)
	b.add_theme_stylebox_override("disabled", sbd)
	b.add_theme_color_override("font_color", Color(0.97, 0.95, 0.90))
	b.add_theme_color_override("font_disabled_color", Color(0.56, 0.58, 0.64))
