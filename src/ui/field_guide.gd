extends HBoxContainer

## A small, offline reference. Use the live rune templates and equipment
## snapshot so an explanation cannot show a different gesture or loadout.
const Glyph := preload("res://src/ui/effect_glyph.gd")
const Ink := preload("res://src/ui/gear_readout.gd")
const UI := preload("res://src/ui/citadel_style.gd")
const Strokes := preload("res://src/ui/stroke_strip.gd")
const D := EBTypes.Dir8
const E := EBTypes.Element
const EXAMPLES := {
	"三连": [D.RIGHT, D.LEFT, D.RIGHT],
	"四连": [D.LEFT, D.LEFT, D.RIGHT, D.RIGHT],
	"五连": [D.LEFT, D.RIGHT, D.UP, D.DOWN, D.RIGHT],
}
const TOPICS := {
	"读招与防守": [
		["看手，不只看剑", "冷白预警可以招架。琥珀预警适合举盾。红光会破盾，优先看屏幕右上角的闪避方向。"],
		["招架", "双向箭头亮起时，沿线任意方向短划。巨人横扫能接，举过头顶的重砸不能接。接住末刀才能反击，贴近命中时划准可得「精准招架」。"],
		["宽松招架", "默认开启。可在设置中关闭提示，恢复较短的时机和较严格的角度、划动距离。两种模式的精准判定相同。"],
		["格挡与闪避", "按住盾会消耗耐久。最后一格仍能挡住物理攻击；破盾后改用闪避、招架或圣盾术。点击左右箭头短闪，按住稍久，换动作就结束闪避。"],
		["键盘与鼠标", "按住左键划剑，A / D 闪避，空格举盾，Q 必杀，R 施法。Esc 暂停。"],
	],
	"反击与连招": [
		["连闪破防", "整套没挨打，最后两击都闪开就会进入慢镜。连闪三击以上，破绽更久。直接来回划剑，或点蓝圈突刺。"],
		["练三种收尾", "按住来回划，碰到对手再换向。提前划只保留最近一刀，同向再斩要抬指。可以换起手，保持相对方向。"],
		["交刃和蓝圈", "双剑相持时快速连点。蓝圈出现时点中圈内才是突刺。躲开重击后也可能亮圈，错过时准备接下一招。"],
		["必杀", "每场限用一次。蓄满后震开敌人，趁失衡继续划击。使用后怒气不再积攒，换阶段也不刷新。"],
	],
	"元素与抗性": [],
	"画符与戒指": [],
	"旅途与整备": [
		["出发", "左侧拖动行走，右侧拖动看向。靠近光环点击交互，用「!」先看对手。电脑用 WASD、Shift 和 E。在「旅程」查看岔路、重练攻防和开启新旅程。"],
		["换装", "普通、精良、稀有、史诗、传说表示武器获取难度，不重复加攻击。敌人兵器的物伤看类型和握距，拳脚与盾击不吃兵器加成。"],
		["受伤后", "探索时在「装备」使用药水。战斗中可画出已装备的治疗符文，或用带吸血的兵器反击。"],
		["经验去哪了？", "战后经验均分给五件装备。精通后这件不再吸收经验，换用未精通的装备可继续成长。精通得 1 点，升级得 2 点，在「属性」确认分配。"],
		["战记与试炼", "完成探索决斗会记录战绩。烽火试炼则是独立连战，伤口带到下站，资源只在本局使用。调试版还可以在图鉴中借装试战。"],
	],
}

var _menu: EBArmoryMenu
var _page: VBoxContainer
var _buttons := {}

func setup(menu: EBArmoryMenu) -> void:
	_menu = menu
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 24)
	var sections := menu._column(self, 24, 12)
	for key in TOPICS:
		var button := menu._btn(key, Vector2(0, 80), UI.ENTRY)
		button.add_theme_font_override("font", UI.theme().get_font(&"font", UI.HEADING))
		button.add_theme_font_size_override("font_size", 27)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sections.add_child(button)
		button.pressed.connect(_open.bind(key))
		_buttons[key] = button
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.rule(Color.TRANSPARENT, UI.SEAM, 30, SIDE_LEFT))
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 76
	add_child(panel)
	_page = VBoxContainer.new()
	_page.add_theme_constant_override("separation", 18)
	panel.add_child(_page)
	_open("读招与防守")

func _text(text: String, size_px: int, color: Color) -> void:
	var label := _menu._label(text, size_px, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_page.add_child(label)

func _open(topic: String) -> void:
	for key in _buttons:
		_buttons[key].set_pressed_no_signal(key == topic)
	for child in _page.get_children():
		child.free()
	_text(topic, 41, Ink.TEXT)
	for entry in TOPICS[topic]:
		_text(entry[0], 27, Ink.GOLD)
		if entry[0] == "练三种收尾":
			var line := _menu._row(_page, 26)
			for combo in EXAMPLES:
				line.add_child(_menu._label(combo, 23, Ink.QUIET))
				var example := Strokes.new(EXAMPLES[combo], 46, Ink.TEXT)
				example.size_flags_horizontal = SIZE_EXPAND_FILL
				line.add_child(example)
		_text(entry[1], 24, Ink.TEXT)
	var stats := _menu._prog.get_effective_stats()
	if topic == "元素与抗性":
		_text("举盾挡物理，抗性挡附伤。装备上的抗性不需要举盾也有效。闪避或招架成功时两部分都不会命中。", 24, Ink.TEXT)
		for el in range(E.FIRE, E.DRAIN + 1):
			var row := _menu._row(_page, 20)
			row.add_child(Glyph.new(Glyph.Kind.ELEMENT, el, 40))
			row.add_child(_menu._label(EBTypes.element_name_zh(el), 25, Glyph.COLORS[el]))
			var description := _menu._label(Ink.Affinity.weapon_description(el), 23)
			description.size_flags_horizontal = SIZE_EXPAND_FILL
			row.add_child(description)
			if stats.element == el:
				row.add_child(_menu._label("现装  +%d" % stats.element_power, 22, Ink.GOLD))
			var resisted := EBTypes.element_is_resisted(el, stats.resistances)
			row.add_child(_menu._label("已有抗性" if resisted else "没有抗性", 22, Ink.GAIN if resisted else Ink.QUIET))
		_text("全元素抗性不含吸血。武器附伤只在反击和突刺生效；冰刃不减速，减速来自寒冰术。", 23, Ink.QUIET)
	elif topic == "画符与戒指":
		_text("魔法槽满后点右上角，从亮点起笔，一笔画完再松手。画符时来招放慢两成，被击中仍会打断。", 24, Ink.TEXT)
		for sid in range(EBTypes.SpellId.FIRE, EBTypes.SpellId.DARK + 1):
			var row := _menu._row(_page, 20)
			row.add_child(Glyph.new(Glyph.Kind.RUNE, sid, 58))
			row.add_child(_menu._label(EBTypes.spell_name_zh(sid), 25, Glyph.rune_color(sid)))
			var description := _menu._label(Glyph.rune_effect(sid), 23)
			description.size_flags_horizontal = SIZE_EXPAND_FILL
			row.add_child(description)
			for spell in stats.spells:
				if spell.id == sid:
					row.add_child(_menu._label("现装   %d 级" % spell.level, 22, Ink.GAIN))
