extends Node

## Twelve original 3D real-time cutscene chapters spanning the generational
## Bloodline revenge arc and the ancient-tech subterranean twist.
## One clock owns all doubles, props, cameras, title cards and audio.
signal finished

const Stage := preload("res://src/world/ash_stage.gd")
const Relics := preload("res://src/world/ash_relics.gd")
const Hands := preload("res://src/world/ash_hands.gd")
const Foley := preload("res://src/world/ash_foley.gd")
const UI := preload("res://src/ui/citadel_style.gd")

const GUARD := Vector3(0, 0, -10.25)
const THRONE := Vector3(0, 12.61, -113.2)
const SEAT := Vector3(0, 12.64, -115.95)
const DAIS := Vector3(0, 12.60, -112.2)
const HALL := Vector3(0, 12.00, -107.2)
const COURT := Vector3(0, 12.035, -97.5)
const ROOF := Vector3(0, 25.01, -146.0)
const ALTAR := Relics.ALTAR
const CHOIR := Relics.CHOIR
const CHAMBER := Relics.CHAMBER
const TREE := Relics.TREE
const WARM := Stage.WARM
const COLD := Stage.COLD
const RED := Color("#ff593c")
const BIO := Color("#4cf5c8")
const FIRST := 0.66

## [shot_id, seconds, speaker, words]
## %s is replaced by the player's chosen bloodline name; {bl} by generation.
const SCRIPT := {
	"intro": [
		["crest", 3.6, "高塔之外   ·   %s氏先祖", "不死之王盘踞高塔千年。今日，由我来斩断这场暴政。"],
		["throne", 4.1, "不死之王", "数百年来，终于又有一个凡人敢走进黄金大殿。"],
		["oath", 3.7, "%s氏先祖", "我代表所有被奴役的世人而来！走下你的王座！"],
		["sentinel", 4.6, "暗黑骑士", "好大的胆子。想见吾王，先接下我的剑！"],
	],
	"sacrifice": [
		["disarm", 3.4, "不死之王", "够了。身手与意志皆属上乘——我们终于等来合适的血脉。"],
		["blade", 4.0, "不死之王", "永劫之刃，弑神之器。它需要最强的凡人血脉为它开锋。"],
		["execute", 4.2, "不死之王", "让复仇的誓言流传下去。待%s氏的后裔长成归来，再唤我苏醒。"],
		["years", 3.4, "二十年后", "%s氏   ·   第 1 代血脉"],
		["gate", 4.2, "%s", "先祖倒在这座高塔里。今日，我来替血脉讨还血债。"],
	],
	"gatekeeper": [
		["fallen_knight", 3.7, "暗黑骑士", "能击败我，证明%s氏这一代终于成熟了。"],
		["inner_gate", 3.8, "暗黑骑士", "黄金内殿已开。去吧，不死之王在王座上等你。"],
	],
	"king_rise": [
		["dais", 3.5, "不死之王", "你一路斩杀了我的守卫，可惜凡人终究只是凡人。"],
		["leap", 3.7, "不死之王", "来吧，%s氏的后裔——让我看看这一代长进了多少！"],
	],
	"return": [
		["fall", 2.8, "不死之王", "凭这点本事，还不足以动摇不朽者。"],
		["harvest", 3.2, "不死之王", "你的战意已归永劫之刃。或许下一代会更像样些。"],
		["years", 2.8, "二十年后", "%s氏   ·   第 {bl} 代血脉"],
		["heir", 3.2, "%s", "前辈倒在了王座前。这一代，由我终结这场轮回。"],
	],
	"pledge": [
		["kneel", 3.1, "不死之王", "明智之举。与其像先祖般化为尘土，不如立于不朽者身侧。"],
		["anoint", 3.4, "不死之王", "世上还有更古老、更狂妄的不朽者。随我一起，肃清他们。"],
		["dominion", 3.2, "不死之王", "从今往后，%s便是我麾下最锋利的暗黑之刃。"],
		["dark_end", 3.0, "暗黑结局   ·   王座之刃", "%s选择了跪降效忠。重返王座前，仍可改写命运。"],
	],
	"crown": [
		["slain", 3.4, "不死之王", "杀了我又如何……他们很快就会找上你……"],
		["console", 3.3, "%s", "黄金王座的扶手里……竟嵌着远古金属机关？"],
		["hologram", 4.5, "%s", "中世纪高塔之下，藏着远古文明的星图与秘密！"],
		["vision", 3.6, "%s", "地底方尖碑下封着三间禁室。唯有永劫之刃能解开封印。"],
		["heir_next", 3.4, "二十年后", "%s氏   ·   第 {bl} 代血脉"],
	],
	"altar": [
		["approach_obelisk", 2.5, "%s", "永劫之刃的共鸣，指向这座白色方尖碑。"],
		["insert_blade", 3.3, "%s", "以血脉之剑，启封地底禁室！"],
		["conduits", 2.6, "", "远古能量回路自祭坛奔涌而出，贯通无名者前庭。"],
		["doors_open", 2.8, "%s", "三道魂匣封室都开了。去会会沉睡在底下的不朽者。"],
	],
	"vault_open": [
		["converge", 3.2, "%s", "三名不朽守卫全数伏诛，封印尽碎！"],
		["chamber_reveal", 3.5, "%s", "那扇巨门后闪着幽绿冷光……是不死之王重生的密室！"],
	],
	"mech_drop": [
		["pods_pan", 3.3, "%s", "七座培养舱里全是王的躯壳……这就是他不死的真相！"],
		["drop_in", 3.6, "零号机甲", "警告：侵入神王重生圣殿。交还永劫之刃，领受处决。"],
	],
	"mech_eject": [
		["wreck", 3.2, "%s", "机甲倒下了……等等，里面还有人！"],
		["emerge", 3.7, "叛誓先祖", "%s氏这一代果然强横。我们世代的血，都在为王淬炼这把剑。"],
		["truth", 3.8, "叛誓先祖", "当年王座前我选择了跪下，替他守住密室。来吧，后辈！"],
	],
	"release": [
		["shatter", 3.8, "叛誓先祖", "他……一定会回来的。等他夺回永劫之刃，世间再无人能挡……"],
		["pods_die", 4.2, "%s", "他若敢来，我便在这里等他。断绝重生舱，终结这场骗局！"],
		["ascend", 4.2, "%s", "高塔的灯火熄灭了。%s氏的血誓，至此告一段落。"],
		["epilogue_card", 3.8, "终章？", "不朽者的阴影仍未散尽。可随时在「旅程」开启新周目 NG+。"],
	],
}

var shot := ""
var shot_time := 0.0
var duration := 0.0
var _game: Node
var _stage := Stage.new()
var _props := Relics.new()
var _sound := Foley.new()
var _hero := _stage.hero
var _king: EBSkinnedRig
var _knight: EBSkinnedRig
var _guard: EBSkinnedRig
var _mech: EBSkinnedRig
var _traitor: EBSkinnedRig
var _ancestor: EBSkinnedRig
var _trail := EBBladeTrail.new()
var _trail_on := false
var _layer := CanvasLayer.new()
var _shade := ColorRect.new()
var _speaker := Label.new()
var _words := Label.new()
var _card_title := Label.new()
var _card_sub := Label.new()
var _skip: Button
var _finger := -1
var _script: Array
var _chapter := "intro"
var _index := -1
var _done := false
var _name: String
var _generation := 1
var _previous_time := 0.0
var _clock := 0.0
var _shake := true

func setup(game: Node, chapter := "intro") -> void:
	_game = game
	_name = game.progression.slot_name
	_generation = maxi(1, absi(game.progression.bloodline))
	_shake = game.cam_director.shake_enabled
	if not SCRIPT.has(chapter):
		chapter = "intro"
	_chapter = chapter
	_script = SCRIPT[chapter]
	_layer.layer = 41
	add_child(_layer)
	add_child(_stage)
	_stage.setup(game, _layer)
	_stage.add_child(_props)
	_stage.add_child(_trail)
	_props.build(chapter, _name, maxi(2, _generation) if chapter in ["return", "crown"] else _generation)
	add_child(_sound)
	_sound.setup(game, chapter)
	var use_endless := chapter in ["altar", "vault_open", "mech_drop", "mech_eject", "release"]
	_stage.costume(game.progression.equipped, use_endless)

	if chapter in ["intro", "sacrifice", "king_rise", "return", "pledge", "crown"]:
		_king = _stage.extra("the_god_king")
		_king._mount_weapon("moonlight_greatsword", Color("#69d2ff"), 1.0, Color("#d8ecff"))
		_sound.cast("the_god_king", _king._model_key)
	if chapter in ["intro", "sacrifice", "gatekeeper"]:
		_knight = _stage.extra("the_dark_knight")
		if chapter == "gatekeeper":
			_stage.disarm(_knight, COURT)
			_sound.cast("the_dark_knight", _knight._model_key)
	if chapter in ["intro", "sacrifice"]:
		_ancestor = _stage.extra("knight", "#8d9bb0")
		_ancestor._mount_weapon("longsword", Color.TRANSPARENT)
		_ancestor._has_shield = true
		_ancestor._mount_shield("knight_shield", Color("#7c8796"))
	if chapter in ["sacrifice", "return"]:
		_guard = _stage.extra("iron_guard")
	if chapter in ["mech_drop", "mech_eject"]:
		_mech = _stage.extra("zero_mech")
		_sound.cast("zero_mech", _mech._model_key)
	if chapter in ["mech_eject", "release"]:
		_traitor = _stage.extra("archarin")
		_sound.cast("archarin", _traitor._model_key)

	if chapter == "sacrifice" and not game.castle.gates.gate_entry.visible:
		var grille := Node3D.new()
		grille.position = Vector3(0, 0, -14)
		_stage.add_child(grille)
		EBCastleMap.Dressing.portcullis(grille, 5.6, 5.2, false)

	_build_subtitles()
	get_viewport().size_changed.connect(_fit)
	_advance()
	_direct(0.0)

func _build_subtitles() -> void:
	for label in [_speaker, _words, _card_title, _card_sub]:
		label.theme = UI.theme()
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var serif: bool = label in [_words, _card_title]
		label.add_theme_font_override("font", Stage.face(serif))
		label.add_theme_color_override("font_color", UI.GOLD if label in [_speaker, _card_title] else UI.TEXT)
		label.add_theme_color_override("font_outline_color", Color("#04090ed4"))
		label.add_theme_constant_override("outline_size", 8 if label == _card_title else 6)
		_layer.add_child(label)
	_speaker.add_theme_font_size_override("font_size", 27)
	_words.add_theme_font_size_override("font_size", 36)
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_title.add_theme_font_size_override("font_size", 76)
	_card_sub.add_theme_font_size_override("font_size", 34)
	_card_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_title.hide()
	_card_sub.hide()

	_skip = UI.button("跳过", Vector2(152, 82), UI.LINK)
	_skip.theme = UI.theme()
	_skip.add_theme_font_override("font", Stage.face())
	_skip.add_theme_font_size_override("font_size", 26)
	_skip.pressed.connect(skip)
	_skip.draw.connect(_draw_skip)
	_layer.add_child(_skip)
	_shade.color = Color.BLACK
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.z_index = 1
	_layer.add_child(_shade)
	# Keep card text & skip button above the black veil on title-card shots.
	_card_title.z_index = 2
	_card_sub.z_index = 2
	_skip.z_index = 3
	_fit()

func _draw_skip() -> void:
	for x in [111, 121]:
		_skip.draw_polyline(PackedVector2Array([Vector2(x, 34), Vector2(x + 7, 41), Vector2(x, 48)]), UI.BRASS, 2.0, true)

func _fit() -> void:
	var screen := get_viewport().get_visible_rect().size
	var safe := Stage.safe_rect(get_viewport())
	var matte := clampf(0.5 - screen.aspect() / 4.45, 0.058, 0.112)
	_stage.veil.set_shader_parameter("matte", matte)
	_skip.position = Vector2(safe.end.x - 185, safe.position.y + 7)
	var baseline := minf(safe.end.y - 45.0, screen.y * (1.0 - matte) - 50.0)
	_words.size = Vector2(safe.size.x - 96, 82)
	_words.position = Vector2(safe.position.x + 48, baseline - 40)
	_speaker.size = Vector2(safe.size.x - 96, 48)
	_speaker.position = _words.position - Vector2(0, 40)
	_card_title.size = Vector2(safe.size.x - 96, 110)
	_card_title.position = Vector2(safe.position.x + 48, screen.y * 0.42 - 55)
	_card_sub.size = Vector2(safe.size.x - 160, 90)
	_card_sub.position = Vector2(safe.position.x + 80, screen.y * 0.56 - 20)

func _fmt(raw: String) -> String:
	return raw.replace("%s", _name).replace("{bl}", str(maxi(2, _generation) if _chapter in ["return", "crown"] else _generation))

func _is_card() -> bool:
	return shot in ["years", "heir_next", "dark_end", "epilogue_card"]

func _advance() -> void:
	_index += 1
	if _index == _script.size():
		skip()
		return
	var take: Array = _script[_index]
	shot = take[0]
	duration = take[1]
	_speaker.text = _fmt(take[2])
	_words.text = _fmt(take[3])
	_sound.voice.clear_scene()
	_stage.cut()
	_trail.clear_trail()
	_trail_on = false
	_props.show_take(shot)
	var card := _is_card()
	_card_title.visible = card
	_card_sub.visible = card
	_speaker.visible = not card
	_words.visible = not card
	if card:
		_card_title.text = _speaker.text
		_card_sub.text = _words.text

	match shot:
		"crest":
			_stage.place(_ancestor, Vector3(0, 0, -2.5), PI, "walk", true)
			_stage.light(_stage.key, TREE + Vector3(0.65, 0.45, 0.72), WARM, 2.0, 4.0)
			_stage.light(_stage.edge, Vector3(-1.4, 2.2, -4.0), COLD, 3.2, 6.0)
		"throne", "oath", "sentinel":
			_stage.place(_king, SEAT, 0.0, "idle", true)
			Hands.throne_sit(_king, 0.0)
			_stage.place(_knight, HALL + Vector3(-1.85, 0.0, 0.2), 0.16, "walk" if shot == "sentinel" else "idle", true)
			_stage.place(_ancestor, HALL + Vector3(0.0, 0.0, 3.6), PI, "idle", true)
			_stage.light(_stage.key, THRONE + Vector3(-2.1, 3.0, 2.6), UI.GOLD, 5.8, 9.0)
			_stage.light(_stage.edge, THRONE + Vector3(1.5, 2.3, -1.2), RED, 5.4, 7.0)
			_stage.light(_stage.fill, HALL + Vector3(0.2, 2.2, 3.6), COLD, 2.6, 7.0)
		"disarm", "blade", "execute":
			_stage.place(_ancestor, HALL + Vector3(0.0, 0.0, 1.5), PI, "collapse", false)
			_ancestor.advance_pose(0.75)
			_stage.place(_king, HALL + Vector3(0.0, 0.0, -1.25 if shot == "disarm" else -0.45), 0.0,
				"walk" if shot == "disarm" else "idle", true)
			_stage.place(_knight, HALL + Vector3(-2.35, 0.0, 0.55), 0.45, "idle", true)
			_stage.light(_stage.key, HALL + Vector3(-1.8, 2.6, 0.6), COLD, 5.5, 8.5)
			_stage.light(_stage.edge, HALL + Vector3(1.6, 2.4, -1.2), UI.GOLD, 4.8, 8.0)
			_stage.light(_stage.fill, HALL + Vector3(0.0, 1.4, 2.2), RED, 2.8, 6.0)
		"gate", "heir":
			_stage.place(_guard, GUARD, 0.0, "idle", true)
			_stage.place(_hero, Vector3(0, 0, 1.25), PI, "walk", true)
			_stage.light(_stage.key, Vector3(-2.14, 2.95, -1.2), WARM, 4.2, 7.5)
			_stage.light(_stage.edge, Vector3(1.15, 2.65, -3.7), COLD, 5.0, 6.5)
			_stage.light(_stage.fill, GUARD + Vector3(-1.7, 1.75, 0.96), WARM, 2.4, 5.0)
		"fallen_knight", "inner_gate":
			_stage.place(_hero, COURT + Vector3(-0.95, 0, 1.45), 2.55, "idle", true)
			_stage.place(_knight, COURT + Vector3(0.45, 0, -0.40), -0.45, "collapse", false)
			_knight.advance_pose(0.76)
			_stage.light(_stage.key, COURT + Vector3(-1.1, 2.1, 1.8), UI.GOLD, 4.2, 6.5)
			_stage.light(_stage.edge, COURT + Vector3(0.9, 2.5, -3.4), UI.GOLD, 6.8, 8.5)
			_stage.light(_stage.fill, COURT + Vector3(1.5, 0.8, 0.5), RED, 2.1, 5.0)
		"dais", "leap":
			_stage.place(_king, SEAT if shot == "dais" else DAIS, 0.0, "idle", true)
			if shot == "dais":
				Hands.throne_sit(_king, 0.0)
			_stage.place(_hero, HALL + Vector3(0.0, 0.0, 2.4), PI, "idle", true)
			_stage.light(_stage.key, THRONE + Vector3(-2.0, 3.2, 3.2), UI.GOLD, 6.2, 10.0)
			_stage.light(_stage.edge, THRONE + Vector3(1.8, 2.1, -1.6), COLD, 4.8, 7.5)
			_stage.light(_stage.fill, HALL + Vector3(0.0, 1.8, 2.4), WARM, 2.8, 6.5)
		"fall", "harvest":
			_stage.place(_hero, HALL + Vector3(0.0, 0.0, 1.45), PI, "collapse", false)
			_hero.advance_pose(0.78)
			_stage.place(_king, HALL + Vector3(0.0, 0.0, -1.20 if shot == "fall" else -0.45), 0.0,
				"walk" if shot == "fall" else "idle", true)
			_stage.light(_stage.key, HALL + Vector3(-1.8, 2.4, 0.8), COLD, 5.4, 8.5)
			_stage.light(_stage.edge, HALL + Vector3(1.4, 2.2, -1.4), RED, 5.2, 7.5)
		"kneel", "anoint", "dominion":
			if shot != "dominion":
				_stage.place(_king, HALL + Vector3(0.0, 0.0, -1.20 if shot == "kneel" else -0.55), 0.0,
					"walk" if shot == "kneel" else "idle", true)
				_stage.place(_hero, HALL + Vector3(0.0, 0.0, 1.25), PI, "idle", false)
				Hands.kneel_pose(_hero, 1.0)
			else:
				_stage.place(_king, SEAT, 0.0, "idle", true)
				Hands.throne_sit(_king, 0.0)
				_stage.place(_hero, DAIS + Vector3(-1.95, 0.0, -1.6), 0.14, "idle", true)
			_stage.light(_stage.key, HALL + Vector3(-2.0, 3.0, -1.2), UI.GOLD, 5.4, 10.0)
			_stage.light(_stage.edge, THRONE + Vector3(1.5, 2.3, -1.4), RED, 5.6, 8.0)
			_stage.light(_stage.fill, HALL + Vector3(-1.6, 1.8, 1.2), COLD, 3.1, 7.0)
		"slain":
			_stage.place(_king, ROOF, -0.1, "death", true)
			_stage.place(_hero, ROOF + Vector3(-0.76, 0, 1.65), 2.65, "idle", true)
			_stage.light(_stage.key, ROOF + Vector3(-2.0, 2.6, 1.5), UI.GOLD, 5.7, 7.0)
			_stage.light(_stage.edge, ROOF + Vector3(0.97, 2.3, -1.07), COLD, 7.8, 7.5)
		"console", "hologram", "vision":
			_stage.place(_hero, DAIS + Vector3(0.42, 0.0, -1.25) if shot == "console" else THRONE + Vector3(-1.1, -0.60, 4.4),
				-0.75 if shot == "console" else 2.82, "idle", true)
			_stage.light(_stage.key, THRONE + Vector3(0.0, 4.2, 1.9), COLD, 6.4, 12.0)
			_stage.light(_stage.edge, THRONE + Vector3(-2.4, 2.4, -1.8), UI.GOLD, 3.4, 8.0)
			_stage.light(_stage.fill, THRONE + Vector3(1.2, 1.6, -2.0), COLD, 4.2, 6.0)
		"approach_obelisk", "insert_blade", "conduits", "doors_open":
			_stage.place(_hero, ALTAR + Vector3(0.0, 0.0, 1.48), PI, "idle", false)
			_stage.light(_stage.key, ALTAR + Vector3(0.0, 2.8, 1.6), COLD, 5.8, 11.0)
			_stage.light(_stage.edge, ALTAR + Vector3(-2.0, 1.4, -2.5), UI.GOLD, 3.4, 8.0)
			_stage.light(_stage.fill, CHOIR + Vector3(-7.0, 3.2, -3.0), COLD, 5.6, 22.0)
		"converge", "chamber_reveal":
			_stage.place(_hero, Vector3(1.5, -5.0, -93.4), PI, "idle", true)
			_stage.light(_stage.key, Vector3(1.5, -2.2, -94.0), BIO, 4.8, 14.0)
			_stage.light(_stage.edge, Vector3(-5.0, -2.0, -93.5), UI.GOLD, 3.6, 12.0)
		"pods_pan", "drop_in":
			_stage.place(_hero, CHAMBER + Vector3(0.0, 0.0, 4.2), PI, "idle", true)
			_stage.place(_mech, CHAMBER + Vector3(0.0, 6.2 if shot == "drop_in" else 0.0, -0.2), 0.0, "idle", true)
			if shot == "pods_pan":
				_mech.hide()
			_stage.light(_stage.key, CHAMBER + Vector3(0.0, 3.8, -2.0), BIO, 6.2, 15.0)
			_stage.light(_stage.edge, CHAMBER + Vector3(-2.6, 2.2, 2.4), COLD, 4.2, 11.0)
			_stage.light(_stage.fill, CHAMBER + Vector3(2.2, 1.8, -4.5), UI.GOLD, 2.4, 9.0)
		"wreck", "emerge", "truth":
			_stage.place(_hero, CHAMBER + Vector3(0.0, 0.0, 3.4), PI, "idle", true)
			_stage.place(_mech, CHAMBER + Vector3(0.0, 0.0, -0.5), 0.0, "death", true)
			_mech.advance_pose(0.45 if shot == "wreck" else 1.2)
			_stage.place(_traitor, CHAMBER + Vector3(0.0, 0.0, -0.2 if shot == "wreck" else 0.8), 0.0,
				"walk" if shot == "emerge" else "idle", true)
			if shot == "wreck":
				_traitor.hide()
			_stage.light(_stage.key, CHAMBER + Vector3(0.0, 3.4, -1.8), BIO, 5.4, 14.0)
			_stage.light(_stage.edge, CHAMBER + Vector3(-2.2, 2.0, 1.4), RED, 4.4, 10.0)
			_stage.light(_stage.fill, CHAMBER + Vector3(2.0, 1.6, 2.8), COLD, 3.2, 9.0)
		"shatter", "pods_die":
			_stage.place(_hero, CHAMBER + Vector3(-0.6, 0.0, 1.8) if shot == "shatter" else CHAMBER + Vector3(0.0, 0.0, -5.0),
				2.85 if shot == "shatter" else PI, "idle", true)
			_stage.place(_traitor, CHAMBER + Vector3(0.35, 0.0, -0.2), -0.35, "collapse", false)
			_traitor.advance_pose(0.78)
			if shot == "pods_die":
				_traitor.hide()
			_stage.light(_stage.key, CHAMBER + Vector3(0.0, 3.2, -3.5), BIO, 5.6, 15.0)
			_stage.light(_stage.edge, CHAMBER + Vector3(-2.4, 2.0, 1.6), COLD, 4.0, 10.0)
		"ascend":
			_stage.place(_hero, Vector3(0, 0, -4.0), 0.0, "walk", true)
			_stage.light(_stage.key, Vector3(-2.2, 3.2, 2.0), UI.GOLD, 4.8, 10.0)
			_stage.light(_stage.edge, Vector3(1.8, 2.6, -4.5), COLD, 3.8, 9.0)

func _process(delta: float) -> void:
	if _done or not _game:
		return
	_sound.mix()
	_clock += delta
	_previous_time = shot_time
	shot_time += delta
	while not _done and shot_time >= duration:
		shot_time -= duration
		_previous_time = -1.0
		_advance()
	if not _done:
		_direct(minf(shot_time, delta))

func _crossed(moment: float) -> bool:
	return _previous_time < moment and shot_time >= moment and shot_time - moment < 0.21

func _cue(at: float, key: String, gain := -7.0, pitch := 1.0) -> void:
	if _crossed(at):
		_sound.cue(key, gain, pitch)

func _direct(delta: float) -> void:
	var t := clampf(shot_time / maxf(0.01, duration), 0.0, 1.0)
	var s := smoothstep(0.0, 1.0, t)
	_stage.veil.set_shader_parameter("clock", _clock)
	var alpha := smoothstep(0.06, 0.34, shot_time) * smoothstep(0.04, 0.32, duration - shot_time)
	_words.modulate.a = alpha
	_speaker.modulate.a = alpha
	_card_title.modulate.a = alpha
	_card_sub.modulate.a = alpha

	if _is_card():
		_shade.color.a = 1.0
		_cue(0.18, "toll", -4.5, 0.92 if shot in ["dark_end", "epilogue_card"] else 1.0)
		_stage.frame(Vector3(0, 4, 8), Vector3(0, 3, 0), 42.0)
		return

	_shade.color.a = 1.0 - smoothstep(0.0, 0.45, shot_time) if _index == 0 else 0.0
	if _index == _script.size() - 1:
		_shade.color.a = maxf(_shade.color.a, 1.0 - smoothstep(0.0, 0.42, duration - shot_time))

	match shot:
		"crest":
			_props.wind(shot_time)
			_ancestor.position = Vector3(0, 0, lerpf(1.4, -3.4, s))
			_ancestor.advance_pose(delta)
			_cue(0.30, "toll", -6.0, 0.96)
			_stage.frame(TREE + Vector3(0.56 - 0.35 * s, 0.25 + 0.30 * s, 1.10 + 1.2 * s),
				TREE.lerp(Vector3(0, 1.8, -5.0), s), 44.0, 0.48, 0.08)
		"throne":
			if _crossed(0.42):
				_sound.voice.story_line("proclamation")
			var stress := _sound.voice.expression((shot_time - 0.42) * 0.95)
			Hands.throne_sit(_king, 0.0, stress)
			_stage.frame(SEAT + Vector3(-2.6 + 2.4 * s, 1.45 - 0.15 * s, 6.4 - 2.0 * s),
				SEAT + Vector3(0, 1.22, 0.2), 38.0, 0.50, 0.06)
		"oath":
			Hands.throne_sit(_king, 0.0)
			var raise := smoothstep(0.18, 0.65, t)
			Hands.body(_ancestor, 0.05, Vector3(-0.08 * raise, -0.18 * raise, 0), Vector3(-0.18, 0.08, 0))
			Hands.hold(_ancestor, _ancestor.position + Vector3(-0.35, 1.55 + 0.35 * raise, -0.65),
				Vector3(-0.15, 0.72, -0.68))
			_cue(0.32, "blade_draw", -6.0, 1.05)
			_stage.frame(_ancestor.position + Vector3(1.55 - 0.45 * s, 1.48, 2.35 - 0.5 * s),
				SEAT + Vector3(0, 1.3, 1.2), 40.0, 0.54, 0.05)
		"sentinel":
			Hands.throne_sit(_king, 0.0)
			var step_in := smoothstep(0.12, 0.65, t)
			_knight.position = HALL + Vector3(lerpf(-1.85, 0.0, step_in), 0.0, lerpf(0.2, 1.15, step_in))
			_knight.rotation.y = lerpf(0.16, 0.0, step_in)
			if t >= 0.65 and _knight._pose == "walk":
				_knight.play_pose("idle")
			_knight.advance_pose(delta)
			_cue(0.55, "blade_draw", -5.0, 0.86)
			_cue(1.60, "step", -8.0, 0.90)
			_stage.frame(_knight.position + Vector3(1.45 - 0.75 * s, 1.55, 3.6 - 0.8 * s),
				_knight.position + Vector3(0, 1.45, 0), 36.0, 0.50, 0.07)
		"disarm":
			var walk := smoothstep(0.10, 0.85, t)
			_king.position = HALL + Vector3(0, 0.0, lerpf(-1.25, -0.45, walk))
			if t >= 0.85 and _king._pose == "walk":
				_king.play_pose("idle")
			_king.advance_pose(delta)
			_cue(0.30, "step", -9.0, 0.82)
			_cue(1.45, "step", -9.0, 0.80)
			_stage.frame(HALL + Vector3(-2.3 + 0.9 * s, 1.45, 2.6 - 0.4 * s),
				_ancestor.position + Vector3(0, 1.05, -0.5), 37.0, 0.52, 0.08)
		"blade":
			var lift := smoothstep(0.12, 0.72, t)
			Hands.body(_king, 0.04, Vector3(-0.10 * lift, -0.22 * lift, 0), Vector3(0.06, 0.14 * lift, 0))
			Hands.hold(_king, _king.position + Vector3(-0.46, 1.52 + 0.58 * lift, 0.55),
				Vector3(-0.18, 0.96, 0.22))
			_cue(0.28, "blade_draw", -4.0, 0.95)
			_cue(0.85, "surge", -9.0, 1.12)
			_stage.key.light_energy = 5.5 + 6.5 * lift
			_stage.frame(_king.position + Vector3(-1.35 + 0.8 * s, 1.68 + 0.22 * lift, 2.55 - 0.35 * s),
				_king.position + Vector3(-0.22, 1.78 + 0.25 * lift, 0.35), 33.0, 0.48, 0.10)
		"execute":
			var drain := smoothstep(0.42, 0.94, t)
			Hands.impale_strike(_king, t)
			if t >= 0.22 and t <= 0.48:
				if not _trail_on:
					_trail_on = true
					_trail.begin_swing(COLD, 1.0)
				_trail.push_segment(_king.blade_base.global_position, _king.blade_tip.global_position, true)
			_trail.update_ribbon(delta)
			_props.burst_sparks(_ancestor.position + Vector3(0, 1.0, 0), drain, true)
			_props.pulse_shock(_ancestor.position, clampf((t - 0.42) * 2.2, 0.0, 1.0), COLD, 3.6)
			_cue(1.15, "heavy_slash", -4.0, 0.82)
			_cue(1.50, "surge", -5.0, 0.94)
			var shake := sin(shot_time * 48.0) * (1.0 - drain) * 2.2 if _shake and t > 0.40 else 0.0
			_stage.frame(_ancestor.position + Vector3(2.25 - 0.55 * s, 1.48, 2.6 - 0.4 * s),
				_ancestor.position + Vector3(0, 1.05, -0.5), 36.0, 0.50, 0.06, shake)
		"gate", "heir":
			_hero.position = Vector3(0, 0, lerpf(2.4, -4.6, s))
			_hero.advance_pose(delta)
			_guard.advance_pose(delta)
			_cue(0.45, "step", -10.0, 0.96)
			_cue(1.45, "step", -10.0, 0.98)
			_stage.veil.set_shader_parameter("dawn", 0.28 * s)
			_stage.frame(_hero.position + Vector3(-1.45 + 0.65 * s, 1.55 + 0.25 * s, 3.2 - 0.5 * s),
				GUARD + Vector3(0, 1.45, -1.5), 42.0, 0.50, 0.04)
		"fallen_knight":
			if _crossed(0.40):
				_sound.voice.story_line("defy")
			_knight.advance_pose(delta * 0.2)
			_stage.frame(COURT + Vector3(-1.85 + 0.55 * s, 1.38, 2.95 - 0.45 * s),
				_knight.position + Vector3(0, 0.95, 0), 36.0, 0.52, 0.09)
		"inner_gate":
			_cue(0.25, "gate", -5.0, 0.72)
			_stage.edge.light_energy = 5.5 + 6.5 * s
			_stage.frame(COURT + Vector3(1.2 - 1.2 * s, 1.65 + 0.35 * s, 3.2 - 1.6 * s),
				Vector3(0, 14.8, -106.0), 44.0, 0.50, 0.04)
		"dais":
			if t < 0.60:
				var rise := smoothstep(0.08, 0.58, t)
				_king.position = SEAT
				Hands.throne_sit(_king, rise)
			else:
				var walk_u := smoothstep(0.60, 0.98, t)
				if _king._pose != "walk":
					_king.play_pose("walk")
				_king.position = SEAT.lerp(DAIS, walk_u)
				_king.advance_pose(delta)
			_cue(0.75, "blade_draw", -5.0, 0.90)
			_cue(2.25, "step", -8.0, 0.84)
			_stage.frame(_king.position + Vector3(-2.4 + 1.5 * s, 1.25 + 0.45 * s, 4.4 - 0.7 * s),
				_king.position + Vector3(0, 1.45, 0), 35.0, 0.50, 0.07)
		"leap":
			var impact := Hands.leap_slam(_king, t, DAIS, HALL + Vector3(0.0, 0.0, -0.35))
			if t >= 0.24 and t <= 0.60:
				if not _trail_on:
					_trail_on = true
					_trail.begin_swing(Color("#7eeaff"), 1.05)
				_trail.push_segment(_king.blade_base.global_position, _king.blade_tip.global_position, true)
			_trail.update_ribbon(delta)
			var landing := clampf((t - 0.56) * 2.6, 0.0, 1.0)
			_props.pulse_shock(HALL + Vector3(0, 0.0, -0.35), landing, UI.GOLD, 5.4)
			if t >= 0.56:
				_props.burst_sparks(HALL + Vector3(0, 0.22, -0.35), landing, false)
			_cue(0.86, "heavy_slash", -5.5, 0.78)
			_cue(2.06, "impact_drop", -2.0, 0.92)
			var shake := sin(shot_time * 54.0) * impact * 3.4 if _shake and t >= 0.56 else 0.0
			var air_h := maxf(0.0, _king.position.y - HALL.y)
			_stage.frame(HALL + Vector3(2.8 - 1.1 * s, 0.92 + 0.62 * s + 0.22 * air_h, 3.85 - 0.75 * s),
				_king.position + Vector3(0, 1.22, 0), 42.0 - 4.0 * s, 0.50, 0.05, shake)
		"fall":
			_king.position = HALL + Vector3(0, 0.0, lerpf(-1.2, -0.45, s))
			if t >= 0.90 and _king._pose == "walk":
				_king.play_pose("idle")
			_king.advance_pose(delta)
			_cue(0.30, "step", -9.0, 0.85)
			_stage.frame(_hero.position + Vector3(-2.0 + 0.8 * s, 1.35, 2.4 - 0.4 * s),
				_king.position + Vector3(0, 1.45, 0), 37.0, 0.50, 0.08)
		"harvest":
			var drain := smoothstep(0.42, 0.94, t)
			Hands.impale_strike(_king, t)
			if t >= 0.22 and t <= 0.48:
				if not _trail_on:
					_trail_on = true
					_trail.begin_swing(COLD, 1.0)
				_trail.push_segment(_king.blade_base.global_position, _king.blade_tip.global_position, true)
			_trail.update_ribbon(delta)
			_props.burst_sparks(_hero.position + Vector3(0, 1.0, 0), drain, true)
			_props.pulse_shock(_hero.position, clampf((t - 0.42) * 2.2, 0.0, 1.0), COLD, 3.8)
			_cue(0.95, "heavy_slash", -4.0, 0.85)
			_cue(1.30, "surge", -5.0, 0.92)
			_stage.frame(_hero.position + Vector3(2.1 - 0.6 * s, 1.45, 2.5 - 0.4 * s),
				_hero.position + Vector3(0, 1.0, -0.4), 36.0, 0.50, 0.06)
		"kneel":
			Hands.kneel_pose(_hero, 1.0)
			_king.position = HALL + Vector3(0, 0.0, lerpf(-1.25, -0.55, s))
			if t >= 0.88 and _king._pose == "walk":
				_king.play_pose("idle")
			_king.advance_pose(delta)
			_stage.frame(_hero.position + Vector3(-2.1 + 0.8 * s, 1.32, 2.1 - 0.4 * s),
				_hero.position.lerp(_king.position, 0.48) + Vector3(0, 1.15, 0), 38.0, 0.50, 0.07)
		"anoint":
			Hands.kneel_pose(_hero, 1.0)
			var touch := smoothstep(0.18, 0.58, t)
			Hands.body(_king, 0.06, Vector3(0.16 * touch, -0.25 * touch, 0), Vector3(0.14, 0, 0))
			Hands.hold(_king, _hero.position + Vector3(0.24 - 0.48 * touch, 1.28, -0.2), Vector3(-0.3, 0.35, 0.88))
			_props.burst_sparks(_hero.position + Vector3(0, 1.1, 0), t, false)
			_cue(0.45, "blade_draw", -5.5, 0.82)
			_cue(1.15, "surge", -6.5, 0.78)
			_stage.frame(_hero.position + Vector3(1.85 - 0.6 * s, 1.52, 2.15 - 0.3 * s),
				_hero.position + Vector3(0, 1.15, -0.4), 34.0, 0.52, 0.08)
		"dominion":
			Hands.throne_sit(_king, 0.0)
			_stage.frame(SEAT + Vector3(0.5 - 1.0 * s, 1.65 + 0.45 * s, 5.4 + 3.4 * s),
				SEAT + Vector3(-0.55, 1.45, 0.5), 42.0, 0.50, 0.05)
		"slain":
			_king.advance_pose(delta * 0.42)
			_props.burst_sparks(_king.position + Vector3(0, 1.1, 0), fposmod(t * 2.1, 1.0), false)
			_cue(0.35, "surge", -8.0, 1.35)
			_stage.frame(ROOF + Vector3(-2.1 + 0.9 * s, 1.48, 3.1 - 0.4 * s),
				ROOF + Vector3(0, 1.1, 0), 36.0, 0.50, 0.07)
		"console":
			var reach := smoothstep(0.25, 0.68, t)
			Hands.body(_hero, 0.06, Vector3(0.18 * reach, -0.22 * reach, 0), Vector3(0.24 * reach, -0.16, 0))
			Hands.hold(_hero, _props.console.position + Vector3(0, 0.14, 0.04), Vector3(0, -0.5, -0.85))
			_props.animate_hologram(0.0, false)
			_cue(1.45, "console", -3.0, 1.0)
			_stage.frame(_props.console.position + Vector3(0.95 - 0.35 * s, 0.85, 1.45 - 0.35 * s),
				_props.console.position + Vector3(-0.15, 0.10, 0), 34.0, 0.50, 0.10)
		"hologram":
			_props.animate_hologram(t, false)
			_cue(0.20, "gate", -8.0, 0.66)
			_cue(0.65, "hologram", -3.5, 1.0)
			_stage.key.light_energy = 5.0 + 4.5 * smoothstep(0.15, 0.7, t)
			_stage.frame(THRONE + Vector3(-3.8 + 4.4 * s, 2.25 + 1.25 * s, 6.9 - 1.2 * s),
				_props.hologram.position + Vector3(0, -1.75, 0), 46.0, 0.50, 0.04)
		"vision":
			_props.animate_hologram(t, true)
			_cue(0.35, "console", -5.5, 1.18)
			_stage.frame(THRONE + Vector3(2.8 - 1.4 * s, 3.6 - 0.9 * s, 6.2 - 1.0 * s),
				THRONE + Vector3(0, 1.0, 2.8), 44.0, 0.50, 0.05)
		"approach_obelisk":
			_props.animate_altar_unlock(shot, t)
			Hands.body(_hero, 0.04, Vector3(-0.08, 0, 0), Vector3(-0.22, 0, 0))
			Hands.hold(_hero, _props.obelisk_blade.position + Vector3(0, 0.22, 0.06), Vector3.UP)
			_cue(0.30, "blade_draw", -5.0, 1.05)
			_stage.frame(ALTAR + Vector3(-2.3 + 0.8 * s, 1.95, 3.6 - 0.5 * s),
				ALTAR + Vector3(0, 2.15, 0.2), 38.0, 0.50, 0.07)
		"insert_blade":
			_props.animate_altar_unlock(shot, t)
			var plunge := smoothstep(0.15, 0.58, t)
			Hands.plunge_obelisk(_hero, t, _props.obelisk_blade.position)
			_props.pulse_shock(ALTAR, clampf((t - 0.45) * 2.1, 0.0, 1.0), COLD, 5.8)
			_props.burst_sparks(ALTAR + Vector3(0, 1.8, 0.35), clampf((t - 0.45) * 2.0, 0.0, 1.0), false)
			_cue(1.42, "surge", -3.0, 1.05)
			_cue(1.55, "hologram", -6.0, 1.15)
			var shake := sin(shot_time * 55.0) * (1.0 - plunge) * 2.6 if _shake and t > 0.45 else 0.0
			_stage.frame(ALTAR + Vector3(2.2 - 0.6 * s, 2.15 - 0.35 * plunge, 3.2 - 0.4 * s),
				ALTAR + Vector3(0, 1.85, 0.2), 36.0, 0.50, 0.06, shake)
		"conduits":
			_props.animate_altar_unlock(shot, t)
			_cue(0.20, "hologram", -5.0, 1.25)
			_stage.frame(ALTAR.lerp(CHOIR, s) + Vector3(-2.5 * s, 2.8 - 0.6 * s, 2.0 - 4.0 * s),
				CHOIR + Vector3(-6.0, 1.0, -7.5), 48.0, 0.50, 0.03)
		"doors_open":
			_props.animate_altar_unlock(shot, t)
			_cue(0.30, "gate", -4.0, 0.72)
			_cue(0.90, "gate", -4.5, 0.76)
			_stage.frame(Vector3(-28.5 + 8.0 * s, -1.6, -84.5),
				Vector3(-28.5, -2.5, -98.0), 54.0, 0.50, 0.03)
		"converge":
			_props.animate_altar_unlock(shot, t)
			_props.burst_sparks(Vector3(1.5, -2.2, -96.9), clampf((t - 0.60) * 2.5, 0.0, 1.0), false)
			_cue(0.35, "surge", -4.5, 1.15)
			_cue(2.05, "shield_crack", -4.0, 0.78)
			_stage.frame(Vector3(-3.8 + 4.5 * s, -2.2, -89.5),
				Vector3(1.5, -2.3, -97.5), 44.0, 0.50, 0.05)
		"chamber_reveal":
			_props.animate_altar_unlock(shot, t)
			_cue(0.30, "gate", -4.0, 0.64)
			_cue(1.10, "hologram", -5.5, 0.85)
			_stage.frame(Vector3(1.5 - 1.2 * s, -2.6 + 0.3 * s, -90.2 - 3.6 * s),
				CHAMBER + Vector3(0, 1.9, -4.5), 46.0, 0.50, 0.04)
		"pods_pan":
			_props.animate_pods(t, false)
			_cue(0.25, "hologram", -5.5, 0.82)
			_stage.frame(CHAMBER + Vector3(-4.2 + 8.4 * s, 2.35, 3.8 - 1.8 * s),
				CHAMBER + Vector3(0, 1.95, -5.8), 48.0, 0.50, 0.04)
		"drop_in":
			_props.animate_pods(t, false)
			Hands.mech_slam(_mech, t, CHAMBER + Vector3(0, 6.8, -0.2), CHAMBER + Vector3(0, 0, -0.2))
			var impact_u := clampf((t - 0.36) * 2.4, 0.0, 1.0)
			_props.pulse_shock(CHAMBER + Vector3(0, 0, -0.2), impact_u, BIO, 5.8)
			_props.burst_sparks(CHAMBER + Vector3(0, 0.4, -0.2), impact_u, false)
			_cue(1.25, "impact_drop", -2.0, 0.78)
			var shake := sin(shot_time * 54.0) * (1.0 - impact_u) * 3.4 if _shake and t >= 0.36 else 0.0
			_stage.frame(CHAMBER + Vector3(2.8 - 0.9 * s, 1.65 + 0.35 * s, 6.2 - 0.8 * s),
				_mech.position + Vector3(0, 1.75, 0), 46.0, 0.50, 0.04, shake)
		"wreck":
			_props.animate_pods(t, false)
			_mech.advance_pose(delta * 0.65)
			_props.burst_sparks(CHAMBER + Vector3(0, 1.4, -0.4), fposmod(t * 2.3, 1.0), false)
			_cue(0.25, "power_down", -4.0, 0.90)
			_cue(1.45, "heavy_land", -4.0, 0.68)
			_stage.frame(CHAMBER + Vector3(-2.6 + 1.1 * s, 1.95, 4.4 - 0.6 * s),
				CHAMBER + Vector3(0, 1.35, -0.4), 42.0, 0.50, 0.06)
		"emerge":
			_props.animate_pods(t, false)
			var step_out := smoothstep(0.08, 0.78, t)
			_traitor.position = CHAMBER + Vector3(0.0, 0.0, lerpf(-0.2, 1.35, step_out))
			if t >= 0.78 and _traitor._pose == "walk":
				_traitor.play_pose("idle")
			_traitor.advance_pose(delta)
			_cue(0.55, "step", -9.0, 0.92)
			_cue(1.65, "blade_draw", -5.5, 0.95)
			_stage.frame(_traitor.position + Vector3(1.85 - 0.65 * s, 1.55, 2.8 - 0.5 * s),
				_traitor.position + Vector3(0, 1.45, 0), 36.0, 0.50, 0.07)
		"truth":
			_props.animate_pods(t, false)
			_traitor.advance_pose(delta)
			_hero.advance_pose(delta)
			_stage.frame(CHAMBER + Vector3(-2.45 + 0.95 * s, 1.58, 3.8 - 0.6 * s),
				_traitor.position.lerp(_hero.position, 0.42) + Vector3(0, 1.35, 0), 39.0, 0.50, 0.06)
		"shatter":
			_props.animate_pods(t, false)
			_traitor.advance_pose(delta * 0.25)
			_stage.frame(CHAMBER + Vector3(-2.2 + 0.8 * s, 1.38, 2.6 - 0.4 * s),
				_traitor.position + Vector3(0, 0.95, 0), 36.0, 0.50, 0.08)
		"pods_die":
			_props.animate_pods(t, true)
			if _crossed(0.42):
				_hero.play_pose("swing", 0.58, EBTypes.Dir8.RIGHT)
				_trail.begin_swing(BIO, 1.1)
				_trail_on = true
			_hero.advance_pose(delta)
			if _trail_on and shot_time <= 1.05:
				_trail.push_segment(_hero.blade_base.global_position, _hero.blade_tip.global_position, true)
			_trail.update_ribbon(delta)
			_props.burst_sparks(CHAMBER + Vector3(0, 1.8, -6.7), clampf((t - 0.16) * 1.8, 0.0, 1.0), false)
			_props.pulse_shock(CHAMBER + Vector3(0, 0, -6.7), clampf((t - 0.18) * 1.8, 0.0, 1.0), BIO, 6.2)
			_cue(0.55, "heavy_slash", -3.5, 0.88)
			_cue(0.75, "surge", -4.0, 1.05)
			_cue(1.15, "power_down", -3.0, 0.82)
			var shake := sin(shot_time * 50.0) * (1.0 - smoothstep(0.18, 0.55, t)) * 2.8 if _shake and t >= 0.18 else 0.0
			_stage.frame(CHAMBER + Vector3(-3.4 + 6.8 * s, 2.35, 3.2 - 1.4 * s),
				CHAMBER + Vector3(0, 1.85, -5.8), 48.0, 0.50, 0.04, shake)
		"ascend":
			_hero.position = Vector3(0, 0, lerpf(-5.5, 2.2, s))
			_hero.advance_pose(delta)
			_stage.veil.set_shader_parameter("dawn", 0.45 * s)
			_cue(0.60, "step", -10.0, 0.95)
			_cue(1.80, "step", -10.0, 0.97)
			_stage.frame(Vector3(-2.4 + 1.2 * s, 1.65 + 0.55 * s, 5.4 - 0.8 * s),
				_hero.position.lerp(Vector3(0, 3.0, -14.0), 0.35) + Vector3(0, 1.2, 0), 42.0, 0.50, 0.04)

func _input(event: InputEvent) -> void:
	if _done:
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode in [KEY_SPACE, KEY_ESCAPE] or event.is_action_pressed("pause_menu")):
		get_viewport().set_input_as_handled()
		skip()
	elif event is InputEventScreenTouch:
		if event.pressed and _finger == -1 and _skip.get_global_rect().has_point(event.position):
			get_viewport().set_input_as_handled()
			_finger = event.index
			_skip.modulate = UI.GOLD
		elif not event.pressed and event.index == _finger:
			get_viewport().set_input_as_handled()
			_finger = -1
			_skip.modulate = Color.WHITE
			if not event.canceled and _skip.get_global_rect().has_point(event.position):
				skip()

func skip() -> void:
	if _done:
		return
	_done = true
	set_process(false)
	set_process_input(false)
	_sound.stop()
	_layer.hide()
	_stage.release()
	finished.emit()
