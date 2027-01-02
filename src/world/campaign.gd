extends Node

## Owns the hand-off between the title, story cutscenes, tutorial, duel
## inserts and exploration. No tree pause: cameras still need process ticks.
const Title := preload("res://src/ui/title_screen.gd")
const Film := preload("res://src/world/prologue.gd")
const Training := preload("res://src/ui/training.gd")
const Journey := preload("res://src/world/journey_fx.gd")
const UI := preload("res://src/ui/citadel_style.gd")
const Mode := EBInputRouter.Mode

var title: Title
var film: Film
var lesson: Training
var journey := Journey.new()
var _game: Node
var _destination := ""
var _intro_pending := false
var _story := ""
var _replay := false
var _duel_scene := false
var _busy := false

func setup(game: Node) -> void:
	_game = game
	add_child(journey)
	journey.setup(game)
	journey.arrived.connect(_arrived)
	game.hud.armory_menu.journey_requested.connect(_choice)
	game.hud.altar_confirmed.connect(_open_seals)
	game.hud.itinerary_requested.connect(_open_chart)

func busy() -> bool:
	return _busy

## Only on the castle route. Practice and trial never spoil campaign turns.
static func faceoff(site: String, p: EBProgression) -> String:
	match site:
		"enc_entry_guard":
			if p.bloodline > 1:
				return "高塔城门    ·    二十年又过。第 %d 代血脉再度归来。" % p.bloodline
		"enc_bridge_titan":
			return "长桥    ·    历代血脉皆曾在此血战。"
		"enc_dungeon_1":
			return "井底地牢    ·    古堡深处弥漫着不朽者的寒息。"
		"enc_bell_high":
			return "东廊钟楼    ·    守卫看守着半块远古铭铁。"
		"enc_cistern":
			return "西渠蓄水厅    ·    水池深处藏着另半块远古铭铁。"
		"enc_elevator_golem":
			return "升降厅    ·    上方是黄金王座，下方是白色方尖碑。"
		"enc_dark_knight":
			if p.gatekeeper_known:
				return "王座外场    ·    暗黑骑士再度拦路，检验这一代血脉的成色。"
			return "王座外场    ·    不死之王的贴身亲卫，守卫着黄金内殿。"
		"enc_god_king":
			if p.pledged:
				return "黄金王座    ·    你曾向他跪下。今日，拔剑改写血脉的宿命。"
			return "黄金王座    ·    先祖殒命于此。端坐王座的正是千年暴君。"
		"enc_deep_kuero":
			return "灰烬封室    ·    被囚于魂匣中的古老不朽者苏醒了。"
		"enc_deep_gortoel":
			return "惊雷封室    ·    第二名被囚不朽者握紧了雷霆巨锤。"
		"enc_deep_ealoseum":
			return "长夜封室    ·    最后一道魂匣开启，他认出了永劫之刃。"
		"enc_deep_zero_mech":
			return "重生密室    ·    七座培养舱泛着幽绿光芒，机甲守卫着王的不朽秘密。"
	return ""

func _take_input() -> void:
	_busy = true
	_game._stop_movement()
	_game.hud._cancel_presses()
	_game.player.exploration_enabled = false
	_game.input_router.set_mode(Mode.MENU)
	_game.hud.hide()
	journey.clear()

func _release_input() -> void:
	_busy = false
	_game.hud.show()
	if _game._in_combat:
		_game.player.exploration_enabled = false
		_game.input_router.set_mode(Mode.COMBAT)
		_game.cam_director.snap_duel_entry()
		return
	_game.hud.update_explore_status(_game.progression)
	_game._on_overlay_changed()
	if _game._can_explore():
		_game._update_explore_hud()

func show_title() -> void:
	if _busy or _game._in_combat:
		return
	_game.hud.armory_menu.hide()
	_take_input()
	title = Title.new()
	add_child(title)
	title.chosen.connect(_select)
	title.setup(_game)

func _select(slot: int, hero_name: String, replay: bool) -> void:
	if not title or slot < 0 or slot >= EBSaveManager.MAX_SLOTS:
		return
	if not EBProgression.valid_name(hero_name):
		title.show_error("请输入 1 至 12 个字符的名字")
		return
	var saves: EBSaveManager = _game.save_manager
	var occupied := saves.has_slot(slot)
	var profile := saves.load_slot(slot) if occupied else EBProgression.new()
	if occupied and not saves.last_load_error.is_empty():
		title.show_error(saves.last_load_error + "，请改选其他角色")
		return
	if not occupied or profile.slot_name != hero_name:
		profile.slot_name = hero_name
		if not saves.save_slot(slot, profile):
			title.show_error("写入失败，请检查存储空间后重试")
			return
	if _game.remember_character and not saves.remember_slot(slot):
		title.show_error("角色已保存，但无法记录当前槽位。请重试。")
		return
	title.dismiss()
	title.queue_free()
	title = null
	_game._active_slot = slot
	_game._slot_error = ""
	_game._checkpoint_retry = 0.0
	_game.progression = profile
	_game._restore_preferences()
	_game.player_rig.apply_player_loadout(profile.equipped)
	_game.castle.build_castle(profile)
	_game._restore_checkpoint()
	_game.input_router.set_mode(Mode.MENU)
	_intro_pending = not profile.prologue_completed
	if _intro_pending or replay:
		play("intro")
	else:
		_release_input()
	if occupied and saves.recovered_backup:
		_game.hud.notify_player("存档 %d 已从备份恢复" % (slot + 1))

func play(chapter: String, replay := false) -> void:
	if film or lesson or title or _game._in_combat:
		return
	_start_film(chapter, replay, false)

## Plays a skippable 3D cutscene attached to an already-staged live boss duel
## (e.g., God King leaping off the throne, Zero Mech dropping in, or pilot ejecting).
func play_duel_scene(chapter: String) -> void:
	if film or lesson or title or not _game._in_combat:
		return
	_start_film(chapter, false, true)

func _start_film(chapter: String, replay: bool, in_duel: bool) -> void:
	_take_input()
	_story = chapter
	_replay = replay
	_duel_scene = in_duel
	if _game.castle.keepsake:
		_game.castle.keepsake.hide()
	film = Film.new()
	add_child(film)
	film.finished.connect(_film_finished, CONNECT_ONE_SHOT)
	film.setup(_game, chapter)

func _film_finished() -> void:
	var finished_story := _story
	var was_replay := _replay
	var was_duel := _duel_scene
	film.queue_free()
	film = null
	_duel_scene = false
	if _game.castle.keepsake:
		_game.castle.keepsake.show()
	if finished_story == "intro" and _intro_pending:
		_train()
	elif was_duel:
		_release_input()
	else:
		_release_input()
		if finished_story == "return" and not was_replay:
			_game.hud.show_callout("二十年后   ·   第 %d 代血脉" % _game.progression.bloodline, UI.GOLD, 2.4)
		elif finished_story == "altar" and not was_replay:
			_game.hud.show_callout("三间魂匣封室已开启", UI.GOLD, 2.2)
		elif finished_story == "vault_open" and not was_replay:
			_game.hud.show_callout("重生密室巨门已开启", Color("#64f5cd"), 2.4)

func _train() -> void:
	_take_input()
	lesson = Training.new()
	add_child(lesson)
	lesson.finished.connect(_trained, CONNECT_ONE_SHOT)
	lesson.setup(_game)

func _trained(completed: bool) -> void:
	lesson.queue_free()
	lesson = null
	var saved := true
	var play_aftermath := false
	if _intro_pending:
		_intro_pending = false
		_game.progression.prologue_completed = true
		saved = _game.save_manager.save_slot(_game._active_slot, _game.progression)
		if not saved:
			_game.progression.prologue_completed = false
		elif completed:
			play_aftermath = true
	if play_aftermath:
		play("sacrifice")
		return
	_release_input()
	if not saved:
		_game.hud.notify_player("序章进度保存失败，下次可跳过", true)
	elif completed:
		_game.hud.show_callout("王座试剑完成", UI.GOLD, 1.4)

func skip() -> void:
	if film:
		film.skip()
	elif lesson:
		lesson.skip()
	elif journey.travelling:
		journey.skip()

func _input(event: InputEvent) -> void:
	if journey.travelling and event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode in [KEY_E, KEY_SPACE, KEY_ESCAPE] or event.is_action_pressed("interact")):
		get_viewport().set_input_as_handled()
		journey.skip()

func collect(it: EBInteractable) -> void:
	journey.collect(it)

func travel(it: EBInteractable) -> void:
	_take_input()
	_destination = it.label_zh.get_slice(" · ", 0)
	var origin: Vector3 = _game.player.global_position
	journey.travel(it, origin, it.payload.dest)

func _arrived() -> void:
	_game._ignore_interact = true
	_game._stop_movement()
	_release_input()
	_game.hud.show_callout(_destination, UI.ICE, 1.25)

func _open_chart() -> void:
	if _game._in_combat or not _game.hud._altar.visible:
		return
	_game.hud._altar.hide()
	_game.hud.armory_menu.open_menu(_game.progression, _game._settings, "journey")

func _open_seals() -> void:
	var p: EBProgression = _game.progression
	if _game._in_combat or _busy or not _game.hud._altar.visible or _game._slot_error:
		return
	var state := p.to_dict()
	var forge := p.can_forge_blade()
	if not p.open_seals():
		return
	p.altar_seen = true
	if not _game._commit(state):
		return
	_game.hud._altar.hide()
	_game.castle.sync_locks()
	_game.sfx.play("gate", -5.0)
	_game.hud.show_callout("永劫之刃已铸成   ·   插剑启封" if forge else "永劫之刃已插入方尖碑", UI.GOLD, 2.4)
	play("altar")

func _choice(action: String) -> void:
	var menu: EBArmoryMenu = _game.hud.armory_menu
	if _busy or _game._in_combat or not menu.visible or menu._active_tab != "journey" \
			or _game.hud.is_dialog_open() or _game._slot_error:
		return
	var p: EBProgression = _game.progression
	if action.begins_with("watch:"):
		var chapter := action.trim_prefix("watch:")
		if EBArmoryMenu.Itinerary.chapters(p).has(chapter):
			menu.hide()
			play(chapter, true)
		return
	if action in ["training", "title", "intro"]:
		menu.hide()
		match action:
			"training": _train()
			"title": show_title()
			"intro": play("intro", true)
		return
	var page := menu._other_page.get_child(0)
	if not page or page._confirm != action:
		return
	var previous := p.to_dict()
	match action:
		"shadow":
			if p.is_negative_bloodline():
				return
			p.enter_negative_bloodline()
		"return":
			if not p.is_negative_bloodline():
				return
			p.restart_bloodline_1()
		"plus":
			if not p.names_restored or p.is_negative_bloodline():
				return
			p.start_new_game_plus()
		_:
			return
	if not _game._commit(previous):
		return
	journey.clear()
	menu.hide()
	_game.player_rig.apply_player_loadout(p.equipped)
	_game.castle.build_castle(p)
	_game._restore_checkpoint()
	_game.hud.update_explore_status(p)
	_game.sfx.play_ui("confirm")
	_game.hud.show_callout("新旅程   ·   NG+ %d" % p.ng_plus_level if action == "plus" else "第 %d 代血脉" % absi(p.bloodline), UI.GOLD, 2.0)
