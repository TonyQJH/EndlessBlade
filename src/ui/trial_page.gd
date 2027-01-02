extends VBoxContainer

## The host owns both the run and the arena. Opening this page is read-only.
signal fight_requested

const TrialRun := preload("res://src/core/trial_run.gd")
const Art := preload("res://src/ui/gear_art.gd")
const Glyph := preload("res://src/ui/effect_glyph.gd")
const Affinity := preload("res://src/ui/element_readout.gd")
const Ink := preload("res://src/ui/gear_readout.gd")
const UI := preload("res://src/ui/citadel_style.gd")
const Preview := preload("res://src/ui/enemy_preview_3d.gd")
const S := EBTypes.EquipSlot
const A := EBTypes.EnemyArchetype
const Risk := TrialRun.Risk
const RISKS := {
	Risk.LESSON: "试锋   ·   三连斩，起手放慢",
	Risk.RETURN: "回风   ·   连招第二击更快",
	Risk.FINISH: "沉锋   ·   连招末击伤害 +25%",
	Risk.ENDURANCE: "坚守   ·   敌方生命 +20%",
	Risk.OPENER: "先声   ·   连招首击伤害 +20%",
}
const HINTS := {
	A.SWORD_SHIELD: "盾击不能格挡，侧闪避开后再接下一剑。",
	A.POLEARM: "突刺可以招架。侧闪避开起手突刺，留意突刺点。",
	A.HEAVY_SHIELD: "侧闪躲盾击。盾击后的横扫不能闪避，改用招架或格挡。",
	A.DUAL_BLADE: "拳脚不能格挡。先侧闪，再接住紧跟的短刃。",
	A.GIANT_TITAN: "横扫可横划招架。举过头顶的重砸不能招架，红光时向侧面闪避。",
	"inferno_paladin": "高举斜斩后回剑很快。若第二招是盾击，侧闪后等虚晃结束再招架。",
	"frost_paladin": "举盾停顿后才落剑。若起手就是盾击，先侧闪，再防横扫和下劈。",
	"storm_paladin": "横扫起手会立刻回斩。若先斜斩，第三招是盾击，记得侧闪。",
	"venom_paladin": "低身上挑后回剑稍慢。若先横扫，侧闪避开踢击，等虚晃后的上挑。",
	"wick_keeper": "左斩后会虚晃再下劈。若从右侧起手，提防收尾的盾击。",
	"bell_founder": "斜砸后会顶盾；横扫后则是回锤。看清起手再选闪避。",
	"sluice_diver": "斜斩后会立刻上挑。若先横斩，接住第二刀，再侧闪避开膝撞。",
	"bone_fisher": "起手突刺可侧闪找蓝圈。横扫起手时，第二招才是突刺。",
	"tide_bearer": "两下横砸要换边闪。若空手先动，下一记下砸会破盾。",
	"stone_scribe": "开场顶盾，意味着后面还会再来一次，别急着反击。",
	"mute_cantor": "踢击起手接横斩，等他虚晃结束，再接最后一击。",
}

var fight: Button
var restart: Button
var stoke: Button
var mend: Button
var upgrades: Dictionary[int, Button] = {}
var _menu: EBArmoryMenu
var _run: TrialRun
var _round := 0
var _header: HBoxContainer
var _brief: VBoxContainer
var _gear: VBoxContainer
var _preview: Preview
var _opponent := ""

func setup(menu: EBArmoryMenu, run: TrialRun) -> void:
	_menu = menu
	_run = run
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 16)
	_refresh()

func _clear(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _refresh() -> void:
	# A purchase can replace its own button while it is emitting pressed.
	# Keep one live opponent and the player's viewing angle across quotes.
	upgrades.clear()
	fight = null
	restart = null
	stoke = null
	mend = null
	_round = _run.round_number
	if _run.ended:
		_clear(self)
		_preview = null
		_opponent = ""
		_result()
		return
	var data := _run.preview()
	if not _preview:
		_clear(self)
		_header = _menu._row(self, 26)
		var body := _menu._row(self, 18)
		body.size_flags_vertical = SIZE_EXPAND_FILL
		_brief = _menu._column(body, 27, 16)
		var view := _menu._column(body, 31, 8)
		var stage := _menu._make_stage(view)
		_preview = Preview.new()
		_preview.floor_fraction = 0.82
		_menu._mount_preview(stage, _preview)
		_gear = _menu._column(body, 42, 12)
	else:
		for section in [_header, _brief, _gear]:
			_clear(section)
	if _opponent != data.enemy.id:
		_opponent = data.enemy.id
		_preview.show_enemy(data.enemy)
	_text(_header, "烽火试炼    第 %d 站" % _round, 34, Ink.GOLD)
	var progress := "连胜 %d / %d    达标后可继续" % [_run.wins, TrialRun.GOAL]
	if _run.wins >= TrialRun.GOAL:
		progress = "已达标    连胜 %d 站" % _run.wins
	_text(_header, progress, 23, Ink.TEXT).size_flags_horizontal = SIZE_EXPAND_FILL
	var last := _run.last_result
	if not last.is_empty():
		_text(_header, "上战    受伤 %d    余火 +%d" % [last.taken, last.earned], 23, Ink.QUIET)
	_text(_header, "本局余火   %d" % _run.embers, 29, Ink.GOLD).name = "TrialEmbers"
	_encounter(_brief, data)
	_forge(_gear, data.player)

func _text(parent: Control, value: String, px: int, color := Ink.TEXT) -> Label:
	var label := _menu._label(value, px, color)
	parent.add_child(label)
	return label

func _elements(values: Array) -> String:
	var names := PackedStringArray()
	for value in values:
		names.append(EBTypes.element_name_zh(value))
	return "、".join(names) if not names.is_empty() else "无"

func _divider(parent: Control) -> void:
	var line := ColorRect.new()
	line.color = UI.SEAM
	line.custom_minimum_size.y = 1
	line.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(line)

func _encounter(parent: VBoxContainer, data: Dictionary) -> void:
	var enemy: Dictionary = data.enemy
	var title := _menu._row(parent, 12)
	_text(title, enemy.name_zh, 44).size_flags_horizontal = SIZE_EXPAND_FILL
	_text(title, "Lv.%d" % enemy.level, 25, Ink.QUIET)
	_text(parent, "生命 %d      攻击 %d" % [enemy.max_hp, enemy.attack], 25).name = "TrialOpponent"
	var blade := _menu._row(parent, 8)
	_text(blade, Affinity.enemy_weapon(enemy), 22)
	blade.add_child(Glyph.new(Glyph.Kind.ELEMENT, enemy.element, 26))
	var timing := "持续" if EBTypes.element_is_sustained(enemy.element) else "即时"
	_text(blade, "%s   ·   %s" % [EBTypes.element_name_zh(enemy.element), timing], 22, Glyph.COLORS[enemy.element])
	_text(parent, "抗性   %s      弱点   %s" % [
		_elements(enemy.resistances), _elements(EBEnemyCatalog.weaknesses(enemy))], 23, Ink.QUIET).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_divider(parent)
	_text(parent, RISKS[data.risk], 27, Ink.GOLD).name = "TrialRisk"
	# Trial enchantments change each circuit. Read the stance, not the hue.
	var tip: String = HINTS.get(enemy.id, HINTS[enemy.archetype])
	if data.risk == Risk.LESSON:
		tip = "举盾挡下三连斩，破防后左右划动反击。抗冰盾可抵消寒冰附伤。"
	_text(parent, tip, 23).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_divider(parent)
	var direct: Dictionary = data.direct
	var guard: Dictionary = data.guard
	var block := "格挡 %d" % (guard.instant + guard.sustained) if guard.blocked else "不可格挡"
	_text(parent, "最重兵刃    直击 %d      %s" % [
		direct.physical + direct.instant + direct.sustained, block], 24, Ink.LOSS).name = "TrialIncoming"
	var hit: Dictionary = data.strike
	var edge := "   ·   克制" if hit.strong else ("   ·   被抵抗" if hit.resisted else "")
	_text(parent, "我方破防首击    即时 %d      持续 %d%s" % [
		data.player.attack + hit.instant, hit.sustained, edge], 24, Ink.GAIN).name = "TrialStrike"
	_text(parent, "预估按持续伤害全部生效计算", 20, Ink.QUIET)
	var space := Control.new()
	space.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(space)
	if _run.wins > 0:
		var caption := "取消添烽" if _run.stoked else "添烽"
		stoke = _menu._btn("%s   敌攻击 +%d%%   胜后余火 +%d" % [
			caption, TrialRun.STOKE_PERCENT, TrialRun.STOKE_BONUS], Vector2(0, 64), UI.FILTER)
		stoke.name = "TrialStoke"
		stoke.set_pressed_no_signal(_run.stoked)
		stoke.disabled = _run.fighting
		stoke.pressed.connect(_toggle_stoke)
		parent.add_child(stoke)
	fight = _menu._btn("出战    ·    胜后获得 %d 余火" % data.income, Vector2(0, 80), UI.PRIMARY)
	fight.name = "TrialFight"
	fight.disabled = _run.fighting
	fight.pressed.connect(_request_fight)
	parent.add_child(fight)
	_text(parent, "战败或撤退从头开始，不影响角色存档", 20, Ink.QUIET).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _forge(parent: VBoxContainer, player: Dictionary) -> void:
	var row := _menu._row(parent, 18)
	_text(row, "本局整备", 35).size_flags_horizontal = SIZE_EXPAND_FILL
	var low: bool = player.hp * 3 <= player.max_hp
	_text(row, "生命  %d / %d" % [player.hp, player.max_hp], 28, Ink.LOSS if low else Ink.GAIN).name = "TrialHealth"
	var rail := ColorRect.new()
	rail.color = UI.SEAM
	rail.custom_minimum_size.y = 9
	parent.add_child(rail)
	var fill := ColorRect.new()
	fill.anchor_right = float(player.hp) / player.max_hp
	fill.anchor_bottom = 1.0
	fill.color = Ink.LOSS if low else Ink.GAIN
	rail.add_child(fill)
	var helm := EBItemCatalog.get_item(_run.kit[S.HELM])
	_text(parent, "固定头盔    %s    生命 +%d     伤口带入下站，盾牌每战修复" % [
		helm.name_zh, helm.health * TrialRun.HP_PER_POINT], 21, Ink.QUIET).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var status := "每站可换装或包扎一次，未用余火保留"
	if _run.prepared:
		status = "本站已整备，下站可再次换装或包扎"
	_text(parent, status, 24, Ink.GAIN if _run.prepared else Ink.TEXT)
	_text(parent, "当前装备    →    换装后    ·    数值为整套属性", 21, Ink.QUIET)
	for slot in TrialRun.GEAR:
		_upgrade_row(parent, slot, player)
	mend = _menu._btn("包扎    恢复 %d 生命    ·    %d 余火" % [
		_run.mend_amount(), TrialRun.MEND_COST] if player.hp < player.max_hp else "生命已满，无需包扎",
		Vector2(0, 68))
	mend.name = "TrialMend"
	mend.disabled = not _run.can_mend()
	mend.pressed.connect(_mend)
	parent.add_child(mend)

func _piece(row: HBoxContainer, id: String, player: Dictionary) -> void:
	var item := EBItemCatalog.get_item(id)
	row.add_child(Art.thumbnail(id, 68))
	var lines := _menu._column(row, 1, 2)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	_text(lines, item.name_zh, 24)
	match item.slot:
		S.WEAPON:
			_text(lines, "攻击 %d    %s" % [player.attack, item.rarity_label], 21, Ink.QUIET)
			var element := EBTypes.element_name_zh(player.element)
			if player.element_power:
				element += " +%d" % player.element_power
			_text(lines, element, 21, Glyph.COLORS[player.element])
		S.SHIELD:
			_text(lines, "盾防 %d" % player.shield, 22, Ink.QUIET)
			_text(lines, "抗性  " + _elements(player.resistances), 21, Ink.ICE).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		S.ARMOR:
			_text(lines, "生命 %d" % player.hp, 22, Ink.QUIET)
			_text(lines, "上限 %d" % player.max_hp, 21, Ink.GAIN)

func _upgrade_row(parent: VBoxContainer, slot: int, player: Dictionary) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UI.rule(Color.TRANSPARENT, UI.SEAM, 6, SIDE_TOP))
	parent.add_child(panel)
	var row := _menu._row(panel, 9)
	_piece(row, _run.kit[slot], player)
	var quote := _run.offer(slot)
	if quote.is_empty():
		_text(row, "已到最高阶", 23, Ink.GOLD)
		return
	_text(row, "→", 24, Ink.QUIET)
	_piece(row, quote.id, quote.after)
	var buy := _menu._btn("换装  %d 余火" % quote.cost, Vector2(154, 70))
	buy.add_theme_font_size_override("font_size", 22)
	buy.name = "TrialUpgrade%d" % slot
	buy.size_flags_vertical = SIZE_SHRINK_CENTER
	var item := EBItemCatalog.get_item(quote.id)
	buy.accessibility_name = "换装%s%s，消耗 %d 余火" % [item.get("rarity_label", ""), item.name_zh, quote.cost]
	buy.disabled = not quote.available
	buy.pressed.connect(_upgrade.bind(slot))
	row.add_child(buy)
	upgrades[slot] = buy

func _result() -> void:
	var center := CenterContainer.new()
	center.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(center)
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 20)
	center.add_child(panel)
	panel.custom_minimum_size.x = 850
	var last := _run.last_result
	var row := _menu._row(panel, 22)
	row.add_child(Art.portrait(last.id, 128))
	var summary := _menu._column(row, 1, 10)
	summary.alignment = BoxContainer.ALIGNMENT_CENTER
	_text(summary, "烽火试炼    ·    %s" % ("已撤退" if last.retreated else "战败"), 35, Ink.GOLD)
	_text(summary, "第 %d 站    %s        本局连胜 %d 站" % [_round, last.name, _run.wins], 26)
	_divider(panel)
	_text(panel, "最后一战    造成伤害 %d      受伤 %d" % [last.dealt, last.taken], 24)
	_text(panel, "招架 %d      闪避 %d      格挡 %d" % [last.parries, last.dodges, last.blocks], 23, Ink.QUIET)
	_text(panel, "重新开始将重置本局装备和余火，角色存档不变。", 22, Ink.QUIET)
	restart = _menu._btn("重新开始    ·    第 1 站", Vector2(0, 78), UI.PRIMARY)
	restart.name = "TrialRestart"
	restart.pressed.connect(_restart)
	panel.add_child(restart)

func _ready_to_act() -> bool:
	return is_visible_in_tree() and not is_queued_for_deletion() and _round == _run.round_number \
		and not _run.ended and not _run.fighting and fight != null and not fight.disabled

func _request_fight() -> void:
	if _ready_to_act():
		fight.disabled = true
		fight_requested.emit()

func _toggle_stoke() -> void:
	if _ready_to_act() and _run.set_stoked(not _run.stoked):
		_refresh()

func _upgrade(slot: int) -> void:
	if _ready_to_act() and _run.upgrade(slot):
		_menu.selection_pressed.emit()
		_refresh()

func _mend() -> void:
	if _ready_to_act() and _run.mend():
		_menu.selection_pressed.emit()
		_refresh()

func _restart() -> void:
	if is_visible_in_tree() and not is_queued_for_deletion() and _run.reset():
		_refresh()
