extends "res://tests/test_practice.gd"

## One live exchange, from the trial equipment picker to a three-cut
## counter without lifting. No forced phase, move, RNG or damage.
## Replay the same timed drags at 30/60/120 fps. A native renderer can
## take -- /absolute/capture/dir; cue numbers below are 60 Hz beats.
var output := ""
var tick := 0
var captured := {}
var strokes: Array[Vector2] = []

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		output = args[0]
		if DisplayServer.get_name() == "headless" or not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK:
			push_error("Capture requires a native renderer and an absolute output path")
			quit(1)
			return
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = output.is_empty()
	root.add_child(game)
	await physics_frame
	var profile := game.progression.to_dict()
	var menu := game.hud.armory_menu
	menu.open_menu(game.progression, game._settings, "codex", "iron_guard")
	await process_frame
	book = menu._codex
	_tap(book.practice)
	await process_frame
	_pick(Slot.ARMOR, "arm_iron")
	_pick(Slot.HELM, "hlm_warden")
	_pick(Slot.SHIELD, "shd_iron_guard")
	_pick(Slot.WEAPON, "wpn_ember")
	book.setup_panel.level.value = 24
	await process_frame
	_tap(book.launch)
	_expect(game._in_combat and game.combat.player_element == EBTypes.Element.FIRE, "Launch the fire blade trial")
	if game._in_combat:
		game.input_router.combat_swipe.connect(func(a: Vector2, b: Vector2): strokes.append(b - a))
		await _exchange()
		game._end_combat_to_explore()
	_expect(game.progression.to_dict() == profile and saves.writes.is_empty(), "No trial gear or rewards escape")
	game.sfx.muted = true
	game.free()
	await process_frame
	print("Blade response: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _snap(key: String) -> void:
	if captured.has(key):
		return
	captured[key] = tick
	if output:
		var image := root.get_texture().get_image()
		if image.save_png(output.path_join(key + ".png")) != OK:
			failed += 1
		print("%04d  %s" % [tick, key])

func _drag(pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 5
	e.position = pos
	root.push_input(e, true)

func _swipe(angle: float) -> void:
	var p := root.get_visible_rect().get_center()
	var end := p + Vector2.from_angle(angle) * 174.0
	_touch(5, p, true)
	_drag(end)
	_touch(5, end, false)

func _exchange() -> void:
	var c := game.combat
	var hero := game.player_rig
	var foe := game._active_enemy_rig
	var camera := game.cam_director.camera
	var center := root.get_visible_rect().get_center()
	var span := Vector2(178, -39)
	var age := -1
	var clock := 0.0
	var opening := -1
	var tested_guard := false
	var contacts := 0
	var held := false
	var queued := 0
	var intercept := INF
	var worst_gap := 0.0
	var lead_error := 0.0
	for i in 1120:
		if output.is_empty():
			await process_frame
		else:
			await RenderingServer.frame_post_draw
		tick = roundi(clock * 60.0)
		clock += game.get_process_delta_time()
		if tick >= 22 and not tested_guard:
			tested_guard = true
			_swipe(0.19)
		if hero._pose == "rebound" and not captured.has("intercept"):
			_snap("intercept")
			var edge := hero.get_blade_world_segment()
			var plate := foe.shield_contact(0.05)
			intercept = plate.distance_to(Geometry3D.get_closest_point_to_segment(plate, edge[0], edge[1]))
			_expect(c.enemy_hp == c.enemy_max_hp and c.phase == Phase.NEUTRAL and game._hit_stop_timer <= 0.0,
				"Striking a closed guard recoils without a free break or damage")
		if game._impact_frozen and not held:
			if hero._pose == "parry" and c.chain_index == 0:
				_snap("clean")
				_expect("精准招架" in game.hud._callout_lbl.text and game.vfx._flash.visible and game.cam_director._contact_zoom > 2.0,
					"A precise read is visible on the held parry frame")
			elif hero._pose in ["swing", "jump_finisher"]:
				contacts += 1
				_snap("contact-%d" % contacts)
				var axis := hero.stroke_direction()
				var edge := hero.get_blade_world_segment()
				var target := foe.spell_target()
				var anchor := hero.to_global(hero._counter_target)
				var aim_error := anchor.distance_to(Geometry3D.get_closest_point_to_segment(anchor, edge[0], edge[1]))
				_expect(aim_error < 0.05, "Recover the moving target before holding cut %d: %.1f mm" % [contacts, 1000 * aim_error])
				worst_gap = maxf(worst_gap, target.distance_to(Geometry3D.get_closest_point_to_segment(target, edge[0], edge[1])))
				lead_error = maxf(lead_error, absf(hero._pose_time - hero.contact_delay(contacts == 3)))
				var trail := game.player_trail._samples
				_expect(trail.size() >= 2 and trail.back().tip.is_equal_approx(edge[1]),
					"Even the last partial render interval submits the live tip before freezing")
				_expect(foe._pose == "hit_react" and foe._pose_time == 0.0 and foe._cur_spine_rot.z * axis.x < -0.01,
					"Already recoiling with this stroke, not the previous one: cut %d, roll %.3f" % [contacts, foe._cur_spine_rot.z])
				_expect(game.vfx._flash.visible and game.hud.feedback._number > 0.0
					and game.hud._e_hp_loss.size.x > game.hud._e_hp_fill.size.x
					and camera.is_position_in_frustum(foe.spell_target()), "Light, damage strip, victim and number at contact")
				_expect(axis.dot(span.normalized()) * (-1 if contacts == 2 else 1) > 0.999
					and game.player_trail.trail_color == EBGameHud.Glyph.COLORS[c.player_element],
					"The blade keeps the actual shallow angle and the weapon's colour")
		held = game._impact_frozen
		match c.phase:
			Phase.ENEMY_WINDUP:
				if c.chain_index == 1 and c.phase_timer < 0.09 and c.dodge_timer <= 0:
					_tap(game.hud._btn_dodge_l)
			Phase.ENEMY_ACTIVE:
				var to_hit: float = c.phase_timer - c.current_move.active * (1.0 - EBCombatEngine.IMPACT_FRACTION)
				if not c.move_resolved and c.chain_index != 1 and to_hit < 0.07:
					_swipe(c.current_move.angle)
				elif c.move_resolved and c.chain_index == 1:
					_snap("lean")
			Phase.CLASH_QTE:
				if tick % 8 == 0:
					_tap(game.hud._btn_clash)
			Phase.BREAK_WINDOW:
				if opening == -1:
					opening = tick
				# Low frame rates can receive multiple motion events at once.
				while age < tick - opening:
					age += 1
					match age:
						14:
							strokes.clear()
							_touch(5, center - span, true)
						15:
							_drag(center - span * 0.70)
							_expect(strokes.size() == 1 and game.hud.feedback._number == 0 and not game._impact_frozen,
								"The initial 55 px drag starts the cut before release without showing damage")
						17: _drag(center)
						19: _drag(center + span)
						21: _drag(center + span * 0.88)
						24, 35:
							_drag(center + span * (0.4 if age == 24 else -0.4))
							queued += int(not game._buffered_cut.is_empty())
						26, 37: _drag(center)
						28: _drag(center - span)
						39: _drag(center + span)
						40: _touch(5, center + span, false)
						54: _snap("follow")
		if age >= 85:
			break
	print("Deflection: %.1f mm, %d queued turns, %d held contacts, torso %.3f m, pose error %.1f ms" % [
		intercept * 1000.0, queued, contacts, worst_gap, lead_error * 1000.0])
	_expect(worst_gap < foe.rig_height * 0.15 and lead_error < 0.0001,
		"Even when a render frame spans two physics ticks the held blade reaches the target")
	_expect(intercept < 0.025 and captured.has("clean") and captured.has("lean"), "The opening swipe meets the plate before live defense")
	_expect(c.stats.parries == 2 and c.stats.dodges == 1 and c.stats.damage_taken == 0, "Two parries and a dodge earn the counter")
	_expect(strokes.size() == 3 and queued == 2 and contacts == 3 and c.stats.huge_hits == 1,
		"Hold, turn twice and lift: three strokes, three contacts and one finisher")
	_expect(c.stats.damage_dealt == 4 * (c.player_attack + c.player_element_power) and c.stats.stabs == 0,
		"Two cuts and one double hit; a lift never stabs")
	_expect(game.hud.feedback._number == 0 and not game.vfx._flash.visible and absf(camera.h_offset) < 0.001,
		"All transient feedback settles inside the same opening")
