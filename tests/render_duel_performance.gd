extends "res://tests/render_duel_camera.gd"

## Entire exchanges through practice controls. Stage three makes it
## possible to see the opening and the fall in one uncut exchange.
const SCENES := {
	"stone": ["iron_golem", 0, 1, "wpn_broad_mace", [D.RIGHT, D.LEFT, D.UP, D.DOWN, D.RIGHT]],
	"watch": ["iron_guard", 1, 5, "wpn_colossus_blade", [D.RIGHT, D.LEFT]],
	"knives": ["assassin", 0, 1, "wpn_broad_mace", [D.LEFT, D.RIGHT, D.LEFT]],
	"shaft": ["horned_guardian", 1, 1, "wpn_colossus_blade", []],
	"plate": ["iron_warden", 1, 1, "wpn_doom_hammer", [D.LEFT, D.RIGHT]],
	"oath": ["knight_templar", 0, 1, "wpn_endless_blade", [D.DOWN]],
	"troll": ["feral_troll", 1, 1, "wpn_endless_blade", [D.UP]],
	"king": ["the_god_king", 0, 1, "wpn_endless_blade", [D.RIGHT, D.LEFT, D.RIGHT]],
}
var profile: Camera3D
var _frames := ""
var _image: Image
var _first_frame := -1
var _last_frame := -1

func _frame() -> void:
	await super._frame()
	if not _frames:
		return
	# MovieWriter supplies the continuous audio. Read the rendered image
	# here as well: on Metal the first flash of a hit can be presented
	# between consecutive MovieWriter reads, especially on a covered window.
	var tick := Engine.get_process_frames()
	if _first_frame < 0:
		_first_frame = tick
	elif tick != _last_frame + 1:
		_expect(false, "Missing presentation tick %d -> %d" % [_last_frame, tick])
	_last_frame = tick
	_image = root.get_texture().get_image()
	if _image.save_jpg(_frames.path_join("%06d.jpg" % tick), 0.97) != OK:
		_expect(false, "Cannot capture tick %d" % tick)
		quit(1)

func _mark(key: String) -> void:
	if marks.has(key):
		return
	marks[key] = game.combat.battle_time
	var name := scene + "-" + key
	# MovieWriter advances on process ticks. The displayed frame count
	# can stop when a covered window is drawing through force_draw().
	print("%04d  %s" % [Engine.get_process_frames(), name])
	var frame := _image if _image else root.get_texture().get_image()
	_expect(frame.save_png(output.path_join(name + ".png")) == OK, name)

func _side_view() -> void:
	# A second eye for the footwork proof only. The original camera still
	# projects every input and the two fighters stay in the same world.
	var view := SubViewport.new()
	view.world_3d = root.world_3d
	view.size = root.size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	profile = Camera3D.new()
	profile.fov = 42.0
	view.add_child(profile)
	var layer := CanvasLayer.new()
	layer.layer = 101
	root.add_child(layer)
	var frame := TextureRect.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(frame)
	frame.texture = view.get_texture()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless" or not args[0].is_absolute_path() \
			or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		push_error("Use a native viewport and -- /absolute/output [scene ...]")
		quit(1)
		return
	output = args[0]
	if args.has("frames"):
		_frames = output.path_join("frames")
		args.remove_at(args.find("frames"))
		if DirAccess.make_dir_recursive_absolute(_frames) != OK:
			quit(1)
			return
	root.unresizable = true
	if not RenderingServer.render_loop_enabled:
		process_frame.connect(func(): RenderingServer.force_draw.call_deferred(false, root.get_process_delta_time()))
		await process_frame
		await process_frame
	game = Main.new()
	game.save_manager = saves
	root.add_child(game)
	await physics_frame
	if args.has("side"):
		_side_view()
	var original := game.progression.to_dict()
	var menu := game.hud.armory_menu
	menu.open_menu(game.progression, game._settings, "codex", "iron_guard")
	await _frame()
	book = menu._codex
	_tap(book.practice)
	await _frame()
	_pick(Slot.ARMOR, "arm_iron")
	_pick(Slot.SHIELD, "shd_iron_guard")
	for key in SCENES:
		if args.size() > (2 if profile else 1) and not args.has(key):
			continue
		scene = key
		marks.clear()
		var row: Array = SCENES[key]
		book.select_enemy(row[0], true)
		book._select_stage(3)
		book.setup_panel.level.value = row[2]
		book._select_chain(row[1])
		_pick(Slot.WEAPON, row[3])
		for i in 5:
			await _frame()
		_tap(book.launch)
		_expect(game._in_combat and game.combat.enemy.id == row[0] and game.combat.enemy_stage == 3,
			scene + ": enter selected duel")
		if not game._in_combat:
			break
		await _exchange(row[4])
		if not game.hud.practice_result.is_empty():
			_tap(game.hud._cp_retreat)
		else:
			game._on_menu_toggled()
			game.hud.retreat_battle_pressed.emit()
		await _frame()
		_expect(not game._in_combat and not paused, scene + ": return to practice")
	_expect(game.progression.to_dict() == original and saves.writes.is_empty(), "No change to the real slot")
	game.sfx.muted = true
	game.free()
	await process_frame
	await process_frame
	if _frames:
		print("Direct frames: %d-%d" % [_first_frame, _last_frame])
	print("Duel performance: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)

func _swing(direction: int) -> void:
	var center := game.cam_director.camera.unproject_position(game._active_enemy_rig.spell_target())
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.relative = Vector2.from_angle(EBTypes.dir_to_angle(direction)) * 185.0
	drag.position = center + 0.5 * drag.relative
	_touch(3, center - 0.5 * drag.relative, true)
	root.push_input(drag, true)
	_touch(3, drag.position, false)

func _exchange(cuts: Array) -> void:
	var c := game.combat
	var hud := game.hud
	var foe := game._active_enemy_rig
	var hero := game.player_rig
	if profile:
		var height := maxf(foe.rig_height, 2.15)
		var focus := foe.global_position.lerp(hero.global_position, 0.46) + Vector3.UP * height * 0.52
		var side := hero.global_position.direction_to(foe.global_position).cross(Vector3.UP).normalized()
		profile.look_at_from_position(focus + side * height * 1.74 + Vector3.UP * 0.27, focus)
	var hp := c.enemy_hp
	_expect(foe.entrance == game._duel_role and hero.entrance == foe.entrance and c.arrival_left > 0.0,
		"%s: both at the approach mark before first tick (%.3fs)" % [scene, c.phase_timer])
	var handled := -1
	var raised := false
	var next := INF
	var strokes := 0
	var shield := hud.get_shield_rect().get_center()
	var roar := false
	for tick in ceili(28.0 / root.get_process_delta_time()):
		await _frame()
		if not hud.practice_result.is_empty():
			break
		_mark("start")
		if tick == 0:
			_expect(foe.entrance and hero.entrance and c.arrival_left > 0.0,
				"%s: first frame %s/%s %.3fs" % [scene, hero._pose, foe._pose, c.phase_timer])
		if game._in_execution:
			var finish := game._finish
			if not finish:
				break
			_mark("finish")
			if game._execution_hit > 0.0:
				continue
			_mark("contact")
			var t := finish.phase(foe._pose_time)
			if t >= 0.247:
				_mark("resist")
			if t >= finish.opponent.accent:
				_mark("support")
			if t >= finish.opponent.answer_hit and not marks.has("reply"):
				_mark("reply")
				var point := finish.target()
				var edge := hero.get_blade_world_segment()
				var actual := hero.shield_contact(0.0) if finish.opponent.reply == Main.Role.Reply.BARGE else \
					Geometry3D.get_closest_point_to_segment(point, edge[0], edge[1])
				var miss := point.distance_to(actual)
				print("%s: paired contact error %.1f mm" % [scene, 1000.0 * miss])
				_expect(hero._pose == "withdraw" and miss < 0.095, scene + ": real-time weapon or shield contact")
			if t >= 0.64:
				_mark("turn")
			if t >= finish.floor_beat():
				_mark("land")
			if game._execution_left < 0.09:
				_mark("end")
			continue
		if foe.entrance:
			var t := foe._pose_time / foe._pose_duration
			if t >= 0.155:
				_mark("greet")
			if t >= 0.25:
				_mark("plant")
			if t >= 0.43:
				_mark("call")
			if t >= 0.53:
				_mark("challenge")
			if t >= 0.71:
				_mark("answer")
			if t >= 0.812:
				_mark("taunt")
			roar = roar or (game._arrival_beat == 2 and game.sfx.voice.playing)
		if raised and c.move_resolved:
			_touch(2, shield, false)
			raised = false
		if c.phase == Phase.ENEMY_WINDUP:
			_mark("wind")
			if c.phase_timer <= 0.59 * c.current_move.windup:
				_mark("coil")
			if handled != c.chain_index and c.phase_timer <= 0.105:
				handled = c.chain_index
				if scene in ["plate", "king"] and c.current_move.blockable and handled < 2:
					_touch(2, shield, true)
					raised = true
				else:
					_tap(hud._btn_dodge_r if c.current_move.dodge_safe == EBTypes.DodgeSide.RIGHT else hud._btn_dodge_l)
		if c.phase == Phase.ENEMY_ACTIVE and c.move_resolved:
			_mark("evade")
		if cuts.is_empty() and hud.stab_visible() and not c.stats.stabs:
			_mark("opening")
			if c.battle_time - float(marks.opening) >= 0.19:
				_tap(hud._btn_stab)
		if c.phase == Phase.BREAK_WINDOW and not cuts.is_empty():
			if not is_finite(next):
				_mark("opening")
				next = c.battle_time + 0.22
			if hero._pose == "swing" and hero._pose_time >= hero.contact_delay(false) * 0.70:
				_mark("advance")
			if c.battle_time >= next and strokes < cuts.size() and not game._impact_frozen:
				_swing(cuts[strokes])
				strokes += 1
				next = c.battle_time + 0.24
	_expect(marks.has("plant") and marks.has("answer") and marks.has("evade") and marks.has("end")
		and marks.has("support") and marks.has("land") and marks.has("reply") and marks.has("taunt"),
		scene + ": continuous entrance, decision, last exchange and release")
	_expect(c.stats.damage_dealt == hp and c.stats.stabs == int(cuts.is_empty()) and hud.practice_result == "试战胜利",
		scene + ": only earned damage, one victory")
	if game._duel_role.giant():
		_expect(roar, scene + ": audible challenge while raised")
	print("%s  HP %d; dodges %d, blocks %d, cuts %d, stabs %d, damage %d" % [
		scene, hp, c.stats.dodges, c.stats.blocks, strokes, c.stats.stabs, c.stats.damage_dealt])
