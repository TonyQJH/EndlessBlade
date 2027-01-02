extends HBoxContainer

## Read-only opponent roster. The ten castle entries come from this run;
## the remaining entries are previews, never a way to unlock a fight.
const List := preload("res://src/ui/catalog_list.gd")
const Art := preload("res://src/ui/gear_art.gd")
const Preview := preload("res://src/ui/enemy_preview_3d.gd")
const PracticeSetup := preload("res://src/ui/practice_setup.gd")
const PracticeDuel := preload("res://src/core/practice_duel.gd")
const Glyph := preload("res://src/ui/effect_glyph.gd")
const Affinity := preload("res://src/ui/element_readout.gd")
const Ink := preload("res://src/ui/gear_readout.gd")
const UI := preload("res://src/ui/citadel_style.gd")
const Strokes := preload("res://src/ui/stroke_strip.gd")
const Kind := EBTypes.AttackKind
const Family := EBTypes.EnemyArchetype
const STYLES := {
	Family.SWORD_SHIELD: "剑盾", Family.POLEARM: "长柄", Family.DUAL_BLADE: "双刃",
	Family.HEAVY_SHIELD: "重盾", Family.GIANT_TITAN: "巨型",
}
const DIRECTIONS := ["", "向右", "右下", "向下", "左下", "向左", "左上", "向上", "右上"]

var roster := List.new()
var preview := Preview.new()
var filters: Array[Button] = []
var stages: Array[Button] = []
var sequences: Array[Button] = []
var strikes: Array[Button] = []
var play: Button
var half_speed: Button
var reset: Button
var stepback: Button
var practice: Button
var launch: Button
var setup_panel: PracticeSetup
var selected: Dictionary
var stage := 1
var chain_index := 0
var moves: Array
var _menu: EBArmoryMenu
var _placed: Dictionary
var _entries := {}
var _stage: ColorRect
var _info := VBoxContainer.new()
var _level: Label
var _stats: Label
var _impact: Label
var _chain_bar: HBoxContainer
var _moves := VBoxContainer.new()
var _caption: Label
var _progress := ProgressBar.new()

func setup(menu: EBArmoryMenu, profile: EBProgression, placed: Dictionary, focus: String) -> void:
	_menu = menu
	_placed = placed
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 20)
	# Use the map's order first. Unplaced profiles must not advance a live
	# enemy's RNG, nor reveal a made-up roll as a permanent resistance.
	for id in placed:
		_entries[id] = placed[id].enemy
	var rng := RandomNumberGenerator.new()
	rng.seed = 35
	for id in EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids():
		if not placed.has(id):
			_entries[id] = EBEnemyCatalog.build_enemy(id, profile.bloodline, profile.god_king_kills, profile.level, rng)
	_build_roster(menu._column(self, 28, 12))
	_build_viewer(menu._column(self, 41, 12))
	_build_details()
	_filter(0, focus)

func _build_roster(parent: VBoxContainer) -> void:
	var tabs := _menu._row(parent, 5)
	for title in ["全部  %d" % _entries.size(), "本轮  %d" % _placed.size(), "其他  %d" % (_entries.size() - _placed.size())]:
		var button := _menu._action(tabs, title, UI.FILTER)
		button.pressed.connect(_filter.bind(filters.size()))
		filters.append(button)
	filters[1].disabled = _placed.is_empty()
	filters[2].disabled = _placed.size() == _entries.size()
	parent.add_child(roster)
	for id in _entries:
		var enemy: Dictionary = _entries[id]
		var button := _menu._btn("", Vector2(0, 116), UI.ENTRY)
		button.pressed.connect(select_enemy.bind(id))
		roster.column.add_child(button)
		roster.buttons[id] = button
		var row := _menu._button_content(button)
		row.offset_left = 20
		row.add_child(Art.portrait(id, 98))
		var labels := _menu._column(row, 1, 3)
		labels.mouse_filter = MOUSE_FILTER_IGNORE
		labels.alignment = BoxContainer.ALIGNMENT_CENTER
		var name_label := _menu._label(enemy.name_zh, 26, Ink.GOLD if enemy.is_boss else Ink.TEXT)
		name_label.theme_type_variation = UI.HEADING
		labels.add_child(name_label)
		var place: String = _placed[id].location if _placed.has(id) else _outside_castle(id)
		var detail := "%s   ·   %s" % [STYLES[enemy.archetype], place]
		labels.add_child(_menu._label(detail, 20, Ink.QUIET))
		button.accessibility_name = "%s %s 等级 %d" % [enemy.name_zh, detail, enemy.level]
		if enemy.element != EBTypes.Element.NONE:
			row.add_child(Glyph.new(Glyph.Kind.ELEMENT, enemy.element, 28))
		row.add_child(_menu._label("Lv.%d" % enemy.level, 22, Ink.QUIET))

func _build_viewer(parent: VBoxContainer) -> void:
	_stage = _menu._make_stage(parent)
	_menu._mount_preview(_stage, preview)
	_caption = _menu._label("", 23, Ink.QUIET)
	_caption.add_theme_constant_override("outline_size", 4)
	_caption.add_theme_color_override("font_outline_color", Color("#07121bd3"))
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	_caption.offset_top = 14
	_stage.add_child(_caption)
	_progress.show_percentage = false
	_progress.custom_minimum_size.y = 6
	_progress.max_value = 1.0
	_progress.step = 0.0
	_progress.add_theme_stylebox_override("background", UI.box(UI.SEAM))
	_progress.add_theme_stylebox_override("fill", UI.box(Ink.GOLD))
	parent.add_child(_progress)
	var controls := _menu._row(parent, 8)
	play = _menu._action(controls, "演示连招", UI.PRIMARY)
	play.size_flags_stretch_ratio = 1.3
	play.pressed.connect(_toggle_play)
	half_speed = _menu._action(controls, "慢放  0.5×", UI.FILTER)
	half_speed.toggled.connect(func(enabled: bool): preview.slow = enabled)
	reset = _menu._action(controls, "复位")
	reset.pressed.connect(_reset)
	if OS.is_debug_build():
		practice = _menu._action(controls, "试战设置", UI.FILTER)
		practice.toggled.connect(_toggle_practice)
		launch = _menu._action(controls, "进入试战", UI.PRIMARY)
		launch.hide()
		launch.pressed.connect(_launch_practice)
	preview.phase_changed.connect(_refresh_state)
	preview.progress_changed.connect(func(value: float): _progress.value = value)

func _toggle_practice(enabled: bool) -> void:
	if not OS.is_debug_build() or not is_visible_in_tree():
		return
	if not setup_panel:
		setup_panel = PracticeSetup.new()
		setup_panel.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_stage.add_child(setup_panel)
		setup_panel.setup(_menu, _menu._prog)
		setup_panel.level.value = selected.level
		setup_panel.level.value_changed.connect(_refresh_stats.unbind(1))
		setup_panel.loadout_changed.connect(_refresh_stats)
	setup_panel.visible = enabled
	preview.visible = not enabled
	play.visible = not enabled
	_progress.visible = not enabled
	_caption.visible = not enabled
	reset.visible = not enabled
	launch.visible = enabled
	practice.text = "返回演示" if enabled else "试战设置"
	_refresh_stats()
	_refresh_state()

func _launch_practice() -> void:
	if not setup_panel or not setup_panel.is_visible_in_tree() or _menu._codex != self:
		return
	setup_panel.level.apply()
	_menu.practice_requested.emit({
		"level": int(setup_panel.level.value), "kit": setup_panel.loadout(),
		"stage": stage, "chain_index": chain_index, "stepback": stepback.button_pressed,
		"slow": half_speed.button_pressed,
	})

func _build_details() -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 31
	var inset := UI.box(Color.TRANSPARENT)
	inset.content_margin_left = 24
	inset.content_margin_top = 8
	panel.add_theme_stylebox_override("panel", inset)
	add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	panel.add_child(stack)
	_info.add_theme_constant_override("separation", 8)
	stack.add_child(_info)
	var line := ColorRect.new()
	line.color = UI.SEAM
	line.custom_minimum_size.y = 1
	stack.add_child(line)
	var header := _menu._row(stack, 6)
	for i in range(1, 4):
		var button := _menu._action(header, "阶段 %d" % i, UI.FILTER)
		button.custom_minimum_size.y = 60
		button.pressed.connect(_select_stage.bind(i))
		stages.append(button)
	_chain_bar = _menu._row(stack, 6)
	stepback = _menu._action(_chain_bar, "后撤起手", UI.FILTER)
	stepback.custom_minimum_size.y = 60
	stepback.pressed.connect(_refresh_moves)
	_moves.add_theme_constant_override("separation", 6)
	stack.add_child(_moves)

func _filter(index: int, focus := "") -> void:
	roster.cancel_scroll()
	for i in filters.size():
		filters[i].set_pressed_no_signal(i == index)
	var first := ""
	for id in roster.buttons:
		var visible_row := index == 0 or _placed.has(id) == (index == 1)
		roster.buttons[id].visible = visible_row
		if visible_row and first.is_empty():
			first = id
	roster.scroll_vertical = 0
	var wanted := focus if not focus.is_empty() else roster.selected_id
	if not roster.buttons.has(wanted) or not roster.buttons[wanted].visible:
		wanted = first
	select_enemy(wanted, true)

func select_enemy(id: String, reveal := false) -> void:
	if not is_visible_in_tree() or not roster.buttons.has(id) or not roster.buttons[id].visible:
		return
	roster.select_item(id, reveal)
	if selected.get("id") == id:
		return
	selected = _entries[id]
	if setup_panel:
		setup_panel.level.set_value_no_signal(selected.level)
	preview.show_enemy(selected)
	var hue := Color("#c2d9e8").lerp(Glyph.COLORS[selected.element], 0.28)
	_menu._horizon.set_shader_parameter("light_color", hue)
	_show_profile()
	for button in sequences:
		button.free()
	sequences.clear()
	if selected.chains.size() > 1:
		for i in selected.chains.size():
			var button := _menu._action(_chain_bar, "连招 %d" % (i + 1), UI.FILTER)
			button.custom_minimum_size.y = 60
			button.pressed.connect(_select_chain.bind(i))
			sequences.append(button)
		_chain_bar.move_child(stepback, -1)
	chain_index = 0
	_select_stage(1)

func _outside_castle(id: String) -> String:
	if id == "archarin":
		return "机房连战 · 第二战"
	if EBCastleMap.Wings.VAULTS.has(id):
		return "封印祭坛"
	var station := _menu.TrialRun.WATCH.find(id)
	return "试炼第 %d 站" % (station + 1) if station >= 0 else "其他轮回"

func _show_profile() -> void:
	for node in _info.get_children():
		node.free()
	var heading := _menu._row(_info, 12)
	var title := _menu._label(selected.name_zh, 50, Ink.TEXT)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(title)
	_level = _menu._label("", 26, Ink.GOLD)
	heading.add_child(_level)
	var location := _outside_castle(selected.id)
	if _placed.has(selected.id):
		var data: Dictionary = _placed[selected.id]
		location = data.location + (" · 已击败" if data.defeated else (" · 门已锁" if data.locked else ""))
	_info.add_child(_menu._label("%s    /    %s" % [selected.name_en, location], 22, Ink.QUIET))
	_stats = _menu._label("", 26)
	_info.add_child(_stats)
	var style := EBAssetRegistry.enemy_visual_profile(selected.id, selected.archetype)
	var profile: Dictionary = selected.get("weapon_profile", {})
	var weapon: String = EBAssetRegistry.ARMAMENTS[style.weapon]
	if not profile.is_empty():
		weapon = "%s  %s %.2f 米" % [profile.grip, profile.name_zh, profile.length_m]
	if not style.shield.is_empty():
		weapon += "  /  " + EBAssetRegistry.ARMAMENTS[style.shield]
	elif profile.is_empty() and selected.archetype == Family.DUAL_BLADE:
		weapon += "  × 2"
	_detail("持械", [], weapon)
	_impact = _detail("兵刃物理", [])
	if not profile.is_empty():
		_impact.mouse_filter = MOUSE_FILTER_PASS
		_impact.tooltip_text = "身高 %.2f 米，握点至刃尖前伸 %d 厘米。\n%s +%d%%，前伸 +%d%%。不影响拳脚、盾击、冲撞或元素附伤。" % [
			profile.height_m, floori(profile.reach_m * 100), profile.family, profile.family_pct, profile.reach_pct]
	_detail("常规属性", [selected.element])
	if selected.has("random_resistance_count") and not _placed.has(selected.id):
		_detail("抗性", [], "每战随机 %d 种" % selected.random_resistance_count)
	else:
		_detail("抗性", selected.resistances)
	_detail("弱点", EBEnemyCatalog.weaknesses(selected))

func _refresh_stats() -> void:
	var enemy := selected
	var hp := str(enemy.max_hp)
	var gear: Dictionary
	if setup_panel and setup_panel.visible:
		enemy = PracticeDuel.opponent_for(_menu._prog, selected, int(setup_panel.level.value))
		hp = "%d / %d" % [PracticeDuel.opening_hp(enemy.max_hp, stage), enemy.max_hp]
		gear = setup_panel.matchup(enemy, moves)
	else:
		gear = _menu._prog.get_effective_stats()
	_level.text = ("首领   " if enemy.is_boss else "") + "Lv.%d" % enemy.level
	_stats.text = "生命  %s      攻击  %d" % [hp, enemy.attack]
	var bonus: int = enemy.get("weapon_profile", {}).get("bonus_pct", 0)
	var direct := Affinity.physical_range(gear, enemy, moves)
	_impact.text = "%s   ·   本组直击 %s" % ["+%d%%" % bonus if bonus else "基准", direct] \
		if direct != "—" else "本组无兵刃攻击"

func _detail(title: String, elements: Array, fallback := "无") -> Label:
	var row := _menu._row(_info, 9)
	var label := _menu._label(title, 22, Ink.QUIET)
	label.custom_minimum_size.x = 94
	row.add_child(label)
	if elements.is_empty():
		var value := _menu._label(fallback, 23)
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(value)
		return value
	for el in elements:
		row.add_child(Glyph.new(Glyph.Kind.ELEMENT, el, 28))
		row.add_child(_menu._label(EBTypes.element_name_zh(el), 23, Glyph.COLORS[el]))
	return null

func _select_stage(number: int) -> void:
	stage = number
	_refresh_stats()
	for i in stages.size():
		stages[i].set_pressed_no_signal(i + 1 == stage)
	_select_chain(chain_index)

func _select_chain(index: int) -> void:
	chain_index = index
	for i in sequences.size():
		sequences[i].set_pressed_no_signal(i == index)
	stepback.visible = EBEnemyCatalog.allows_stepback(selected.chains[index], stage)
	if not stepback.visible:
		stepback.set_pressed_no_signal(false)
	_chain_bar.visible = not sequences.is_empty() or stepback.visible
	_refresh_moves()

func _refresh_moves() -> void:
	preview.stop()
	for child in _moves.get_children():
		child.free()
	strikes.clear()
	moves = EBEnemyCatalog.stage_chain(selected.chains[chain_index], stage, stepback.button_pressed)
	_refresh_stats()
	var compact := moves.size() > 4
	for move: Dictionary in moves:
		var button := _menu._btn("", Vector2(0, 72 if compact else 91), UI.ENTRY)
		button.pressed.connect(_play_one.bind(strikes.size()))
		strikes.append(button)
		_moves.add_child(button)
		var row := _menu._button_content(button)
		row.add_theme_constant_override("separation", 10)
		var labels := _menu._column(row, 1, 0 if compact else 3)
		labels.mouse_filter = MOUSE_FILTER_IGNORE
		labels.alignment = BoxContainer.ALIGNMENT_CENTER
		var title := _move_name(move)
		if move.get("feint", false):
			title += "  ·  虚晃"
		elif move.overreach:
			title += "  ·  闪后突刺"
		var attack := _menu._row(labels, 8)
		attack.mouse_filter = MOUSE_FILTER_IGNORE
		var ink := EBSkinnedRig.tell_color(move).lightened(0.32)
		if move.kind == Kind.SLASH:
			attack.add_child(Strokes.new([move.dir], 30, ink))
		if move.element != EBTypes.Element.NONE:
			attack.add_child(Glyph.new(Glyph.Kind.ELEMENT, move.element, 26))
		var name_label := _menu._label(title, 24, ink)
		attack.add_child(name_label)
		var advice := _defense(move)
		labels.add_child(_menu._label(advice, 20, Ink.QUIET))
		var time := "蓄力 %.2f 秒\n命中 %.2f 秒" % [move.windup, move.windup + move.active * EBCombatEngine.IMPACT_FRACTION]
		var timing := _menu._label(time, 20, Ink.QUIET)
		timing.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(timing)
		var element := EBTypes.element_name_zh(move.element)
		button.accessibility_name = "演示 %s，%s，%s，%s" % [name_label.text, element, time, advice]
		button.tooltip_text = element
		if move.overreach:
			button.tooltip_text += " · 先闪过攻击，趁对手失衡点蓝圈。单招演示包含闪开后的动作。"
			button.accessibility_name += "，" + button.tooltip_text
	_refresh_state()

func _move_name(move: Dictionary) -> String:
	if move.overreach and move.kind != Kind.STEPBACK_CHARGE:
		match int(selected.archetype):
			Family.SWORD_SHIELD: return "压步下劈"
			Family.DUAL_BLADE: return "回身上挑"
			Family.POLEARM: return "长步直刺"
			Family.HEAVY_SHIELD: return "盾后重击"
			Family.GIANT_TITAN: return "沉身重砸"
	match int(move.kind):
		Kind.SLASH: return ("左手 · " if move.get("offhand", false) else "") + DIRECTIONS[move.dir] + "斩击"
		Kind.TITAN_SMASH: return DIRECTIONS[move.dir] + ("重砸" if move.dir == EBTypes.Dir8.DOWN else "横扫")
		Kind.BASH:
			if selected.archetype == Family.GIANT_TITAN:
				return "重拳"
			return "盾击" if preview._rig._has_shield else "肘击"
		Kind.KICK: return "踢击"
		Kind.THRUST: return "正面突刺"
		Kind.STEPBACK_CHARGE: return "后撤冲撞"
	return ""

static func _defense(move: Dictionary) -> String:
	if move.kind == Kind.STEPBACK_CHARGE:
		return ("可格挡" if move.blockable else "只能闪避") + "   ·   闪避后可突刺"
	if not move.blockable and not move.parryable and move.dodge_safe == EBTypes.DodgeSide.EITHER:
		return "只能闪避   ·   左右均可"
	var actions := PackedStringArray()
	if move.parryable:
		if EBTypes.same_axis(move.dir, EBTypes.Dir8.RIGHT):
			actions.append("横向招架")
		elif EBTypes.same_axis(move.dir, EBTypes.Dir8.DOWN):
			actions.append("纵向招架")
		else:
			actions.append("斜向招架")
	else:
		actions.append("不可招架")
	if move.blockable:
		actions.append("可格挡")
	if not move.dodgeable:
		actions.append("不可闪避")
	elif move.dodge_safe == EBTypes.DodgeSide.EITHER:
		actions.append("左右均可闪")
	else:
		actions.append("向左闪" if move.dodge_safe == EBTypes.DodgeSide.LEFT else "向右闪")
	return "   ·   ".join(actions)

func _play_one(index: int) -> void:
	if setup_panel and setup_panel.visible:
		practice.button_pressed = false
	preview.play_moves(moves, index)

func _toggle_play() -> void:
	if preview.phase == Preview.Phase.IDLE:
		preview.play_moves(moves)
	else:
		preview.paused = not preview.paused
		_refresh_state()

func _reset() -> void:
	preview.stop()
	preview.reset_view(preview._home)

func _refresh_state() -> void:
	if not is_visible_in_tree():
		return
	if setup_panel and setup_panel.visible:
		setup_panel.opening.text = "%s   ·   阶段 %d   ·   连招 %d%s" % [
			selected.name_zh, stage, chain_index + 1, "   ·   后撤" if stepback.button_pressed else ""]
	for i in strikes.size():
		strikes[i].set_pressed_no_signal(preview.move_index == i)
	if preview.phase == Preview.Phase.IDLE:
		play.text = "演示连招"
		_caption.text = "拖动旋转   ·   点招式看单招"
		_caption.add_theme_color_override("font_color", Ink.QUIET)
	else:
		play.text = "继续" if preview.paused else "暂停"
		var move: Dictionary = moves[preview.move_index]
		var state: String = ["", "蓄力", "出招", "收招", "闪开后露出破绽"][preview.phase]
		_caption.text = ("已暂停   ·   " if preview.paused else "") + _move_name(move) + "   /   " + state + "   ·   " + EBTypes.element_name_zh(move.element)
		_caption.add_theme_color_override("font_color", Ink.GOLD)
