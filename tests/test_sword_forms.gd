extends "res://tests/test_practice.gd"

## Four live exchanges with the same level, opening slot and player kit.
## Five further fights earn different endings. No injected HP, charge,
## phases, poses or damage. Also drives the native movie renderer.
const D := EBTypes.Dir8
const Finish := Main.Finish
const Style := Finish.Style
const DUELS := {
	"inferno_paladin": [D.RIGHT, D.LEFT, D.RIGHT],
	"frost_paladin": [D.RIGHT, D.LEFT, D.DOWN],
	"storm_paladin": [D.LEFT, D.RIGHT, D.UP],
	"venom_paladin": [D.RIGHT, D.LEFT, D.LEFT],
}
const CODAS := {
	"quick": ["assassin", "wpn_frost_king", 0, Style.SWEEP],
	"hammer": ["iron_warden", "wpn_doom_hammer", 0, Style.HEAVE],
	"joint": ["horned_guardian", "wpn_colossus_blade", 1, Style.THRUST],
	"ice": ["iron_golem", "wpn_steel_edge", 0, Style.CAST],
	"venin": ["iron_guard", "wpn_poison_scythe", 0, Style.FADE],
}
var native := false
var marks := {}
var opponent := ""
var at_launch := Vector3.ZERO
var worst_time := 0.0
var worst_gap := 0.0
var styles := {}

func _frame() -> void:
	await process_frame

func _mark(label: String) -> void:
	marks[label] = game.combat.battle_time

func _run() -> void:
	_check_schools()
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = not native
	root.add_child(game)
	await physics_frame
	var profile := game.progression.to_dict()
	var menu := game.hud.armory_menu
	menu.open_menu(game.progression, game._settings, "codex", "inferno_paladin")
	await _frame()
	book = menu._codex
	_tap(book.practice)
	await _frame()
	_pick(Slot.ARMOR, "arm_iron")
	_pick(Slot.SHIELD, "shd_crusader")
	_pick(Slot.WEAPON, "wpn_colossus_blade")
	for key in DUELS.keys() + CODAS.keys():
		opponent = key
		var extra := CODAS.has(key)
		book.select_enemy(CODAS[key][0] if extra else key, true)
		book._select_stage(3)
		book.setup_panel.level.value = 1 if extra else 3
		book._select_chain(CODAS[key][2] if extra else 0)
		if extra:
			_pick(Slot.WEAPON, CODAS[key][1])
			_pick(Slot.RING, "rng_ice_fire" if key == "ice" else "rng_shattered")
		for i in 3:
			await _frame()
		if key == "inferno_paladin":
			_tap(book.setup_panel.counter)
			await _frame()
			_expect("90 → 172" in book.setup_panel.offense.text, "The recommendation beats the borrowed 90-point weapon")
			_mark("kit")
			_pick(Slot.SHIELD, "shd_crusader")
			_pick(Slot.WEAPON, "wpn_colossus_blade")
			await _frame()
		_tap(book.launch)
		marks.clear()
		if extra:
			await _coda(CODAS[key])
		else:
			await _exchange()
		if game.hud.practice_result.is_empty():
			break
		_tap(game.hud._cp_retreat)
		await _frame()
	_expect(styles.size() == Style.size(), "Both horizontal weapon classes, both verticals, thrust, spell and pulse")
	_expect(game.progression.to_dict() == profile and saves.writes.is_empty(), "No loan, record or reward survives these exchanges")
	game.sfx.muted = true
	game.free()
	await process_frame
	print("Finishes: %d styles, peak held time error %.3f ms, edge to effect %.1f mm" % [styles.size(), worst_time * 1000, worst_gap * 1000])
	print("Sword forms: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _check_schools() -> void:
	var trial := Main.TrialRun.new()
	var paths := {}
	var openings := {}
	var timings: Array[float] = []
	for id in DUELS:
		var chains: Array = EBEnemyCatalog.build_enemy(id).chains
		trial.wins = Main.TrialRun.WATCH.find(id)
		var watch := trial._opponent()
		var first: Dictionary = EBEnemyCatalog.stage_chain(chains[0], 3)[0]
		openings[first.dir] = true
		timings.append(first.windup + first.active * EBCombatEngine.IMPACT_FRACTION)
		for i in chains.size():
			var path := ""
			for j in chains[i].size():
				var m: Dictionary = chains[i][j]
				var alt: Dictionary = watch.chains[i][j]
				_expect(m.dir == alt.dir and m.kind == alt.kind and m.get("feint") == alt.get("feint")
					and alt.element == (watch.element if m.kind == Kind.SLASH else EBTypes.Element.NONE),
					id + ": changing the trial enchantment cannot change the stance or enchant a limb")
				path += "%d:%d " % [m.kind, m.dir]
			paths[path] = true
	timings.sort()
	_expect(paths.size() == 8 and openings.size() == 4, "Four distinct opening lines and eight distinct phrases")
	for i in range(1, timings.size()):
		_expect(timings[i] - timings[i - 1] >= 0.075, "First contacts separated by more than four 60 Hz ticks")

func _cut(direction: int) -> void:
	var start := root.get_visible_rect().get_center()
	_touch(5, start, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 5
	drag.relative = Vector2.from_angle(EBTypes.dir_to_angle(direction)) * 180.0
	drag.position = start + drag.relative
	root.push_input(drag, true)
	_touch(5, drag.position, false)

func _exchange() -> void:
	var c := game.combat
	var hero := game.player_rig
	var foe := game._active_enemy_rig
	var hud := game.hud
	_expect(game._in_combat and c.enemy.id == opponent and c.player_attack == 90 and c.enemy_stage == 3,
		opponent + ": selected opening with an unenchanted greatsword")
	if not game._in_combat:
		return
	var moves: Array = book.moves
	# The walk-in precedes combat time and gives neither charge nor XP loss.
	var expected_time := c.phase_timer - c.arrival_left
	var shield := hud.get_shield_rect().get_center()
	var pause_rect := hud._btn_pause.get_global_rect()
	var camera := game.cam_director.camera
	var pause_gap := INF
	var blocked := 0
	var slashes := 0
	var next := INF
	var step := root.get_process_delta_time()
	var style: int = {"inferno_paladin": Style.HEAVE, "frost_paladin": Style.DROP,
		"storm_paladin": Style.RISE, "venom_paladin": Style.HEAVE}[opponent]
	_expect(foe._form.form == book.preview._rig._form.form and foe._form.form == EBEnemyCatalog.Motion.FORMS[opponent],
		opponent + ": the turntable and duel mount the same stance")
	for i in ceili((9.0 + game._duel_role.duration + game._duel_role.closing) / step):
		await _frame()
		if not hud.practice_result.is_empty():
			break
		if i == 0:
			_mark("start")
		if c.phase == Phase.NEUTRAL and not marks.has("ready") and c.phase_timer < 0.47:
			_mark("ready")
			_touch(2, shield, true)
		if c.phase == Phase.ENEMY_WINDUP:
			# A raised blade can read clearly above the shield yet run
			# behind the pause medallion between the sampled tell frames.
			var edge := foe.get_blade_world_segment()
			var nearest := Geometry2D.get_closest_point_to_segment(pause_rect.get_center(),
				camera.unproject_position(edge[0]), camera.unproject_position(edge[1]))
			pause_gap = minf(pause_gap, nearest.distance_to(pause_rect.get_center()) - pause_rect.size.x * 0.5)
			var n := str(c.chain_index + 1)
			if not marks.has("open" + n):
				_mark("open" + n)
			var fraction := 1.0 - c.phase_timer / float(c.current_move.windup)
			if fraction >= 0.49 and not marks.has("chamber" + n):
				_mark("chamber" + n)
			if fraction >= 0.89 and not marks.has("tell" + n):
				_mark("tell" + n)
		if c.stats.blocks > blocked:
			var move: Dictionary = moves[blocked]
			var contact := expected_time + float(move.windup) + float(move.active) * EBCombatEngine.IMPACT_FRACTION
			_expect(move == c.current_move and absf(c.battle_time - contact) < 0.035,
				opponent + ": actual shield contact matches the inspector, blow " + str(blocked + 1))
			_expect(hero._pose == "block_hit" and hero._pose_dir == move.dir
				and is_equal_approx(hero._hit_strength, EBEnemyCatalog.Motion.impact_force(move, foe.inertia)),
				opponent + ": shield receives the authored line and force")
			expected_time += move.windup + move.active + move.recovery
			blocked += 1
			_mark("guard" + str(blocked))
		if c.phase == Phase.BREAK_WINDOW:
			if not marks.has("opening"):
				_touch(2, shield, false)
				_mark("opening")
				next = c.battle_time + 0.14
			if slashes < 3 and not game._impact_frozen and c.battle_time >= next:
				_cut(DUELS[opponent][slashes])
				slashes += 1
				next = c.battle_time + 0.26
		if game._impact_frozen and foe._pose == "hit_react" and not marks.has("hit" + str(slashes)):
			_expect((foe._pressure > 0.0) == (slashes == 2) and foe._cur_spine_rot.z * hero.stroke_direction().x < 0.0,
				opponent + ": second cut catches the unfinished first recoil but reverses the shoulders")
			_mark("hit" + str(slashes))
		if game._in_execution:
			_observe_end(style)
	_expect(is_finite(pause_gap) and pause_gap >= 6.0,
		"%s: %.1f canvas units between winding blade and pause button" % [opponent, pause_gap])
	_expect(c.stats.blocks == 3 and c.stats.damage_taken == c.stats.elemental_taken
		and c.player_shield_max - c.player_shield_hp == 3, opponent + ": every attack hits the guard once")
	_expect(slashes == 3 and marks.has("hit1") and marks.has("hit2") and marks.has("contact") and marks.has("ground")
		and hero._pose == "withdraw" and c.phase == Phase.VICTORY and hud.practice_result == "试战胜利",
		opponent + ": two recoils and a single final stroke, then withdraw")
	_expect(c.stats.physical_dealt == floori(c.enemy_max_hp / 3.0) and not c.stats.spells_cast and not c.stats.stabs,
		opponent + ": no extra finisher damage")
	if blocked == 3:
		print("%s: first %.3f, guard %.3f / %.3f / %.3f, pause clearance %.1f" % [opponent,
			marks.guard1 - marks.open1, marks.guard1, marks.guard2, marks.guard3, pause_gap])

func _ice_rune() -> void:
	_tap(game.hud._btn_magic)
	_expect(game.combat.magic_drawing, "Open the ring during an incoming hammer windup")
	var guide := game.rune_recognizer.guide_stroke(EBTypes.SpellId.ICE)
	var bounds := Rect2(guide[0], Vector2.ZERO)
	for p in guide:
		bounds = bounds.expand(p)
	var center := root.get_visible_rect().get_center()
	var last := center + (guide[0] - bounds.get_center()) * 300.0 / bounds.size.length()
	_touch(3, last, true)
	for point in EBRuneRecognizer._resample(guide, 15):
		await _frame()
		var drag := InputEventScreenDrag.new()
		drag.index = 3
		drag.position = center + (point - bounds.get_center()) * 300.0 / bounds.size.length()
		drag.relative = drag.position - last
		last = drag.position
		root.push_input(drag, true)
	_touch(3, last, false)

func _coda(row: Array) -> void:
	var c := game.combat
	var hud := game.hud
	var shield := hud.get_shield_rect().get_center()
	var hp := c.enemy_hp
	var acted := false
	var raised := false
	var next := INF
	_expect(game._in_combat and c.enemy.id == row[0] and c.enemy_stage == 3, opponent + ": launch selected opening")
	for i in ceili((10.0 + game._duel_role.duration + game._duel_role.closing) / root.get_process_delta_time()):
		await _frame()
		if not hud.practice_result.is_empty():
			break
		if i == 0:
			_mark("start")
		if game._in_execution:
			_observe_end(row[3])
			continue
		if raised and c.move_resolved:
			_touch(2, shield, false)
			raised = false
		if c.phase == Phase.ENEMY_WINDUP:
			if not acted and row[3] == Style.CAST:
				_mark("rune")
				await _ice_rune()
				acted = true
			elif c.phase_timer <= 0.12 and not c.dodge_timer and not raised:
				if c.current_move.dodgeable:
					_tap(hud._btn_dodge_r if c.current_move.dodge_safe == EBTypes.DodgeSide.RIGHT else hud._btn_dodge_l)
				else:
					_touch(2, shield, true)
					raised = true
		if acted:
			continue
		if row[3] == Style.THRUST and hud.stab_visible():
			_mark("spot")
			_tap(hud._btn_stab)
			acted = true
		elif row[3] != Style.THRUST and c.phase == Phase.BREAK_WINDOW:
			if not is_finite(next):
				_mark("opening")
				next = c.battle_time + 0.24
			if c.battle_time >= next:
				_cut(D.RIGHT)
				acted = true
	_expect(acted and marks.has("contact") and marks.has("ground") and hud.practice_result == "试战胜利"
		and c.stats.damage_dealt == hp and c.stats.stabs == int(row[3] == Style.THRUST)
		and c.stats.spells_cast == int(row[3] == Style.CAST), opponent + ": one victory from the intended input, no extra hit")

func _observe_end(style: int) -> void:
	var hero := game.player_rig
	var foe := game._active_enemy_rig
	var beat := game._finish
	if not beat:
		_expect(false, opponent + ": expected victory")
		return
	if not marks.has("finish"):
		_mark("finish")
		styles[beat.style] = true
		at_launch = foe.spell_target()
		_expect(beat.style == style and game.cam_director._finish == beat and foe._finish == beat,
			opponent + ": shared finish from the actual blow")
	if game._execution_hit > 0.0:
		return
	if not marks.has("contact"):
		_mark("contact")
		_expect(at_launch.distance_to(foe.spell_target()) < 0.001, opponent + ": fall cannot start before the impact frame")
		if style in [Style.CAST, Style.FADE]:
			_expect(not game.player_trail.emitting and beat.axis == Vector2.ZERO
				and hero._pose not in ["exec_stab", "swing", "jump_finisher"], opponent + ": no ghost sword")
			if style == Style.FADE:
				_expect(game._finishing_blow == "dot" and game.spell_fx._pulses.has(EBTypes.Element.POISON),
					"The lethal pulse also reaches the renderer")
			else:
				_expect(game._finishing_blow == "spell" and game.spell_fx.spell == EBTypes.SpellId.ICE,
					"The last cast retains the selected school")
		else:
			var at := EBSkinnedRig.STAB_CONTACT if style == Style.THRUST else hero.contact_delay(hero._pose == "jump_finisher")
			worst_time = maxf(worst_time, absf(at - hero._pose_time))
			_expect(worst_time < 0.0001 and not game.vfx._active_fx.is_empty(), opponent + ": one contact at the actual blade time")
			if not game.vfx._active_fx.is_empty():
				var point: Vector3 = game.vfx._active_fx.back().origin
				var edge := hero.get_blade_world_segment()
				var gap := point.distance_to(Geometry3D.get_closest_point_to_segment(point, edge[0], edge[1]))
				worst_gap = maxf(worst_gap, gap)
				_expect(gap < 0.06 and (style != Style.THRUST or point.distance_to(hero.to_global(hero._stab_point)) < 0.001),
					"%s: actual edge to impact %.1f mm" % [opponent, gap * 1000])
	if beat.phase(beat.duration - game._execution_left) >= 0.16 and not marks.has("recoil"):
		_mark("recoil")
	if game._execution_left < 0.90 and not marks.has("fall"):
		_mark("fall")
	if game._execution_left < 0.16 and not marks.has("ground"):
		_mark("ground")
		var direction := 1.0 if beat.opponent.prone() else -1.0
		_expect(hero._pose == "withdraw" and hero._finish == beat and foe._cur_pivot_pitch * direction > 1.27
			and foe._bone_local_xform("Hips").origin.y < 0.26 * foe.rig_height,
			opponent + ": shared release and completed fall before settlement")
