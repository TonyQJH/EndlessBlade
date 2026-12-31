extends VBoxContainer

## A draft belongs to one visible page. Only the owner can commit it or save.
signal allocation_requested(points: Dictionary)
signal restat_requested
signal selection_pressed

const Readout := preload("res://src/ui/gear_readout.gd")
const TOTALS := {"health": "max_hp", "attack": "attack", "shield": "shield", "magic": "magic"}
const HINTS := {
	"health": "每点 +%d 生命" % EBProgression.HP_PER_HEALTH_STAT,
	"attack": "每点 +1 近战攻击",
	"shield": "每点 +1 盾牌耐久",
	"magic": "每点 +1，基础魔伤 +10",
}
const STEPPER_WIDTH := 352

var plus: Dictionary[String, Button] = {}
var minus: Dictionary[String, Button] = {}
var undo: Button
var confirm: Button
var restat: Button
var draft := {"health": 0, "attack": 0, "shield": 0, "magic": 0}
var rows := {}
var summary: Label
var vitals: Label
var _hint: Label
var _prog: EBProgression
var _before: Dictionary
var _budget: int
var _refund: int
var _cost: int
var _confirming_restat := false

func setup(menu: EBArmoryMenu, prog: EBProgression) -> void:
	_prog = prog
	_before = prog.get_effective_stats()
	_budget = prog.skill_points
	_refund = prog.refundable_points()
	_cost = prog.restat_cost()
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 14)

	var top := menu._row(self, 20)
	summary = menu._label("", 29, Readout.GOLD)
	summary.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(summary)
	top.add_child(menu._label("每件装备精通 +%d 点    ·    每升一级 +%d 点" % [
		EBProgression.POINTS_PER_MASTERY, EBProgression.POINTS_PER_LEVEL], 23, Readout.QUIET))

	var header := menu._row(self, 12)
	_cell(header, "属性", Readout.QUIET, 1.6)
	for title in ["基础与加点", "装备加成", "当前总值", "", "确认后", "本次提升"]:
		_cell(header, title, Readout.QUIET, 0.3 if title.is_empty() else 1.0)
	_cell(header, "本次分配", Readout.QUIET).custom_minimum_size.x = STEPPER_WIDTH
	var base := prog.get_unequipped_stats()
	for key in TOTALS:
		_build_row(menu, key, base[TOTALS[key]])

	var status := menu._row(self, 20)
	vitals = menu._label("", 25, Readout.ICE)
	vitals.size_flags_horizontal = SIZE_EXPAND_FILL
	status.add_child(vitals)
	_hint = menu._label("", 23, Readout.QUIET)
	status.add_child(_hint)

	var actions := menu._row(self, 16)
	restat = menu._btn("", Vector2(610, 86))
	restat.pressed.connect(_restat)
	actions.add_child(restat)
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	actions.add_child(spacer)
	undo = menu._btn("", Vector2(244, 86))
	undo.pressed.connect(_undo)
	actions.add_child(undo)
	confirm = menu._btn("", Vector2(336, 86), menu.BRASS)
	confirm.pressed.connect(_submit)
	actions.add_child(confirm)
	visibility_changed.connect(_on_visibility_changed)
	_refresh()

func _build_row(menu: EBArmoryMenu, key: String, base: int) -> void:
	var stat: String = TOTALS[key]
	var title: String = Readout.STATS[stat]
	var panel := PanelContainer.new()
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", menu._box(menu.INK, menu.STEEL, 0))
	add_child(panel)
	var row := menu._row(panel, 12)
	var names := menu._column(row, 1.6, 4)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	_cell(names, title, Readout.GOLD, 0.0, 28)
	_cell(names, HINTS[key], Readout.QUIET, 0.0, 20)
	var total: int = _before[stat]
	_cell(row, str(base), Readout.TEXT, 1.0)
	_cell(row, "%+d" % (total - base), Readout.QUIET, 1.0)
	_cell(row, str(total), Readout.ICE, 1.0, 28)
	_cell(row, "→", Readout.QUIET, 0.3)
	var after := _cell(row, "", Readout.TEXT, 1.0, 30)
	var delta := _cell(row, "", Readout.GAIN, 1.0)

	var stepper := menu._row(row, 12)
	stepper.custom_minimum_size.x = STEPPER_WIDTH
	stepper.alignment = BoxContainer.ALIGNMENT_CENTER
	minus[key] = menu._btn("－", Vector2(104, 88))
	plus[key] = menu._btn("＋", Vector2(104, 88), menu.BRASS)
	for button in [minus[key], plus[key]]:
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		button.add_theme_font_size_override("font_size", 36)
	minus[key].accessibility_name = "减少一点" + title
	plus[key].accessibility_name = "增加一点" + title
	minus[key].pressed.connect(_adjust.bind(key, -1))
	plus[key].pressed.connect(_adjust.bind(key, 1))
	stepper.add_child(minus[key])
	var count := _cell(stepper, "", Readout.GOLD, 0.0, 30)
	count.custom_minimum_size.x = 80
	stepper.add_child(plus[key])
	rows[key] = {"after": after, "delta": delta, "count": count}

func _cell(parent: Control, text: String, ink: Color, weight := 0.0, px := 24) -> Label:
	var cell := Label.new()
	cell.text = text
	cell.mouse_filter = MOUSE_FILTER_IGNORE
	cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.add_theme_font_size_override("font_size", px)
	cell.add_theme_color_override("font_color", ink)
	if weight > 0:
		cell.size_flags_horizontal = SIZE_EXPAND_FILL
		cell.size_flags_stretch_ratio = weight
	parent.add_child(cell)
	return cell

func _used() -> int:
	return draft.health + draft.attack + draft.shield + draft.magic

func _refresh() -> void:
	var used := _used()
	var left := _budget - used
	var preview := _prog.preview_allocations(draft)
	summary.text = "已分配  %d 点     ·     本次已用  %d / %d 点     ·     剩余  %d 点" % [_refund, used, _budget, left]
	vitals.text = "当前生命   %d / %d" % [_before.hp, _before.max_hp]
	if draft.health > 0:
		vitals.text += "   →   %d / %d" % [preview.hp, preview.max_hp]
	vitals.text += "    ·    1 级魔伤（无克制）  %d" % roundi(EBCombatEngine.spell_power(_before.magic))
	if draft.magic > 0:
		vitals.text += "   →   %d" % roundi(EBCombatEngine.spell_power(preview.magic))
	for key in TOTALS:
		var stat: String = TOTALS[key]
		var gain := int(preview[stat]) - int(_before[stat])
		rows[key].after.text = str(preview[stat])
		rows[key].after.add_theme_color_override("font_color", Readout.GAIN if gain else Readout.TEXT)
		rows[key].delta.text = "+%d" % gain if gain else "—"
		rows[key].delta.add_theme_color_override("font_color", Readout.GAIN if gain else Readout.QUIET)
		rows[key].count.text = str(draft[key])
		minus[key].disabled = draft[key] <= 0
		plus[key].disabled = left <= 0

	confirm.disabled = used == 0
	confirm.text = "确认加点  %d 点" % used if used else "确认加点"
	undo.disabled = not _confirming_restat and used == 0
	undo.text = "取消洗点" if _confirming_restat else "撤销本次"
	restat.disabled = used > 0 or _refund <= 0 or _cost <= 0 or _prog.gold < _cost
	restat.text = ("确认洗点" if _confirming_restat else "洗点") + "    ·    返还 %d 点    ·    %d 金币" % [_refund, _cost]
	_hint.text = "魔力加快充能，超过 10 后还有额外伤害"
	if _confirming_restat:
		_hint.text = "再次点击确认洗点，返还全部已分配点数"
	elif used > 0:
		_hint.text = "确认后生效，离开本页自动撤销"
	elif _budget == 0:
		_hint.text = "暂无可用点数，精通装备或升级可获得"

func show_result(saved: bool, refund: bool, count: int) -> void:
	if not saved:
		_hint.text = "保存失败，属性点和金币未扣除"
	elif refund:
		_hint.text = "已洗点，返还 %d 点" % count
	else:
		_hint.text = "已分配 %d 点，属性已保存" % count

func _adjust(key: String, step: int) -> void:
	if not is_visible_in_tree() or (plus[key] if step > 0 else minus[key]).disabled:
		return
	_confirming_restat = false
	draft[key] += step
	_refresh()
	selection_pressed.emit()

func _clear() -> void:
	_confirming_restat = false
	for key in draft:
		draft[key] = 0
	_refresh()

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_clear()

func _undo() -> void:
	if is_visible_in_tree() and not undo.disabled:
		_clear()
		selection_pressed.emit()

func _submit() -> void:
	if not is_visible_in_tree() or confirm.disabled or _prog.skill_points != _budget:
		return
	# Consume this draft before a synchronous listener can refresh the page.
	var points := draft.duplicate()
	_clear()
	allocation_requested.emit(points)

func _restat() -> void:
	if not is_visible_in_tree() or restat.disabled or _prog.gold < _cost \
			or _prog.refundable_points() != _refund or _prog.restat_cost() != _cost:
		return
	if _confirming_restat:
		_clear()
		restat_requested.emit()
	else:
		_confirming_restat = true
		_refresh()
