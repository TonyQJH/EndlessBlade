extends "res://tests/test_duel_integration.gd"

## Exercise the GUI and unhandled-input paths together. Insets and application
## notifications are injected; the OS gesture recognizer still needs a device.
const SCREENS := [
	[Vector2i(1920, 1080), Vector2(1920, 1080), Rect2(0, 0, 1920, 1080)],
	[Vector2i(2340, 1080), Vector2(1560, 720), Rect2(80, 12, 1464, 676)],
	[Vector2i(2340, 1080), Vector2(1560, 720), Rect2(16, 12, 1464, 676)],
	[Vector2i(1920, 1440), Vector2(1024, 768), Rect2(0, 12, 1024, 740)],
]

var view := SubViewport.new()
var well: EBInteractable
var turns: Array[Vector2] = []
var strokes: Array[Vector2] = []
var safe: Rect2

func _run() -> void:
	view.size = SCREENS[0][0]
	view.world_3d = World3D.new()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = true
	view.add_child(game)
	game.set_physics_process(false)
	game.input_router.explore_look.connect(func(delta: Vector2): turns.append(delta))
	game.input_router.combat_swipe.connect(func(a: Vector2, b: Vector2): strokes.append(b - a))
	for it in game.castle.interactables:
		if it.interact_id == "portal_well":
			well = it
		if it.interact_id == "enc_entry_guard":
			guard = it
	await physics_frame
	for screen in SCREENS:
		view.size = screen[0]
		var scale := Vector2(view.size) / Vector2(screen[1])
		var inset: Rect2 = screen[2]
		safe = Rect2(inset.position * scale, inset.size * scale)
		game.hud._apply_safe_area(screen[1], inset)
		await process_frame
		_expect(game.hud._explore_root.get_global_rect().is_equal_approx(safe), "Pixel insets in canvas coordinates: %s" % safe)
		_explore_edges()
		_duel_edges()
		_interrupt()
		_counter_turns()
		game._end_combat_to_explore()
	game.hud._apply_safe_area(Vector2(view.size), Rect2())
	_expect(game.hud._combat_root.get_global_rect().is_equal_approx(view.get_visible_rect()), "No stale insets after a layout reset")
	view.free()
	print("Touch edges: %d layouts, %d checks, %d failed" % [SCREENS.size(), checks, failed])
	quit(0 if failed == 0 else 1)

func _touch(index: int, pos: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = pos
	event.pressed = down
	view.push_input(event, true)

func _cancel(index: int, pos: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = pos
	event.canceled = true
	view.push_input(event, true)

func _drag(index: int, pos: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = pos
	view.push_input(event, true)

func _explore_edges() -> void:
	var hud := game.hud
	var router := game.input_router
	var origin := Vector2(safe.position.x + 3, safe.end.y - 3)
	var look := Vector2(safe.end.x - 4, safe.get_center().y)
	var across := Vector2(origin.x + 20, look.y + 40)
	turns.clear()
	_touch(2, origin, true)
	_touch(7, look, true)
	_expect(router.joy_active and router.move_vector.is_zero_approx(), "Touch near the home indicator starts still")
	_drag(2, origin + Vector2.UP * 160)
	_drag(7, across)
	_touch(8, across, true)
	_drag(8, look)
	_cancel(8, look)
	_expect(router.is_sprinting and router.move_vector.is_equal_approx(Vector2.UP) and turns == [across - look],
		"Crossing the seam or adding a third finger never swaps stick and camera")
	hud.set_joystick_visual(true, router.joy_origin, router.joy_current, router.is_sprinting)
	_expect(safe.grow(-hud.JOY_RIM).has_point(hud._joy_origin) and safe.grow(-hud.JOY_KNOB).has_point(hud._joy_pos)
		and (hud._joy_pos - hud._joy_origin).is_equal_approx(Vector2.UP * router.JOY_MAX_RADIUS),
		"The whole stick stays visible without changing drag direction or travel")
	_cancel(7, across)
	_drag(7, look)
	_expect(turns.size() == 1 and router.is_sprinting, "Canceling a look leaves the stick live")
	game.player.global_position = well.global_position
	hud.update_interact_prompt(well, safe.end - Vector2.ONE, true, true)
	var scout := hud._btn_scout.get_global_rect()
	_expect(not scout.intersects(hud._interact_ring_btn.get_global_rect())
		and not scout.intersects(hud._interact_lbl.get_global_rect()), "A low/right interaction never overlaps scout")
	_tap(hud._interact_ring_btn)
	_drag(2, origin + Vector2.RIGHT * 180)
	_expect(game.campaign.journey.travelling and not game._can_explore() and not router.joy_active,
		"The old contact cannot steer during a descent")
	game.campaign.skip()
	_expect(game.player.global_position.is_equal_approx(well.payload.dest) and not router.joy_active
		and router.move_vector.is_zero_approx() and not hud._joy_active, "Second-finger travel retires the old stick")
	_touch(2, origin, false)
	_touch(2, origin, true)
	_drag(2, origin + Vector2.UP * 100)
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_expect(not router.joy_active and router.move_vector.is_zero_approx() and not paused, "Backgrounding stops exploration")
	_touch(2, origin, false)
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)

func _duel_edges() -> void:
	var hud := game.hud
	var router := game.input_router
	game.player.global_position = guard.global_position + Vector3.BACK * 2.5
	game._begin_duel(guard)
	var plate := hud.get_shield_rect().get_center()
	var edge := Vector2(safe.end.x - 2.0, safe.get_center().y)
	var magic := hud._btn_magic.get_global_rect().grow(8)
	_expect(not magic.intersects(hud._e_stun_lbl.get_global_rect()) and not magic.intersects(hud._hit_result.get_global_rect()),
		"Defense advice and damage text clear the spell button")
	strokes.clear()
	_touch(4, plate, true)
	_touch(8, edge, true)
	_drag(8, safe.get_center())
	_cancel(8, plate)
	_expect(strokes.is_empty() and game.combat.is_blocking and router._swipe_finger == -1, "Canceled edge swipe leaves guard up")
	_cancel(4, edge)
	_expect(not game.combat.is_blocking and strokes.is_empty(), "Cancel off shield never attacks")
	for large in [false, true]:
		hud.set_large_dodge(large)
		for button in [hud._btn_dodge_l, hud._btn_dodge_r, hud._btn_magic, hud._btn_super, hud._btn_shield, hud._btn_pause]:
			_expect(safe.grow(0.5).encloses(button.get_global_rect()), "Action %d outside %s" % [button.kind, safe])
		var left := hud._btn_dodge_l.get_global_rect().get_center()
		var right := hud._btn_dodge_r.get_global_rect().get_center()
		_touch(4, plate, true)
		_touch(5, left, true)
		_drag(4, edge)
		_touch(4, edge, false)
		_expect(not game.combat.is_blocking and game.combat.dodge_held and strokes.is_empty(),
			"Dodge supersedes the older guard, including a late slide-off")
		_touch(6, right, true)
		_cancel(5, right)
		_expect(game.combat.dodge_held and game.combat.dodge_side == EBTypes.DodgeSide.RIGHT,
			"Canceling the old side does not cancel the new dodge")
		_cancel(6, left)
		_expect(not game.combat.dodge_held, "Canceling the current dodge stops its extension")
		strokes.clear()
	_touch(4, plate, true)
	_drag(4, edge)
	_touch(4, edge, false)
	_expect(strokes == [edge - plate] and not game.combat.is_blocking, "A deliberate slide to the screen edge attacks once")
	_touch(8, plate, true)
	_touch(9, edge, true)
	_drag(9, safe.get_center())
	_touch(9, safe.get_center(), false)
	_drag(8, edge)
	_touch(8, edge, false)
	_expect(strokes == [edge - plate, safe.get_center() - edge], "A two-finger slash cannot leave a second queued shield attack")

func _interrupt() -> void:
	var hud := game.hud
	game.combat.magic_charge = 100
	_tap(hud._btn_magic)
	var start := safe.get_center()
	_touch(3, start, true)
	_drag(3, start + Vector2.RIGHT * 80)
	_expect(game.combat.magic_drawing and hud._rune_stroke.size() == 2, "A stroke is in flight")
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_expect(paused and hud._combat_pause_modal.visible and hud._rune_stroke.is_empty(),
		"Repeated suspend and return require a deliberate resume")
	hud.combat_resume_pressed.emit()
	_touch(3, start, false)
	_expect(not paused and hud._rune_pad.visible and game.combat.magic_drawing
		and game.combat.magic_charge == 100 and hud._rune_stroke.is_empty(), "A stale lift cannot spend or cancel a fresh spell")
	_tap(hud._btn_shield)
	_expect(not game.combat.magic_drawing and not game.combat.is_blocking, "New contacts still interrupt and release normally")

func _counter_turns() -> void:
	var c := game.combat
	var p := safe.get_center()
	strokes.clear()
	_touch(4, p, true)
	_drag(4, p + Vector2.RIGHT * 190)
	_drag(4, p)
	_touch(4, p, false)
	_expect(strokes.size() == 1, "An ordinary held drag outside a break never auto-attacks")
	c._enter_break(EBTypes.BreakKind.BLOCK)
	game._step_combat(0.001)
	strokes.clear()
	var hp := c.enemy_hp
	_touch(0, p, true)
	_drag(0, p + Vector2.RIGHT * 47)
	_expect(strokes.is_empty(), "Do not convert a short reticle tap")
	_drag(0, p + Vector2.RIGHT * 48)
	_expect(strokes.size() == 1 and c.enemy_hp < hp, "React on drag at the same threshold as lift")
	var after := c.enemy_hp
	_drag(0, p + Vector2.RIGHT * 220)
	_drag(0, p + Vector2.RIGHT * 150)
	_drag(1, p)
	_expect(strokes.size() == 1 and game._buffered_cut.is_empty(), "Long continuation, jitter and another finger do not queue")
	_drag(0, p + Vector2.RIGHT * 110)
	_drag(0, p)
	_drag(0, p + Vector2.UP * 110)
	_expect(strokes.size() == 3 and strokes[1] == Vector2.LEFT * 110 and strokes[2] == Vector2.UP * 110
		and game._buffered_cut.dir == EBTypes.Dir8.UP and c.enemy_hp == after,
		"Reverse from the extremum, turn a corner, keep just the latest buffered cut")
	game._on_dodge_pressed(EBTypes.DodgeSide.RIGHT)
	_drag(0, p)
	_cancel(0, p)
	_expect(strokes.size() == 3 and game._buffered_cut.is_empty() and not game.input_router._can_turn,
		"A defense supersedes the running stroke, including a late drag and cancellation")
	game._on_menu_toggled()
	game.hud.restart_battle_pressed.emit()
	strokes.clear()
	game.combat._enter_break(EBTypes.BreakKind.BLOCK)
	var shield := game.hud.get_shield_rect().get_center()
	_touch(3, shield, true)
	_drag(3, shield + Vector2.UP * 130)
	_expect(strokes.size() == 1 and not game.combat.is_blocking and game.player_rig._pose == "swing",
		"Sliding clear of a held shield cuts immediately, not on finger-up")
	_touch(3, shield, false)
	_expect(strokes.size() == 1 and not game.input_router._can_turn, "A lift back over the button is not a return stroke")
