extends CanvasLayer

## A fresh, unowned loadout and an isolated combat timeline, including on
## replay. The host owns persistence and restores exploration after finished.
signal finished(completed: bool)

const Lesson := preload("res://src/ui/training_panel.gd")
const UI := preload("res://src/ui/citadel_style.gd")
const Rules := preload("res://src/core/element_rules.gd")
const Step := Lesson.Step
const Phase := EBTypes.CombatPhase
const Side := EBTypes.DodgeSide
const Dir := EBTypes.Dir8
const Kind := EBTypes.AttackKind
const El := EBTypes.Element
const DONE := Step.PROOF + 1
const CUTS := 3

var battle := EBCombatEngine.new(407)
var panel := Lesson.new()
var step := Step.GUARD
var _novice := EBProgression.new()
var _router := EBInputRouter.new()
var _opponent := {}
var _fire_power := 0
var _sound: Object
var _active := false
var _ward := ""
var _keyboard_guard := false
var _finger_guard := false
var _action_button: Button
var _action_finger := -1
var _last_side := Side.NONE
var _cuts := 0
var _buffer := {}
var _advice := 0.0
var _recap := 0.0
var _next := 0
var _retry := false

func setup(game: Node) -> void:
	if panel.is_inside_tree():
		return
	layer = 20
	if "sfx" in game:
		_sound = game.get("sfx")
	if "_settings" in game:
		battle.parry_assist = game._settings.get("parry_assist", true)
	_router.duel = battle
	add_child(panel)
	add_child(_router)
	# The host still owns pause_menu. Only unhandled duelling contacts go
	# through our router, with the same slide-off and reversal rules as play.
	_router.set_process_input(false)
	_router.set_process(false)
	_router.combat_swipe.connect(_swipe)
	_router.combat_tap.connect(_tap)
	_router.shield_hold_changed.connect(_guard.bind(false))
	panel.shield.shield_pointer.connect(_shield_pointer)
	panel.left.icon_down.connect(_dodge.bind(Side.LEFT))
	panel.right.icon_down.connect(_dodge.bind(Side.RIGHT))
	panel.left.icon_up.connect(_release_dodge.bind(Side.LEFT))
	panel.right.icon_up.connect(_release_dodge.bind(Side.RIGHT))
	panel.skip.pressed.connect(skip)
	for id in panel.choices:
		panel.choices[id].pressed.connect(_choose.bind(id))
	panel.confirm.pressed.connect(_test_ward)
	panel.arena.landed.connect(_landed)
	var rolls := RandomNumberGenerator.new()
	rolls.seed = 407
	_opponent = EBEnemyCatalog.build_enemy("the_dark_knight", 1, 0, 1, rolls, 15)
	_opponent.gold_reward = 0
	_opponent.xp_reward = 0
	_opponent.drop_item = ""
	_fire_power = Rules.tell_power(_opponent, _move(Step.FIRE))
	panel.arena.mount(_opponent)
	_active = true
	_start_round(Step.GUARD)

func _move(index: int) -> Dictionary:
	if index == Step.DODGE:
		return EBEnemyCatalog.make_move(Dir.RIGHT, Kind.BASH, 0.90, 0.24, 0.26, 1.0, Side.RIGHT)
	var horizontal := index == Step.PARRY
	return EBEnemyCatalog.make_move(Dir.RIGHT if horizontal else Dir.DOWN_RIGHT, Kind.SLASH,
		0.91, 0.24, 0.24, 1.0, Side.RIGHT, {"parryable": horizontal, "clash_chance": 0.0,
			"stab_chance": 0.0, "element": El.FIRE if index == Step.FIRE else El.NONE})

func _shield_id() -> String:
	return _ward if _ward else _novice.equipped[EBTypes.EquipSlot.SHIELD]

func _start_round(first: int) -> void:
	_release_controls()
	_router.set_mode(EBInputRouter.Mode.COMBAT)
	# One phrase: keeping the first guard up really costs a second point.
	# A missed beat restarts at that beat, never at page one.
	var chain := []
	if first == Step.PROOF:
		chain.append(_move(Step.FIRE))
	else:
		for i in range(first, Step.PARRY + 1):
			chain.append(_move(i))
	_opponent.chains = [chain]
	battle.start_battle(_novice.preview_stats(_shield_id()), _opponent)
	panel.arena.present(_shield_id(), false)
	_begin(first)

func _begin(index: int) -> void:
	step = index
	_recap = 0.0
	_advice = 0.0
	_last_side = Side.NONE
	_cuts = 0
	_buffer = {}
	panel.show_step(step, _shield_id())
	if step == Step.GEAR:
		_release_controls()
		_router.set_mode(EBInputRouter.Mode.MENU)
		panel.arena.present(_shield_id(), true)
		panel.select_ward(_ward)
	else:
		panel.vitals(battle)
		_cue(0.0)

func _choose(id: String) -> void:
	if not _active or step != Step.GEAR or not panel.choices.has(id):
		return
	_ward = id
	panel.select_ward(id)
	panel.arena.present(id, true)
	_play("play_ui", ["select"])

func _test_ward() -> void:
	if not _active or step != Step.GEAR or _ward.is_empty():
		return
	_play("play_ui", ["confirm"])
	_start_round(Step.PROOF)

func _play(method: StringName, args: Array = []) -> void:
	if is_instance_valid(_sound) and _sound.has_method(method):
		_sound.callv(method, args)

func _input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventScreenTouch:
		_touch_button(event)
		return
	if not event is InputEventKey or event.echo:
		return
	if step == Step.GEAR:
		if not event.pressed:
			return
		match event.keycode:
			KEY_A, KEY_1: _choose(Lesson.WARDS[0])
			KEY_D, KEY_2: _choose(Lesson.WARDS[1])
			_: return
		panel.confirm.grab_focus()
	elif event.is_action("shield_block"):
		_guard(event.pressed, true)
	elif event.is_action("dodge_left") or event.is_action("dodge_right"):
		var side := Side.LEFT if event.is_action("dodge_left") else Side.RIGHT
		if event.pressed:
			_dodge(side)
		else:
			_release_dodge(side)
	else:
		return
	get_viewport().set_input_as_handled()

## Mouse emulation is off on the phone. Accept a button only on a matching
## lift inside it. A swipe ending on Skip, or a canceled touch, does nothing.
func _touch_button(event: InputEventScreenTouch) -> void:
	if event.pressed:
		if _action_button:
			return
		for button: Button in [panel.skip, panel.confirm] + panel.choices.values():
			if button.is_visible_in_tree() and button.get_global_rect().has_point(event.position):
				get_viewport().set_input_as_handled()
				_action_finger = event.index
				_action_button = button
				button.modulate = Color("#ddcbaa")
				return
	elif event.index == _action_finger and _action_button:
		get_viewport().set_input_as_handled()
		var target := _action_button
		_clear_button()
		if not event.is_canceled() and not target.disabled and target.is_visible_in_tree() \
				and target.get_global_rect().has_point(event.position):
			target.pressed.emit()

func _clear_button() -> void:
	if _action_button:
		_action_button.modulate = Color.WHITE
	_action_button = null
	_action_finger = -1

func _shield_pointer(event: InputEvent) -> void:
	_router.handle_shield_input(event, panel.shield.get_global_rect())

func _guard(held: bool, key: bool) -> void:
	if not _active or step in [Step.GEAR, Step.COUNTER]:
		return
	if key:
		_keyboard_guard = held
	else:
		_finger_guard = held
	var active := _keyboard_guard or _finger_guard
	if active != battle.is_blocking:
		battle.set_block(active)
		panel.arena.guard(battle.is_blocking)
		panel.vitals(battle)

func _drop_guard() -> void:
	_keyboard_guard = false
	_finger_guard = false
	_router.cancel_shield_gesture()
	battle.set_block(false)
	panel.shield.set_shield_held(false)

func _dodge(side: int) -> void:
	if not _active or _recap > 0.0 or step in [Step.GEAR, Step.COUNTER]:
		return
	if battle.press_dodge(side):
		_drop_guard()
		_last_side = side
		panel.arena.hero.begin_evade(side, battle.dodge_timer, battle.current_move)
		_play("play", ["dodge"])

func _release_dodge(side: int) -> void:
	if side == battle.dodge_side:
		battle.release_dodge()

func _tap(_where: Vector2) -> void:
	if step in [Step.PARRY, Step.COUNTER] and _recap <= 0:
		_advise("按住划动，轻点不能出刀")

func _swipe(start: Vector2, end: Vector2) -> void:
	if not _active or _recap > 0.0 or step not in [Step.PARRY, Step.COUNTER]:
		return
	var swipe := battle.classify_swipe(start, end)
	if not swipe.valid:
		return
	swipe.zone = panel.arena.zone(start, end)
	panel.feedback.stroke(start, end, UI.ICE)
	if panel.arena.busy():
		_buffer = swipe
	else:
		_cut(swipe)
	_router.allow_counter_turns(step == Step.COUNTER)

func _cut(swipe: Dictionary) -> void:
	if step == Step.PARRY and panel.arena.hero._pose == "swing" and not battle.can_parry(swipe.angle):
		return
	var history := battle.combo_tracker.history
	var previous: int = Dir.NONE if history.is_empty() else history.back()
	_drop_guard()
	var hit := battle.submit_slash(swipe.dir, swipe.angle, swipe.zone)
	panel.arena.swing(swipe, hit, previous)
	if hit.get("parry", false):
		_begin(Step.COUNTER)
	elif hit.hit != EBTypes.HitQuality.FULL:
		panel.vitals(battle)
		_advise("沿横线划，两边都行" if opportunity() else "出手早了，等刀路亮起")
	else:
		_play("play_swing", [panel.arena.hero.contact_limit, hit.combo != EBTypes.ComboKind.NONE])

func _landed(hit: Dictionary) -> void:
	if hit.get("parry", false):
		_play("play_parry", [hit.clean])
		_advise("精准招架  ·  反击" if hit.clean else "招架成功  ·  反击", UI.GAIN)
		return
	_cuts += 1
	_advice = 0.0
	var force := 0.9 if hit.combo else 0.55
	_play("play_cut", [force, panel.arena.foe._model_key])
	panel.hit(hit.damage, force)
	panel.vitals(battle)
	if _cuts == CUTS:
		_settle("三连击  ·  末刀双倍伤害" if hit.combo else "反击命中  ·  三刀", Step.GEAR)

func _advise(text: String, ink := UI.GOLD) -> void:
	_advice = 0.63
	panel.message(text, ink)

func _until_hit() -> float:
	if battle.move_resolved:
		return INF
	match battle.phase:
		Phase.ENEMY_WINDUP:
			return battle.phase_timer + battle.current_move.active * EBCombatEngine.IMPACT_FRACTION
		Phase.ENEMY_ACTIVE:
			return battle.phase_timer - battle.current_move.active * (1.0 - EBCombatEngine.IMPACT_FRACTION)
	return INF

func _window() -> float:
	if step == Step.PARRY:
		return battle.parry_lead() + battle.current_move.get("active", 0.0) * EBCombatEngine.IMPACT_FRACTION
	return EBCombatEngine.DODGE_WINDOW_BASE - 0.02

func opportunity() -> bool:
	if _recap > 0 or step in [Step.GEAR, Step.COUNTER]:
		return false
	if step == Step.PARRY:
		return battle.can_parry(EBTypes.dir_to_angle(Dir.RIGHT))
	return _until_hit() <= _window()

func _rate() -> float:
	if step == Step.COUNTER:
		return 0.52 if not _cuts else 0.86
	if not opportunity():
		return 0.82
	if step == Step.DODGE and battle.dodge_side != Side.NONE:
		return 1.0
	if step in [Step.GUARD, Step.FIRE, Step.PROOF] and battle.is_blocking:
		return 1.0
	# Stretch only the approach on our private clock; no larger parry
	# angle, guaranteed dodge, changed damage rule or free opening.
	return 0.105 if _retry else 0.17

func _process(delta: float) -> void:
	if not _active:
		return
	var dt := minf(delta, 0.08)
	if step == Step.GEAR or _recap > 0.0:
		panel.arena.advance(battle, dt)
		if _recap > 0:
			_recap -= dt
			if _recap <= 0.0:
				if _next == DONE:
					_finish(true)
				elif _retry and _next != Step.GEAR:
					_start_round(_next)
				else:
					_begin(_next)
		return
	_advice = maxf(0, _advice - dt)
	if not panel.arena.busy() and not _buffer.is_empty():
		var swipe := _buffer
		_buffer = {}
		_cut(swipe)
	if panel.arena.busy():
		# A swipe accepted just before closing still reaches its target.
		panel.arena.advance(battle, dt)
	else:
		var elapsed := dt * _rate()
		panel.arena.hero.extend_dodge(battle.hold_dodge_extend(elapsed))
		panel.arena.advance(battle, elapsed)
		battle.step(elapsed)
		for event in battle.pop_events():
			_resolve(event)
	if _recap <= 0.0:
		_cue(dt)

func _resolve(event: Dictionary) -> void:
	match event.type:
		"enemy_windup":
			panel.arena.foe.begin_windup(battle.current_move)
		"enemy_strike_active":
			panel.arena.strike(event.move)
			_play("play_attack", [event.move.kind, battle.enemy.weight, event.move.active * EBCombatEngine.IMPACT_FRACTION])
		"block_success":
			panel.arena.block(event, EBTypes.element_is_resisted(event.element, battle.player_resistances))
			_play("play_guard", [0.58, panel.arena.hero.plate_size(), _ward.is_empty()])
			if step == Step.GUARD:
				_settle("格挡成功  ·  耐久 −1", Step.FIRE)
			elif step == Step.PARRY:
				_settle("挡住了，再试横划招架", Step.PARRY, false)
		"enemy_element":
			_play("play_edge", [event.element, event.resisted])
			if event.blocked:
				if step == Step.FIRE:
					_settle("烈焰穿盾  ·  生命 −%d" % event.instant, Step.DODGE)
				elif event.resisted:
					_settle("抵消烈焰 %d  ·  生命未减" % event.prevented, DONE)
				else:
					_settle("寒冰抗性挡不住火，换面盾吧", Step.GEAR, false)
		"dodge_success":
			panel.arena.foe.reach_contact()
			if step == Step.DODGE:
				_play("play_dodge_break", [1])
				_settle("闪避成功  ·  生命未减", Step.PARRY)
			else:
				_settle("避开了，再试招架" if step == Step.PARRY else "避开了，再试举盾", step, false)
		"player_damaged":
			panel.feedback.incoming(Vector2.from_angle(EBTypes.dir_to_angle(event.dir)), 0.7)
			if event.reason == "direct_hit":
				panel.arena.hurt(event)
				_miss()
		"break_ended":
			_settle("机会已过，再接一次横斩", Step.PARRY, false)

func _miss() -> void:
	var text := "再试一次，按住盾牌直到刀落"
	if step == Step.DODGE:
		text = "红光会破盾，等右箭头亮起"
		if _last_side == Side.LEFT:
			text = "方向反了，这一招向右闪"
		elif _last_side == Side.RIGHT:
			text = "闪早了，等右箭头亮起"
	elif step == Step.PARRY:
		text = "错过了，等横线亮起再划"
	_settle(text, step, false)

func _settle(text: String, next: int, passed := true) -> void:
	_next = next
	_retry = not passed
	_recap = 1.24 if passed else 1.65
	if step in [Step.FIRE, Step.PROOF]:
		_recap = 2.15
	_router.allow_counter_turns(false)
	panel.vitals(battle)
	panel.result(text, passed)
	if not passed or next == DONE:
		_play("play_ui", ["confirm" if passed else "deny"])

func _cue(dt: float) -> void:
	var lit := opportunity()
	var fraction := 0.0
	var window := 0.0
	if step == Step.COUNTER:
		fraction = battle.phase_timer / EBCombatEngine.BREAK_DURATIONS[EBTypes.BreakKind.PARRY]
	elif is_finite(_until_hit()):
		var total: float = battle.current_move.windup + battle.current_move.active * EBCombatEngine.IMPACT_FRACTION
		fraction = 1.0 - _until_hit() / total
		window = _window() / total
	var combo := battle.combo_tracker
	panel.cue(dt, fraction, window, lit, combo.completed if combo.completed else combo.history)
	if _advice > 0:
		return
	var text := "物理斩击"
	if step == Step.DODGE:
		text = "现在向右闪" if lit else "破盾重击  ·  看右侧箭头"
	elif step == Step.PARRY:
		text = "现在横划" if lit else "观察起手"
	elif step == Step.COUNTER:
		text = "反击命中   %d / %d" % [_cuts, CUTS]
	elif step in [Step.FIRE, Step.PROOF]:
		text = "烈焰 %d  ·  %s" % [_fire_power, "保持举盾" if battle.is_blocking else "按住盾牌"]
	elif battle.is_blocking or lit:
		text = "保持举盾" if battle.is_blocking else "现在举盾"
	panel.message(text, UI.ICE if lit else UI.GOLD)

func _release_controls() -> void:
	_clear_button()
	_router.cancel_contacts()
	_drop_guard()
	battle.release_dodge()
	panel.arena.guard(false)
	for icon in [panel.left, panel.right, panel.shield]:
		icon.cancel_press()
	_buffer = {}

func _notification(what: int) -> void:
	if _active and what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_release_controls()

func skip() -> void:
	_finish(false)

func _finish(completed: bool) -> void:
	if not _active:
		return
	_active = false
	_release_controls()
	_router.set_mode(EBInputRouter.Mode.MENU)
	set_process(false)
	set_process_input(false)
	hide()
	if not completed:
		_play("play_ui", ["back"])
	finished.emit(completed)
