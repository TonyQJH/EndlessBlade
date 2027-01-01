extends "res://tests/test_duel_integration.gd"

## Native camera review. Use --fixed-fps 60 --script res://tests/render_motion.gd
## -- /absolute/directory [ui|motion]. Profiles and phase thresholds are
## staged; attacks and damage are driven by the real combat and pose clocks.
const Phase := EBTypes.CombatPhase
const FOES := ["assassin", "iron_guard", "horned_guardian", "iron_warden", "iron_golem"]
var output: String
var motion := false
var captures := 0

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty() or not args[0].is_absolute_path():
		push_error("Expected Metal or another native renderer and an absolute capture directory")
		quit(1)
		return
	output = args[0]
	motion = args.has("motion")
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = true
	root.add_child(game)
	await _frames(8)
	var menu := game.hud.armory_menu
	menu.open_menu(game.progression, game._settings, "codex", "assassin")
	await _frames(5)
	var book := menu._codex
	_tap(book.practice)
	await _frames(3)
	if not book.setup_panel:
		push_error("Practice setup did not open")
		quit(1)
		return
	for id in FOES:
		book.select_enemy(id, true)
		await _frames(4)
		if id == "assassin":
			_snap("practice")
		_tap(book.launch)
		if not game._in_combat:
			push_error("No practice fight for " + id)
			quit(1)
			return
		if id == "assassin":
			await _frames(32)
			_tap(game.hud._btn_pause)
			await _frames(3)
			_snap("pause")
			_tap(game.hud._cp_resume)
		if not args.has("ui"):
			await _attack(id)
			if id == "iron_golem":
				await _dodge_smash()
			if id in ["iron_guard", "iron_golem"]:
				await _counter(id)
				await _shield_beat(id)
		game._end_combat_to_explore()
		if args.has("ui"):
			break
	menu.closed.emit()
	if not args.has("ui"):
		for point in game.castle.interactables:
			if point.kind != EBInteractable.Kind.ENEMY or point.payload.enemy_id not in FOES:
				continue
			game.player.global_position = point.global_position + (Vector3.LEFT if point.interact_id.begins_with("enc_balcony") else Vector3.BACK) * 2.6
			game._begin_duel(point)
			await _frames(24)
			_snap(point.payload.enemy_id + "-ready")
			await _frames(19)
			for stage in [2, 3]:
				await _regroup(point.payload.enemy_id, stage)
			var c := game.combat
			c._damage_enemy(c.enemy_hp, EBTypes.Element.NONE, "preview")
			await _frames(22)
			_snap(point.payload.enemy_id + "-finish")
			await _frames(47)
			_snap(point.payload.enemy_id + "-fall")
			game._end_combat_to_explore()
	_expect(saves.writes.is_empty(), "No settlement during inspection")
	game.free()
	await process_frame
	print("Motion: %d native frames, %d failures" % [captures, failed])
	quit(0 if failed == 0 else 1)

func _attack(id: String) -> void:
	var c := game.combat
	for frame in 65:
		await RenderingServer.frame_post_draw
		if c.phase == Phase.ENEMY_WINDUP:
			break
	var move := c.current_move
	var expected: float = move.windup + move.active * EBCombatEngine.IMPACT_FRACTION
	var landed := -1
	for frame in 111:
		if frame > 0:
			await RenderingServer.frame_post_draw
		if frame == roundi(move.windup * 52):
			_snap(id + "-load")
		if c.stats.damage_taken > 0 and landed < 0:
			landed = frame
			_snap(id + "-hit")
		if motion and id in ["assassin", "iron_golem"] and frame % 2 == 0:
			_snap("%s-swing-%03d" % [id, frame])
	_expect(landed > 0 and absf(landed / 60.0 - expected) <= 1.0 / 60.0, id + ": expected timing")
	print("%s: hit on frame %d, expected %.3fs" % [id, landed, expected])

func _retry() -> void:
	game._on_menu_toggled()
	game.hud.restart_battle_pressed.emit()

func _shield_beat(id: String) -> void:
	# Stage the resource, never the pose. Test the short and long ends
	# of the shield's travel from the same touch controls as a live duel.
	_retry()
	var c := game.combat
	var hero := game.player_rig
	if id == "iron_golem":
		c.super_charge = 100.0
		await _frames(44)
		_tap(game.hud._btn_super)
		await _frames(10)
		_snap("shield-burst")
		_expect(c.break_kind == EBTypes.BreakKind.SUPER and hero.shield_contact(0.0).distance_to(hero.burst_target()) < 0.05
			and c.stats.damage_dealt == 0, "The shoulder step closes the titan gap without extra damage")
		return
	c.player_shield_hp = 1
	await _frames(64)
	var button := game.hud.get_shield_rect().get_center()
	_touch(2, button, true)
	for frame in 64:
		await RenderingServer.frame_post_draw
		if c.stats.shield_broken:
			_touch(2, button, false)
			_snap("shield-last")
			await _frames(12)
			_snap("shield-break")
			_expect(c.stats.damage_taken == 0 and hero._pose == "guard_break", "The plate falls wide after absorbing the final blow")
			return
	_expect(false, "The last point of guard was not consumed")

func _dodge_smash() -> void:
	_retry()
	var c := game.combat
	var evaded := -1
	for frame in 165:
		await RenderingServer.frame_post_draw
		if c.phase == Phase.ENEMY_ACTIVE and not c.move_resolved and c.dodge_timer <= 0.0:
			_tap(game.hud._btn_dodge_r)
		if c.stats.dodges > 0 and evaded < 0:
			evaded = frame
			_snap("iron_golem-dodge")
		if evaded >= 0 and not game._slam_pending:
			_snap("iron_golem-ground")
			_expect(frame > evaded and c.stats.damage_taken == 0 and not game.vfx._active_fx.is_empty(),
				"Ground impact follows the dodge, with no damage")
			return
	_expect(false, "No missed smash landed")

func _counter(id: String) -> void:
	_retry()
	await _frames(42)
	var c := game.combat
	c._enter_break(EBTypes.BreakKind.PARRY)
	await _frames(12)
	var contacts := 0
	var held := false
	var start := root.get_visible_rect().get_center()
	for frame in 70:
		# Buffer the next touch in the current hit stop.
		if frame == 0 or (game._impact_frozen and not held and contacts < 3):
			_touch(3, start, true)
			var drag := InputEventScreenDrag.new()
			drag.index = 3
			drag.position = start + Vector2.RIGHT * (-140 if contacts == 1 else 140)
			root.push_input(drag, true)
			_touch(3, drag.position, false)
		held = game._impact_frozen
		await RenderingServer.frame_post_draw
		if not held and game._impact_frozen:
			contacts += 1
			_snap("%s-counter-%d" % [id, contacts])
			_expect(game.vfx.multimesh.visible_instance_count > 0, id + ": contact sparks in the held frame")
	_expect(contacts == 3 and c.stats.huge_hits == 1, id + ": three strokes, one finisher")

func _regroup(id: String, stage: int) -> void:
	var c := game.combat
	c._damage_enemy(ceili(c.enemy_max_hp * 0.35), EBTypes.Element.NONE, "preview")
	var duration := c.phase_timer
	var name := "%s-%d" % [id, stage]
	_expect(c.phase == Phase.PHASE_TRANSITION and c.enemy_stage == stage, name + ": threshold")
	for frame in ceili(60 * duration):
		await RenderingServer.frame_post_draw
		if frame == roundi(60 * duration * 0.21):
			_snap(name + "-step")
		if frame == roundi(60 * duration * 0.58):
			_snap(name + "-answer")
		if motion and stage == 3 and id in ["assassin", "iron_golem"] and frame % 3 == 0:
			_snap("%s-cut-%03d" % [id, frame])
	await _frames(18)
	_snap(name + "-return")
	_expect(c.phase == Phase.NEUTRAL, name + ": return before the next windup")

func _frames(count: int) -> void:
	for frame in count:
		await RenderingServer.frame_post_draw

func _snap(label: String) -> void:
	var path := output.path_join(label + ".png")
	_expect(root.get_texture().get_image().save_png(path) == OK, path)
	captures += 1
