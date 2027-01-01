extends Node

## Owns the hand-off between the title, story, practice floor and
## exploration. No tree pause: a running camera still needs process ticks.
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

func play(chapter: String) -> void:
	if film or lesson or title or _game._in_combat:
		return
	_take_input()
	_story = chapter
	film = Film.new()
	add_child(film)
	film.finished.connect(_film_finished, CONNECT_ONE_SHOT)
	film.setup(_game, chapter)

func _film_finished() -> void:
	film.queue_free()
	film = null
	if _story == "intro" and _intro_pending:
		_train()
	else:
		_release_input()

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
	if _intro_pending:
		_intro_pending = false
		_game.progression.prologue_completed = true
		saved = _game.save_manager.save_slot(_game._active_slot, _game.progression)
		if not saved:
			_game.progression.prologue_completed = false
	_release_input()
	if not saved:
		_game.hud.notify_player("序章进度保存失败，下次可跳过", true)
	elif completed:
		_game.hud.show_callout("攻防练习完成", UI.GOLD, 1.4)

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
	if not p.open_seals() or not _game._commit(state):
		return
	_game.hud._altar.hide()
	_game.castle.sync_locks()
	_game.sfx.play("gate", -5.0)
	_game.hud.show_callout("永劫之刃已铸成   ·   封室开启" if forge else "封室开启", UI.GOLD, 2.4)

func _choice(action: String) -> void:
	var menu: EBArmoryMenu = _game.hud.armory_menu
	if _busy or _game._in_combat or not menu.visible or menu._active_tab != "journey" \
			or _game.hud.is_dialog_open() or _game._slot_error:
		return
	var p: EBProgression = _game.progression
	if action in ["training", "title", "intro"]:
		menu.hide()
		match action:
			"training": _train()
			"title": show_title()
			"intro": play("intro")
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
	_game.hud.show_callout("新旅程   ·   NG+ %d" % p.ng_plus_level if action == "plus" else "第 %d 轮回" % p.bloodline, UI.GOLD, 2.0)
