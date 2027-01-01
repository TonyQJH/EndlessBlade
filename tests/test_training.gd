extends SceneTree

## Exercise the public entry and real viewport inputs. No Main, slot manager,
## temporary save, forced engine phase or direct answer injection.
const Training := preload("res://src/ui/training.gd")
const Step := Training.Step
const Phase := EBTypes.CombatPhase
const DT := 1.0 / 60.0

class Castle:
	extends Node
	var progression := EBProgression.new()
	var combat := EBCombatEngine.new(11)
	var input_router := EBInputRouter.new()
	var sfx := Node.new() # The host may not yet provide UI audio.

	func _ready() -> void:
		add_child(sfx)
		add_child(input_router)
		input_router.set_mode(EBInputRouter.Mode.MENU)
		progression.gold = 507
		progression.current_hp = 7
		combat.player_hp = 29

var game := Castle.new()
var lesson: Training
var panel: Training.Lesson
var receipts: Array[bool] = []
var original := {}
var clock := 0.0
var frame_delta := DT
var checks := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func _mount() -> void:
	if not game.is_inside_tree():
		root.add_child(game)
		original = game.progression.to_dict().duplicate(true)
		clock = Engine.time_scale
	lesson = Training.new()
	game.add_child(lesson)
	lesson.finished.connect(_finished)
	game.input_router.pause_requested.connect(lesson.skip)
	lesson.setup(game)
	panel = lesson.panel
	lesson.set_process(false)
	await process_frame
	_check(lesson.step == Step.GUARD and lesson.battle != game.combat and lesson.battle.player_hp > 7, "Fresh private exercise")
	_check(lesson.battle.enemy.xp_reward == 0 and lesson.battle.enemy.gold_reward == 0 \
		and lesson.battle.enemy.drop_item.is_empty(), "No possible reward payload")
	_check(panel.arena._viewport.world_3d != root.world_3d, "Training actors in a separate world")
	for button in [panel.skip, panel.shield, panel.left, panel.right]:
		_check(root.get_visible_rect().encloses(button.get_global_rect()), "Visible action " + button.accessibility_name)
	_intact()

func _intact() -> void:
	_check(game.progression.to_dict() == original and game.combat.player_hp == 29 and game.combat.events.is_empty(), "Castle and profile untouched")
	_check(not paused and Engine.time_scale == clock and game.input_router.mode == EBInputRouter.Mode.MENU, "No clock or host input changes")

func _finished(completed: bool) -> void:
	_check(not lesson.visible and not lesson.battle.is_blocking and not lesson.is_processing_input(), "Released before finished")
	_intact()
	receipts.append(completed)

func _tick() -> void:
	lesson._process(frame_delta)

func _advance(seconds: float) -> void:
	for i in ceili(seconds / frame_delta):
		_tick()

func _wait(condition: Callable, label: String, seconds := 11.0) -> bool:
	for i in ceili(seconds / frame_delta):
		if condition.call():
			_check(true, label)
			return true
		_tick()
	_check(false, "%s: step %d, phase %d, %s" % [label, lesson.step, lesson.battle.phase, panel._status.text])
	return false

func _open(index: int) -> bool:
	return _wait(func(): return lesson.step == index and lesson.opportunity(), "Action window %d" % index)

func _touch(point: Vector2, down: bool, finger := 2, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = point
	event.pressed = down
	event.canceled = canceled
	root.push_input(event, true)

func _tap(button: Control) -> void:
	var point := button.get_global_rect().get_center()
	_touch(point, true)
	_touch(point, false)

func _drag(point: Vector2, finger := 2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = point
	root.push_input(event, true)

func _mouse(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event, true)

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	root.push_input(event, true)

func _slash(axis: Vector2, mouse := false) -> void:
	var center := panel.arena.chest(panel.arena.foe)
	var start := center - axis * 112
	var end := center + axis * 112
	if mouse:
		_mouse(start, true)
		var event := InputEventMouseMotion.new()
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
		event.position = end
		event.relative = end - start
		root.push_input(event, true)
		_mouse(end, false)
	else:
		_touch(start, true)
		_drag(end)
		_touch(end, false)

func _three_cuts() -> void:
	var center := panel.arena.chest(panel.arena.foe)
	var span := Vector2.RIGHT * 131
	_touch(center - span, true)
	_drag(center + span)
	_advance(0.23)
	_drag(center - span)
	_advance(0.23)
	_drag(center + span)
	_touch(center + span, false)
	_advance(0.28)
	_check(lesson.battle.stats.huge_hits == 1 and lesson.battle.stats.damage_dealt >= 4 * lesson.battle.player_attack,
		"One continuous return drag lands an actual three-hit combo")

func _fight(retry: bool) -> bool:
	var c := lesson.battle
	var guard := panel.shield.get_global_rect().get_center()
	if retry:
		var skip := panel.skip.get_global_rect().get_center()
		_touch(skip, true)
		_touch(skip, false, 2, true)
		_touch(skip, true)
		_touch(guard, false)
		_touch(guard, true)
		lesson.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		_touch(guard, false)
		_check(receipts.is_empty() and not c.is_blocking, "Cancel, slide off Skip and suspend never skip or leave guard up")
		if not _wait(func(): return c.stats.damage_taken > 0, "Unanswered attack really hits"):
			return false
	if not _open(Step.GUARD):
		return false
	_touch(guard, true)
	_touch(guard, false, 5)
	_check(c.is_blocking and panel.arena.hero._pose == "block", "Only the owning finger can lower the guard")
	if not _wait(func(): return lesson.step == Step.FIRE, "Held guard advances to the elemental cut"):
		return false
	_check(c.stats.blocks == 1 and c.player_hp == c.player_max_hp and c.player_shield_hp == c.player_shield_max - 1,
		"Physical cut spends one durability and no health")
	if not _wait(func(): return c.stats.blocks == 2, "Second impact on the same shield"):
		return false
	_touch(guard, false)
	_check(c.stats.elemental_taken > 0 and c.stats.elemental_taken == c.stats.damage_taken \
		and c.player_shield_hp == c.player_shield_max - 2, "Only the fire leaked through")
	_intact()
	if not _open(Step.DODGE):
		return false
	if retry:
		_key(KEY_SPACE, true)
		_advance(0.66)
		_check(lesson.opportunity() and c.is_blocking, "An old guard does not shorten the dodge prompt")
		_wait(func(): return c.stats.damage_taken > c.stats.elemental_taken, "Red shield bash passes guard")
		_key(KEY_SPACE, false)
		_check(c.stats.blocks == 2 and c.player_shield_hp == c.player_shield_max - 5, "Bash costs three durability, not a third block")
		if not _open(Step.DODGE):
			return false
		_tap(panel.left)
		_advance(0.5)
		_check(lesson.step == Step.DODGE and c.stats.dodges == 0 and c.stats.damage_taken > c.stats.elemental_taken,
			"Unsafe side cannot solve the directional dodge")
		if not _open(Step.DODGE):
			return false
		_key(KEY_D, true)
		_key(KEY_D, false)
	else:
		_tap(panel.right)
	if not _wait(func(): return lesson.step == Step.PARRY, "Evade earns the final tell"):
		return false
	_check(c.stats.dodges == 1, "Correct side really evaded")
	if retry:
		_wait(func(): return c.phase == Phase.ENEMY_WINDUP, "Early windup")
		_slash(Vector2.RIGHT)
		_check(c.stats.scratch_hits == 1 and c.stats.parries == 0, "A premature swipe only scratches")
	if not _open(Step.PARRY):
		return false
	if retry:
		_slash(Vector2.DOWN)
		_check(c.stats.parries == 0, "Wrong axis does not earn a break")
		_slash(Vector2.LEFT, true)
		_check(lesson.step == Step.COUNTER and c.phase == Phase.BREAK_WINDOW, "Mouse backhand parries the same tell")
		if not _open(Step.PARRY):
			return false
		_check(c.stats.damage_dealt == 0, "Expired opportunity retries just the last tell")
	_slash(Vector2.RIGHT)
	_advance(0.13)
	_check(lesson.step == Step.COUNTER and c.stats.parries == 1 and c.phase == Phase.BREAK_WINDOW, "Touch earns a real opening")
	_three_cuts()
	return _wait(func(): return lesson.step == Step.GEAR, "Fitting after three contacts")

func _fitting(retry: bool) -> void:
	var c := lesson.battle
	var before := receipts.size()
	_check(panel.confirm.disabled, "A ward must be selected")
	if retry:
		var cold := panel.choices.shd_frost_ward.get_global_rect().get_center()
		_mouse(cold, true)
		_mouse(cold, false)
		_check(panel.choices.shd_frost_ward.button_pressed and not panel.confirm.disabled, "Native mouse selection")
		_tap(panel.confirm)
		_key(KEY_SPACE, true)
		_wait(func(): return c.stats.blocks == 1, "Test cold resistance")
		_key(KEY_SPACE, false)
		_check(c.stats.elemental_taken > 0 and c.stats.elemental_blocked == 0, "Wrong shield really leaks")
		_wait(func(): return lesson.step == Step.GEAR, "Change shield without replaying the whole duel")
		_check(receipts.size() == before, "Wrong ward cannot finish")
		_key(KEY_2, true)
		_key(KEY_2, false)
		_key(KEY_ENTER, true)
		_key(KEY_ENTER, false)
	else:
		_tap(panel.choices.shd_ember_ward)
		_tap(panel.confirm)
	_check(panel.arena.hero._shield_key == EBItemCatalog.get_item("shd_ember_ward").mesh_key, "Temporary kit rendered")
	_check(lesson.step == Step.PROOF and c.player_resistances.has(EBTypes.Element.FIRE), "Borrowed ward in engine")
	var point := panel.shield.get_global_rect().get_center()
	if retry:
		_mouse(point, true)
	else:
		_touch(point, true)
	_wait(func(): return c.stats.elemental_blocked > 0, "Same move, now resisted")
	_check(c.player_hp == c.player_max_hp and c.stats.blocks == 1, "Resisted cut fully guarded")
	_wait(func(): return receipts.size() > before, "Finish after proof")
	if retry:
		_mouse(point, false)
	else:
		_touch(point, false)
	lesson.skip()
	_check(receipts.size() == before + 1 and receipts.back(), "Completion is one-shot")

func _run() -> void:
	for retry in [true, false]:
		frame_delta = 1.0 / 30.0 if retry else DT
		await _mount()
		if _fight(retry):
			_fitting(retry)
		lesson.free()
		if failed:
			break
	if not failed:
		await _mount()
		_key(KEY_SPACE, true)
		_key(KEY_ESCAPE, true)
		_key(KEY_ESCAPE, false)
		_key(KEY_SPACE, false)
		_check(receipts == [true, true, false], "Host receives Esc while holding guard")
		lesson.free()
		await _mount()
		_tap(panel.skip)
		lesson.skip()
		_check(receipts == [true, true, false, false], "Visible touch skip is one-shot")
	_intact()
	game.free()
	await process_frame
	print("Training: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)
