class_name TestCombatEngine
extends RefCounted

static func _base_player(extra: Dictionary = {}) -> Dictionary:
	var p: Dictionary = {
		"level": 10,
		"max_hp": 1200,
		"hp": 1200,
		"attack": 50,
		"element": EBTypes.Element.FIRE,
		"element_power": 30,
		"shield": 15,
		"resistances": [],
		"magic": 15,
		"spells": [
			{"id": EBTypes.SpellId.HEAL, "level": 2},
			{"id": EBTypes.SpellId.SHOCK, "level": 2},
			{"id": EBTypes.SpellId.FIRE, "level": 2},
		],
	}
	for k in extra.keys():
		p[k] = extra[k]
	return p

static func _dummy_enemy(chains: Array, extra: Dictionary = {}) -> Dictionary:
	var e: Dictionary = {
		"id": "test_titan",
		"name_zh": "测试泰坦",
		"name_en": "Test Titan",
		"archetype": EBTypes.EnemyArchetype.SWORD_SHIELD,
		"level": 10,
		"max_hp": 2000,
		"attack": 80,
		"element": EBTypes.Element.NONE,
		"resistances": [],
		"chains": chains,
		"gold_reward": 500,
		"xp_reward": 1000,
		"is_boss": false,
	}
	for k in extra.keys():
		e[k] = extra[k]
	return e

static func _tick(eng: EBCombatEngine, seconds: float, step_dt: float = 0.02) -> void:
	var rem: float = seconds
	while rem > 1e-9:
		var dt: float = minf(step_dt, rem)
		eng.step(dt)
		rem -= dt

static func _battle(chains: Array, player: Dictionary = {}, enemy: Dictionary = {}) -> EBCombatEngine:
	var eng := EBCombatEngine.new(42)
	eng.start_battle(_base_player(player), _dummy_enemy(chains, enemy))
	return eng

static func _events(eng: EBCombatEngine, kind: String) -> Array[Dictionary]:
	return eng.events.filter(func(ev: Dictionary) -> bool: return ev.type == kind)

static func _test_spell_scaling(t: RefCounted) -> void:
	# Formula coverage is distinct from which ranks are present on a ring.
	var recognizer := EBRuneRecognizer.new()
	for spell in range(EBTypes.SpellId.FIRE, EBTypes.SpellId.DARK + 1):
		var previous := 0
		for rank in range(1, 7):
			var duel := _battle([], {"hp": 1, "max_hp": 100000, "shield": 200,
				"spells": [{"id": spell, "level": rank}]}, {"max_hp": 100000})
			duel.player_shield_hp = 0
			duel.begin_magic_draw()
			var result := duel.submit_magic_stroke(recognizer.guide_stroke(spell), recognizer)
			var value := int(result.get("damage", result.get("healed", result.get("shield_restored", 0))))
			t.expect(result.cast and value > previous and duel.magic_charge == 0.0 and
				duel.stats.spells_cast == 1 and _events(duel, "spell_cast").size() == 1,
				"Spell %d rank %d increases its own effect once per stroke" % [spell, rank])
			previous = value

static func _test_spell_effects(t: RefCounted, move: Dictionary) -> void:
	var spells := EBTypes.SpellId
	var elements := EBTypes.Element
	var player := {"magic": 10, "hp": 800, "element": elements.NONE, "spells": []}
	for id in [spells.FIRE, spells.ICE, spells.SHOCK, spells.DARK]:
		player.spells.append({"id": id, "level": 1})

	for dt in [1.0 / 30, 1.0 / 60, 1.0 / 120, 5.0]:
		var fire := _battle([], player)
		fire.cast_spell(spells.FIRE)
		_tick(fire, 1.5, dt)
		var damage := _events(fire, "enemy_damaged")
		t.expect(damage.size() == 4 and damage[0].damage == 100 and damage[1].damage == 20
			and is_equal_approx(damage[1].time, 0.5) and is_equal_approx(damage[2].time, 1.0)
			and is_equal_approx(damage[3].time, 1.5) and fire.enemy_hp == 1840 and fire.active_dots.is_empty(),
			"Burn lands three times at half-second intervals, dt=%s" % dt)

		var ice := _battle([[move, move, move]], player)
		ice.step(0.90)
		ice.cast_spell(spells.ICE)
		ice.step(0.75)
		t.expect(ice.chilled_moves_left() == 2 and is_equal_approx(ice.magic_charge, 7.5)
			and is_equal_approx(ice.phase_timer, 0.60 / 0.70) and ice.current_chain[0] == move,
			"Interrupt costs no chill charge; player clock and source moves unchanged, dt=%s" % dt)
		# This fixture has 0.60 windup, 0.22 active and 0.24 recovery.
		var slow_duration := 1.06 / 0.70
		_tick(ice, slow_duration * 2.0 + 0.90, dt)
		var impacts := _events(ice, "player_damaged")
		t.expect(impacts.size() == 3 and is_equal_approx(impacts[0].time, 1.65 + 0.721 / 0.70)
			and is_equal_approx(impacts[1].time, 1.65 + slow_duration + 0.721 / 0.70)
			and is_equal_approx(impacts[2].time, 1.65 + slow_duration * 2.0 + 0.721)
			and ice.chilled_moves_left() == 0 and ice.current_move == move, "Two slower attacks, then normal, dt=%s" % dt)

	var frost := _battle([[move]], player, {"max_hp": 250})
	frost.cast_spell(spells.ICE)
	frost.step(2.0) # Stage-two cutaway and return to stance.
	t.expect(frost.enemy_stage == 2 and frost.chilled_moves_left() == 2
		and is_equal_approx(frost.phase_timer, 0.60 * 0.92 / 0.70), "Chill stacks with stage speed, not cutscene time")
	frost.step(frost.phase_timer - 0.16)
	t.expect(frost.submit_slash(EBTypes.Dir8.RIGHT, 0.0).get("parry", false) and frost.chilled_moves_left() == 1,
		"Parry window follows the slower windup; a parried attack still spends a charge")
	frost.transition_follow_up_enemy(_dummy_enemy([[move]]))
	t.expect(frost.chilled_moves_left() == 0, "Chill cannot follow a different opponent")

	var shock := _battle([[move]], player)
	shock.step(1.47)
	shock.cast_spell(spells.SHOCK)
	t.expect(shock.break_kind == EBTypes.BreakKind.SHOCK and shock.active_dots.size() == 1
		and shock.submit_slash(EBTypes.Dir8.RIGHT, 0.0).hit == EBTypes.HitQuality.FULL,
		"Shock interrupts a live strike and allows a full counter, alongside its original damage ticks")
	shock.step(0.90)
	t.expect(shock.player_hp == 800 and shock.phase == EBTypes.CombatPhase.NEUTRAL
		and shock.submit_slash(EBTypes.Dir8.LEFT, PI).hit == EBTypes.HitQuality.BLOCKED,
		"Shock expires after 0.9 s, without replaying the interrupted blow")
	var combo := _battle([], player.merged({"super_charge": 100.0}))
	combo.activate_super()
	combo.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	combo.cast_spell(spells.SHOCK)
	combo.submit_slash(EBTypes.Dir8.LEFT, PI)
	t.expect(combo.break_kind == EBTypes.BreakKind.SUPER and combo.phase_timer == 4.8
		and combo.submit_slash(EBTypes.Dir8.RIGHT, 0.0).combo == EBTypes.ComboKind.HUGE,
		"Shock neither shortens a stronger break nor resets an in-progress combo")

	for sample in [[800, 2000, 30], [1196, 2000, 4], [1200, 2000, 0], [800, 40, 12]]:
		var dark := _battle([], player.merged({"hp": sample[0]}, true), {"max_hp": sample[1]})
		var cast := dark.cast_spell(spells.DARK)
		t.expect(cast.healed == sample[2] and dark.player_hp == sample[0] + sample[2]
			and _events(dark, "spell_cast")[0].healed == sample[2] and dark.stats.damage_taken == 0,
			"Dark reports effective healing, capped by missing HP and actual damage: %s" % [sample])

	for spell in player.spells:
		for resistance in [EBTypes.spell_to_element(spell.id), elements.SPECTRUM]:
			var guarded := _battle([[move]], player, {"resistances": [resistance]})
			guarded.step(0.95)
			var cast := guarded.cast_spell(spell.id)
			t.expect(cast.resisted and cast.damage == 10 and guarded.phase == EBTypes.CombatPhase.NEUTRAL
				and guarded.active_dots.is_empty() and guarded.chilled_moves_left() == 0 and guarded.player_hp == 800,
				"Resistance allows interrupt but no spell bonus: %d vs %d" % [spell.id, resistance])

	var weapon := _battle([], {"super_charge": 100.0})
	weapon.activate_super()
	weapon.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	t.expect(weapon.enemy_hp == 1920 and weapon.active_dots.is_empty(), "A fire blade still deals instant damage only")

	var mixed := _battle([], player.merged({"element": elements.POISON, "super_charge": 100.0}, true))
	mixed.activate_super()
	mixed.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	mixed.cast_spell(spells.FIRE)
	mixed.step(1.5)
	t.expect(mixed.enemy_hp == 2000 - 50 - 100 - 3 * 20 - 4 * 3 and mixed.active_dots.size() == 1
		and mixed.active_dots[0].ticks_left == 6, "Burn expires while weapon poison keeps its own cadence")
	mixed.step(2.0)
	t.expect(mixed.enemy_hp == 1760 and mixed.active_dots.is_empty(), "All ten weapon ticks still land")

static func _test_timing(t: RefCounted, move: Dictionary) -> void:
	# 0.85 neutral + 0.60 windup + 55% of 0.22 active. Recovery ends at 1.91.
	for dt in [1.0 / 120.0, 1.0 / 30.0, 0.117, 2.0]:
		var hit := _battle([[move]])
		_tick(hit, 2.0, dt)
		var hits := _events(hit, "player_damaged")
		t.expect(hits.size() == 1 and is_equal_approx(hits[0].time, 1.571)
			and hit.phase == EBTypes.CombatPhase.NEUTRAL and is_equal_approx(hit.phase_timer, 0.63),
			"Impact timestamp and recovery carry-over at dt=%s" % dt)

		var dodge := _battle([[move]])
		_tick(dodge, 1.2, dt)
		dodge.press_dodge(EBTypes.DodgeSide.RIGHT)
		dodge.release_dodge()
		_tick(dodge, 0.8, dt) # Expires at 1.58, after impact but before frame end.
		t.expect(dodge.stats.dodges == 1 and dodge.player_hp == 1200 and dodge.break_kind == EBTypes.BreakKind.DODGE
			and is_equal_approx(dodge.phase_timer, 1.91), "Dodge evaluated at impact, dt=%s" % dt)

		var dot := _battle([], {"magic": 10, "spells": [{"id": EBTypes.SpellId.SHOCK, "level": 1}]})
		dot.cast_spell(EBTypes.SpellId.SHOCK)
		_tick(dot, 10.0 / 3.0, dt)
		t.expect(dot.enemy_hp == 1850 and dot.active_dots.is_empty() and _events(dot, "enemy_damaged").size() == 11,
			"One direct hit plus ten ticks at dt=%s" % dt)

	var edge := _battle([[move]])
	edge.parry_assist = false
	edge.step(1.2899)
	var early := edge.submit_slash(EBTypes.Dir8.LEFT, PI)
	edge.step(0.0001)
	var on_time := edge.submit_slash(EBTypes.Dir8.LEFT, PI)
	t.expect(early.hit == EBTypes.HitQuality.SCRATCH and on_time.get("parry", false), "Strict parry opens exactly 160ms before active")
	var assisted := _battle([[move]])
	assisted.step(1.1299)
	t.expect(not assisted.parry_open() and not assisted.classify_swipe(Vector2.ZERO, Vector2.LEFT * 35).valid,
		"Short drags are not attacks before the window")
	assisted.step(0.0001)
	t.expect(assisted.parry_open() and assisted.can_parry(deg_to_rad(48)) and assisted.can_parry(deg_to_rad(132))
		and not assisted.can_parry(deg_to_rad(49)) and not assisted.can_parry(PI / 2),
		"Assist opens 320ms before active on either side, never on a perpendicular")
	var sw := assisted.classify_swipe(Vector2.ZERO, Vector2.LEFT * 28.0)
	t.expect(sw.valid and not assisted.classify_swipe(Vector2.ZERO, Vector2.UP * 30).valid
		and not assisted.classify_swipe(Vector2.ZERO, Vector2.LEFT * 27.9).valid,
		"Only a matching parry may use a 28px flick")
	var caught := assisted.submit_slash(sw.dir, sw.angle)
	t.expect(caught.get("parry", false) and not caught.clean and not assisted.parry_open()
		and not assisted.classify_swipe(Vector2.ZERO, Vector2.LEFT * 32).valid,
		"One early parry, no precision credit and no short follow-up attack")
	var expired := _battle([[move]])
	expired.step(1.191)
	expired.press_dodge(EBTypes.DodgeSide.RIGHT)
	expired.step(0.38)
	t.expect(expired.stats.dodges == 0 and expired.player_hp < 1200
		and not expired.submit_slash(EBTypes.Dir8.RIGHT, 0.0).get("parry", false), "Dodge and parry expire at impact")
	var held := _battle([[move]])
	held.step(1.0)
	held.press_dodge(EBTypes.DodgeSide.RIGHT)
	var extension := held.hold_dodge_extend(0.6)
	held.step(0.6)
	t.expect(is_equal_approx(extension, 0.2) and held.stats.dodges == 1 and held.dodge_timer == 0.0, "Held dodge caps at 580ms")

static func _test_interrupts(t: RefCounted, move: Dictionary, clash_move: Dictionary) -> void:
	var mixed := _battle([[move, move, move, move]])
	_tick(mixed, 1.4, 0.01)
	mixed.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	_tick(mixed, 1.81, 0.01) # Take the second hit, parry the third.
	mixed.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	t.expect(mixed.stats.parries == 2 and mixed.consecutive_parries == 1
		and mixed.phase == EBTypes.CombatPhase.ENEMY_RECOVERY, "An intervening hit breaks a parry streak")

	var guard := _battle([[move]], {"shield": 1, "spells": [{"id": EBTypes.SpellId.SHIELD, "level": 1}]})
	guard.set_block(true)
	_tick(guard, 1.65)
	var repair := guard.cast_spell(EBTypes.SpellId.SHIELD)
	t.expect(guard.stats.shield_broken and not guard.is_blocking and repair.get("shield_restored") == 1,
		"Broken guard drops immediately and a repair reports only restored durability")
	var caster := _battle([[move]], {"hp": 1197})
	_tick(caster, 1.5)
	caster.begin_magic_draw()
	var heal := caster.cast_spell(EBTypes.SpellId.HEAL)
	caster.step(0.3)
	t.expect(heal.get("healed") == 3 and caster.player_hp == 1200 and caster.stats.damage_taken == 0,
		"Heal reports actual HP and interrupts an unresolved strike")

	var clash := _battle([[clash_move]], {"hp": 1})
	_tick(clash, 1.30)
	clash.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	clash.step(EBCombatEngine.CLASH_DURATION)
	var late_heal := clash.cast_spell(EBTypes.SpellId.HEAL)
	clash.set_block(true)
	t.expect(clash.phase == EBTypes.CombatPhase.DEFEAT and clash.player_hp == 0 and clash.stats.damage_taken == 1
		and not clash.tap_clash() and not late_heal.cast and not clash.is_blocking, "Lethal clash loss cannot be healed or acted on")

	var stab := _battle([[clash_move]], {}, {"max_hp": 150})
	_tick(stab, 1.30)
	stab.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	for _i in EBCombatEngine.CLASH_TAPS_NEEDED:
		stab.tap_clash()
	stab.step(EBCombatEngine.BLADE_RELEASE)
	t.expect(stab.tap_stab() == 150 and stab.phase == EBTypes.CombatPhase.VICTORY
		and stab.stab_targets_left == 0 and stab.tap_stab() == 0 and stab.stats.stabs == 1
		and not stab.cast_spell(EBTypes.SpellId.FIRE).cast, "Lethal first stab cancels remaining targets and locks charged spells")

	var paused := _battle([[move]], {"attack": 2000, "super_charge": 100.0}, {"max_hp": 1200, "has_three_phases": true})
	_tick(paused, 0.95)
	paused.submit_slash(EBTypes.Dir8.UP, -PI / 2.0)
	for locked in [EBTypes.CombatPhase.GOD_KING_CHOICE, EBTypes.CombatPhase.PHASE_TRANSITION]:
		paused.set_block(true)
		t.expect(paused.phase == locked and not paused.is_blocking and not paused.press_dodge(EBTypes.DodgeSide.LEFT)
			and not paused.begin_magic_draw() and not paused.activate_super() and not paused.cast_spell(EBTypes.SpellId.FIRE).cast,
			"Modal phase %s cannot be bypassed with combat input" % locked)
		paused.choose_god_king_offer(false)

static func _test_parry_feedback(t: RefCounted) -> void:
	var move := EBEnemyCatalog.make_move(EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, 0.6, 0.24, 0.25,
		1.0, EBTypes.DodgeSide.RIGHT, {"clash_chance": 0.0, "stab_chance": 1.0})
	var rng_state := 0
	for hz in [30, 60, 120]:
		for sample: Array in [[0.15, 0.0, false], [0.086, 0.0, false], [0.085, 14.0, true],
				[0.05, 15.0, false], [0.01, 180.0, true], [0.01, 35.0, false]]:
			var e := _battle([[move]])
			var lead: float = sample[0]
			var angle := deg_to_rad(float(sample[1]))
			_tick(e, e.phase_timer + move.windup + move.active * EBCombatEngine.IMPACT_FRACTION - lead, 1.0 / hz)
			var res := e.submit_slash(EBTypes.angle_to_dir8(angle), angle)
			var cues := _events(e, "parry_success")
			t.expect(res.get("parry", false) and res.clean == sample[2] and cues.size() == 1 and cues[0].clean == sample[2],
				"Precision uses remaining travel and axial angle: %s at %d Hz" % [sample, hz])
			if not rng_state:
				rng_state = e._rng.state
			t.expect(e._rng.state == rng_state and e.stats.parries == 1 and e.phase_timer == 3.0
				and e.stab_targets_left == 1 and not e.stab_spot() and not e.stats.damage_taken,
				"No extra charge, RNG draw, damage or premature target for a tighter parry")

static func _test_openings(t: RefCounted, slash: Dictionary) -> void:
	var smash: Dictionary = EBEnemyCatalog.build_enemy("iron_golem").chains[1][0]
	var phases := EBTypes.CombatPhase
	var motion := EBEnemyCatalog.Motion
	for hz in [30, 60, 120]:
		var dt := 1.0 / float(hz)
		for chilled in [false, true]:
			var e := _battle([[smash, slash]])
			e._pending_chill = 1 if chilled else 0
			_tick(e, 0.85, dt)
			_tick(e, e.phase_timer - 0.36, dt)
			t.expect(e.phase == phases.ENEMY_WINDUP and not e.stab_spot() and e.tap_stab() == 0,
				"Never pre-empt the loaded hammer at %d Hz" % hz)
			_tick(e, e.phase_timer, dt)
			e.press_dodge(EBTypes.DodgeSide.RIGHT)
			_tick(e, e.current_move.active * EBCombatEngine.IMPACT_FRACTION, dt)
			t.expect(e.stats.dodges == 1 and e.phase == phases.ENEMY_ACTIVE and e.tap_stab() == 0,
				"The actual blow must clear the player before the mark")
			_tick(e, e.phase_timer + motion.RECOIL - 0.001, dt)
			t.expect(e.phase == phases.ENEMY_RECOVERY and e.tap_stab() == 0, "Finish the follow-through first")
			e.step(0.001)
			t.expect(e.stab_spot() == motion.Spot.KNEE and is_equal_approx(e.opening_ratio(), 1.0),
				"Mark opens at the recovery boundary plus recoil, including frost")
			t.expect(e.tap_stab() == 160 and e.tap_stab() == 0 and e.stats.stabs == 1
				and e.phase == phases.BREAK_WINDOW and e.break_kind == EBTypes.BreakKind.STAB,
				"One double-damage thrust and one stun at %d Hz" % hz)
			_tick(e, e.phase_timer + 0.55 + smash.windup, dt)
			e.press_dodge(EBTypes.DodgeSide.LEFT)
			_tick(e, smash.active + motion.RECOIL + 0.01, dt)
			t.expect(e.enemy_stage == 1 and e.tap_stab() == 160 and e.stats.stabs == 2,
				"A fresh qualifying evasion can earn another opening in the same stage")
			e.restart_battle()
			t.expect(e.stab_targets_left == 0 and e.tap_stab() == 0 and e.stats.stabs == 0, "Retry clears the opportunity")

		var charge := EBEnemyCatalog.make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.STEPBACK_CHARGE, 0.7)
		var missed := _battle([[charge, slash]])
		_tick(missed, 0.85 + charge.windup, dt)
		missed.press_dodge(EBTypes.DodgeSide.RIGHT)
		_tick(missed, charge.active + motion.RECOIL + motion.STAB_SPAN, dt)
		t.expect(missed.phase == phases.ENEMY_RECOVERY and missed.tap_stab() == 0
			and missed.break_kind == EBTypes.BreakKind.NONE, "Missing a charge prompt gives no free stun")
		_tick(missed, missed.phase_timer + 0.02, dt)
		t.expect(missed.phase == phases.ENEMY_WINDUP and missed.chain_index == 1 and not missed.stab_spot(),
			"The same chain continues after the missed opening")
		for block in [false, true]:
			var failed := _battle([[smash, slash]])
			failed.set_block(block)
			_tick(failed, 0.85 + smash.windup + smash.active + motion.RECOIL, dt)
			t.expect(not failed.stab_spot() and failed.tap_stab() == 0, "Neither an absorbed hit nor a guard is a whiff")

	var finisher := slash.duplicate()
	finisher.stab_chance = 1.0
	var parried := _battle([[slash, slash, finisher]])
	parried.step(0.85)
	for i in 3:
		parried.step(parried.phase_timer - 0.1)
		parried.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
		if i < 2:
			t.expect(parried.phase == phases.ENEMY_RECOVERY and not parried.stab_targets_left, "Two early parries do not skip the finisher")
			parried.step(parried.phase_timer)
	t.expect(parried.break_kind == EBTypes.BreakKind.PARRY and parried.tap_stab() == 0, "Parry break precedes its optional target")
	parried.step(EBCombatEngine.BLADE_RELEASE)
	t.expect(parried.stab_targets_left == 1 and parried.stab_spot() == motion.Spot.CHEST, "Single target after blade release")
	var cut := parried.submit_slash(EBTypes.Dir8.LEFT, PI)
	t.expect(cut.hit == EBTypes.HitQuality.FULL and parried.tap_stab() == 0 and parried.break_kind == EBTypes.BreakKind.PARRY,
		"Swiping instead takes the normal counter, never both rewards")

	for seconds in [0.85, 0.851, 2.05, 2.051]:
		var duel := _battle([[slash]])
		duel.phase = phases.CLASH_QTE
		duel.phase_timer = EBCombatEngine.CLASH_DURATION
		for i in EBCombatEngine.CLASH_TAPS_NEEDED:
			duel.step(seconds / EBCombatEngine.CLASH_TAPS_NEEDED)
			duel.tap_clash()
		var count := 2 if seconds <= 0.85 else (1 if seconds <= 2.05 else 0)
		t.expect(duel.break_kind == EBTypes.BreakKind.CLASH and duel.stab_targets_left == count
			and not duel.stab_spot(), "Winning a clash earns the break before any follow-up")
		duel.step(1.0)
		t.expect(duel.break_kind == EBTypes.BreakKind.CLASH and is_equal_approx(duel.phase_timer, 2.4)
			and duel.tap_stab() == 0, "Missing the circle neither spends nor lengthens an earned break")

	var threshold := _battle([[finisher]], {}, {"max_hp": 300})
	for i in 2:
		threshold.step(threshold.phase_timer + finisher.windup - 0.1)
		threshold.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
		threshold.step(EBCombatEngine.BLADE_RELEASE)
		if i == 0:
			t.expect(threshold.tap_stab() == 160 and threshold.phase == phases.PHASE_TRANSITION and not threshold.stab_spot(),
				"Threshold beats a new break")
			threshold.step(threshold.phase_timer)
		else:
			t.expect(threshold.tap_stab() == 140 and threshold.phase == phases.VICTORY
				and _events(threshold, "battle_victory").size() == 1, "Lethal stab settles once")

	for dodge_last in [true, false]:
		var mixed := _battle([[slash, slash]])
		mixed.step(0.85)
		for dodge in [not dodge_last, dodge_last]:
			mixed.step(slash.windup - 0.10)
			if dodge:
				mixed.press_dodge(EBTypes.DodgeSide.RIGHT)
			else:
				mixed.set_block(true)
			mixed.step(0.10 + slash.active + slash.recovery)
		var kind := EBTypes.BreakKind.DODGE if dodge_last else EBTypes.BreakKind.BLOCK
		t.expect(mixed.break_kind == kind and mixed.stats.blocks == 1 and mixed.stats.dodges == 1,
			"Clean mixed defense earns the final defense's break")
	var wounded := _battle([[slash, slash]])
	wounded.step(0.85 + slash.windup + slash.active + slash.recovery)
	wounded.set_block(true)
	wounded.step(slash.windup + slash.active + slash.recovery)
	t.expect(wounded.stats.damage_taken > 0 and wounded.phase == phases.NEUTRAL,
		"Taking the first hit and blocking only the last cannot earn a clean chain")

static func _evade_chain(count: int, first := "dodge") -> EBCombatEngine:
	var move := EBEnemyCatalog.make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.SLASH, 0.50, 0.20, 0.24)
	move.overreach = EBEnemyCatalog.Motion.Spot.RIBS
	var chain := []
	for i in count:
		var cut := move.duplicate()
		if i < count - 1:
			cut.overreach = 0
		chain.append(cut)
	var c := _battle([chain])
	c.step(c.phase_timer)
	for i in count:
		c.step(0.46)
		if i > 0 or first == "dodge":
			c.press_dodge(EBTypes.DodgeSide.LEFT)
			c.release_dodge()
		elif first == "block":
			c.set_block(true)
		c.step(0.24)
		if c.phase == EBTypes.CombatPhase.ENEMY_RECOVERY:
			c.step(c.phase_timer)
	return c

static func _test_rush(t: RefCounted) -> void:
	var phase := EBTypes.CombatPhase
	var kind := EBTypes.BreakKind
	var single := _evade_chain(1)
	t.expect(single.focus_rate() == 1.0 and single.counter_seconds() == 2.0 and single.break_kind == kind.DODGE,
		"A single dodge still has an ordinary opening")
	var mixed := _evade_chain(3, "block")
	t.expect(mixed.rush_dodges == 2 and is_equal_approx(mixed.counter_seconds(), 2.52),
		"The clean consecutive suffix counts, not every defense")
	var wounded := _evade_chain(4, "wound")
	t.expect(wounded.stats.dodges == 3 and not wounded.rush_dodges and wounded.phase == phase.NEUTRAL,
		"Three later evades cannot conceal an earlier direct hit in this chain")
	for count in [2, 3, 4, 5]:
		var total: float = {2: 2.52, 3: 2.76, 4: 2.88, 5: 2.88}[count]
		for dt in [1.0 / 120, 1.0 / 30, 0.37, 4.0]:
			var c := _evade_chain(count)
			var start := c.battle_time
			t.expect(c.rush_dodges == count and c.stats.dodge_rushes == 1 and c.focus_rate() == 0.25
				and is_equal_approx(c.counter_seconds(), total) and _events(c, "enemy_broken").size() == 1,
				"Open only at the end of %d clean dodges" % count)
			_tick(c, 0.16, dt)
			t.expect(is_equal_approx(c.phase_timer, 1.96) and c.stab_spot() == EBEnemyCatalog.Motion.Spot.RIBS,
				"Optional target is live as the missed edge slows down")
			var cut := c.submit_slash(EBTypes.Dir8.RIGHT, 0.0, EBTypes.HitZone.LEFT_LEG)
			t.expect(cut.damage == 80 and c.tap_stab() == 0 and _events(c, "player_strike")[0].zone == EBTypes.HitZone.LEFT_LEG,
				"A slash takes the whole normal hit, not a hidden weak-point multiplier")
			_tick(c, total - 0.16 + 0.11, dt)
			t.expect(c.phase == phase.NEUTRAL and is_equal_approx(c.phase_timer, 0.44)
				and is_equal_approx(c.battle_time - start, 2.11) and c.focus_rate() == 1.0 and not c.rush_dodges,
				"Carry unused wall time through both speed changes, dt=%s" % dt)
	var stab := _evade_chain(3)
	stab.step(0.17)
	var earned := stab.counter_seconds()
	t.expect(stab.tap_stab() == 160 and stab.break_kind == kind.STAB and stab.focus_rate() == 1.0
		and is_equal_approx(stab.phase_timer, earned + EBCombatEngine.STAB_BREAK_BONUS),
		"Choosing a tap cashes out the remaining slow time once")
	var threshold := _evade_chain(3)
	threshold.enemy_hp = floori(threshold.enemy_max_hp * 2.0 / 3.0) + 1
	threshold._schedule_dot(threshold.active_dots, EBTypes.Element.POISON, 2, 1, 0.10)
	threshold.step(0.45)
	t.expect(threshold.phase == phase.PHASE_TRANSITION and is_equal_approx(threshold.phase_timer, 1.40)
		and threshold.focus_rate() == 1.0 and not threshold.stab_spot(),
		"A tick crosses the threshold after 0.40s; only the last 0.05s go to the insert")
	var cancel := _evade_chain(3)
	cancel.super_charge = 100.0
	t.expect(cancel.activate_super() and cancel.focus_rate() == 1.0 and cancel.phase_timer == 4.8,
		"A super owns a new window without inheriting the time dilation")
	cancel.restart_battle()
	t.expect(not cancel.rush_dodges and not cancel.stats.dodge_rushes and cancel.focus_rate() == 1.0,
		"Restart clears the rush and the chain")

static func _test_damage_order(t: RefCounted) -> void:
	# The fifth tick is lethal at 5/3s. Schedule a lethal strike either side of it or exactly on it.
	for offset in [-0.01, 0.0, 0.01]:
		# After the first tick: 0.55 neutral, stage-three windup (x0.85), then 0.11 to impact.
		var move := EBEnemyCatalog.make_move(EBTypes.Dir8.DOWN, EBTypes.AttackKind.SLASH,
			(4.0 / 3.0 - 0.55 - 0.11 + offset) / 0.85, 0.20)
		var duel := _battle([[move]], {"hp": 1, "magic": 10, "spells": [{"id": EBTypes.SpellId.SHOCK, "level": 1}]}, {"max_hp": 125})
		duel.cast_spell(EBTypes.SpellId.SHOCK)
		duel.fast_forward_cutscene(0.5)
		duel.step(EBCombatEngine.DOT_INTERVAL)
		duel.fast_forward_cutscene(0.5)
		duel.step(2.0)
		var won: bool = offset >= 0.0 # Sustained damage resolves first on an exact tie.
		t.expect(duel.phase == (EBTypes.CombatPhase.VICTORY if won else EBTypes.CombatPhase.DEFEAT)
			and is_equal_approx(duel.battle_time, 5.0 / 3.0 + minf(0.0, offset)) and duel.active_dots.is_empty()
			and _events(duel, "battle_victory").size() + _events(duel, "battle_defeat").size() == 1,
			"First lethal event stops simulation, strike offset=%s" % offset)

	var both := _battle([], {"attack": 1, "element": EBTypes.Element.SHOCK, "element_power": 300,
		"super_charge": 100.0, "magic": 1, "spells": [{"id": EBTypes.SpellId.POISON, "level": 1}]},
		{"max_hp": 34, "has_three_phases": true})
	both.activate_super()
	both.submit_slash(EBTypes.Dir8.LEFT, PI)
	both.cast_spell(EBTypes.SpellId.POISON)
	both.step(1.0)
	t.expect(both.phase == EBTypes.CombatPhase.VICTORY and _events(both, "god_king_offer").is_empty()
		and both.stats.damage_dealt == 34, "Simultaneous ticks resolve death before stage prompts")

	var stages := _battle([], {"attack": 999, "element": EBTypes.Element.NONE, "magic": 1, "super_charge": 100.0},
		{"max_hp": 3000, "resistances": [EBTypes.Element.FIRE]})
	stages.activate_super()
	stages.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	t.expect(stages.enemy_stage == 1, "2001/3000 HP is still above two thirds")
	stages.submit_slash(EBTypes.Dir8.LEFT, PI)
	stages.step(1.45)
	stages.cast_spell(EBTypes.SpellId.FIRE)
	t.expect(stages.enemy_hp == 1001 and stages.enemy_stage == 2 and stages.break_kind == EBTypes.BreakKind.NONE,
		"1001/3000 HP is still above one third and transition cancelled the old break")

static func _test_rewards(t: RefCounted, move: Dictionary) -> void:
	var eng := _battle([[move]], {"shield": 2, "super_charge": 100.0, "magic": 100}, {"max_hp": 1200})
	eng.set_block(true)
	_tick(eng, 1.65)
	eng.activate_super()
	for dir in [EBTypes.Dir8.RIGHT, EBTypes.Dir8.LEFT, EBTypes.Dir8.RIGHT]:
		eng.submit_slash(dir, EBTypes.dir_to_angle(dir))
	var kill := eng.cast_spell(EBTypes.SpellId.FIRE)
	var victories := _events(eng, "battle_victory")
	eng.step(60.0)
	t.expect(kill.get("damage") == 880 and eng.stats.damage_dealt == 1200 and eng.stats.combos == 1,
		"No overkill in spell feedback or damage totals")
	var rewards := eng.compute_battle_rewards()
	t.expect(victories.size() == 1 and victories[0].rewards == rewards and rewards.no_damage
		and rewards.shield_bonus_xp == 60 and rewards.speed_bonus_xp == 180 and rewards.magic_bonus_xp == 80
		and rewards.combo_bonus_xp == 120 and rewards.bonus_xp_total == 440, "Victory snapshot includes final spell, shield, speed and combo bonuses")
	var clock := _battle([])
	_tick(clock, 45.0, 0.1)
	t.expect(clock.compute_battle_rewards().speed_bonus_xp == 180, "45s speed bonus is inclusive")
	_tick(clock, 30.0, 0.1)
	t.expect(clock.compute_battle_rewards().speed_bonus_xp == 100, "75s speed bonus is inclusive")
	clock.step(0.0001)
	t.expect(clock.compute_battle_rewards().speed_bonus_xp == 30, "After 75s the slowest bonus applies")

static func run(t: RefCounted) -> void:
	# 1. Blocked (0%) in neutral, Scratch (20% physical only, no elemental) during windup
	var slash_move: Dictionary = EBEnemyCatalog.make_move(
		EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, 0.60, 0.22, 0.24, 1.0,
		EBTypes.DodgeSide.RIGHT, {"clash_chance": 0.0, "stab_chance": 0.0}
	)
	var eng := EBCombatEngine.new(42)
	eng.start_battle(_base_player(), _dummy_enemy([[slash_move]]))

	var blk: Dictionary = eng.submit_slash(EBTypes.Dir8.LEFT, PI)
	t.expect(int(blk["hit"]) == EBTypes.HitQuality.BLOCKED and int(blk["damage"]) == 0, "Neutral slash is Blocked (0%)")

	_tick(eng, 0.95) # enters ENEMY_WINDUP
	t.expect(eng.phase == EBTypes.CombatPhase.ENEMY_WINDUP, "Enemy entered windup")
	var scr: Dictionary = eng.submit_slash(EBTypes.Dir8.UP, -PI * 0.5)
	t.expect(int(scr["hit"]) == EBTypes.HitQuality.SCRATCH and int(scr["damage"]) == 10, "Scratch hit = 20% of 50 physical = 10, zero elemental")

	# 2. Coaxial bidirectional Parry -> Parry Break (3.0s) -> Ultra Hit (300%)
	_tick(eng, 0.50) # late windup / active
	var par: Dictionary = eng.submit_slash(EBTypes.Dir8.LEFT, PI) # opposite coaxial against RIGHT!
	t.expect(bool(par.get("parry", false)) and eng.phase == EBTypes.CombatPhase.BREAK_WINDOW, "Bidirectional parry triggers Parry Break")
	t.expect(eng.break_kind == EBTypes.BreakKind.PARRY and is_equal_approx(eng.phase_timer, 3.0), "Parry Break lasts 3.0s")

	eng.submit_slash(EBTypes.Dir8.LEFT, PI)
	eng.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	eng.submit_slash(EBTypes.Dir8.UP, -PI * 0.5)
	eng.submit_slash(EBTypes.Dir8.DOWN, PI * 0.5)
	var ultra: Dictionary = eng.submit_slash(EBTypes.Dir8.LEFT, PI)
	t.expect(int(ultra["combo"]) == EBTypes.ComboKind.ULTRA and int(ultra["damage"]) == 240, "Ultra Hit 300% of (50+30) = 240")

	# 3. A premature slash misses. Sweeps can be deflected or evaded;
	# overhead drops, charges and fists do not share the sweep window.
	var smash: Dictionary = EBEnemyCatalog.make_move(
		EBTypes.Dir8.RIGHT, EBTypes.AttackKind.TITAN_SMASH, 0.65, 0.24, 0.30, 1.4, EBTypes.DodgeSide.RIGHT
	)
	var eng_t := EBCombatEngine.new(7)
	eng_t.start_battle(_base_player(), _dummy_enemy([[smash]]))
	_tick(eng_t, 0.95) # enters ENEMY_WINDUP (~0.55s left)
	var miss: Dictionary = eng_t.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	t.expect(int(miss["hit"]) == EBTypes.HitQuality.MISSED, "Too early to parry the sweep")
	var turns := _battle([[smash]])
	turns.step(1.23)
	t.expect(turns.submit_slash(EBTypes.Dir8.LEFT, PI).get("parry", false)
		and turns.break_kind == EBTypes.BreakKind.PARRY, "Return swipe turns a giant sweep")
	for m: Dictionary in EBEnemyCatalog.build_enemy("iron_golem").chains[1]:
		t.expect(m.parryable == (m.dir == EBTypes.Dir8.RIGHT), "Giant opener and fist cannot be parried: %d" % m.kind)
	_tick(eng_t, 0.45) # ~0.10s before active
	eng_t.press_dodge(EBTypes.DodgeSide.RIGHT)
	_tick(eng_t, 0.35) # impact resolved as dodge during 0.38s dodge window
	_tick(eng_t, 0.40) # recovery finishes -> Dodge Break!
	t.expect(eng_t.phase == EBTypes.CombatPhase.BREAK_WINDOW and eng_t.break_kind == EBTypes.BreakKind.DODGE, "Dodging giant titan right smash gives Dodge Break")

	# 4. Shield block + elemental bleed without resistance + red Bash breaks shield
	var fire_slash: Dictionary = EBEnemyCatalog.make_move(
		EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, 0.50, 0.20, 0.20, 1.0,
		EBTypes.DodgeSide.RIGHT, {"element": EBTypes.Element.FIRE}
	)
	var red_bash: Dictionary = EBEnemyCatalog.make_move(
		EBTypes.Dir8.DOWN, EBTypes.AttackKind.BASH, 0.50, 0.20, 0.20, 1.2, EBTypes.DodgeSide.EITHER
	)
	var eng_s := EBCombatEngine.new(3)
	eng_s.start_battle(_base_player({"shield": 10}), _dummy_enemy([[fire_slash, red_bash]]))
	eng_s.set_block(true)
	_tick(eng_s, 1.55) # neutral 0.85 + fire_slash windup 0.50 + impact 0.12 = 1.47s
	t.expect(eng_s.player_shield_hp < 10 and eng_s.player_hp < 1200, "Block consumes shield & unresisted fire bleeds HP")
	var hp_before_bash: int = eng_s.player_hp
	_tick(eng_s, 0.95) # recovery 0.20 + red_bash windup 0.50 + impact 0.12 -> pierces guard!
	t.expect(eng_s.player_hp < hp_before_bash - 30, "Unblockable bash pierces guard")

	# 5. Clash -> break -> optional follow-up -> 2x damage
	var clash_move: Dictionary = EBEnemyCatalog.make_move(
		EBTypes.Dir8.RIGHT, EBTypes.AttackKind.SLASH, 0.50, 0.22, 0.20, 1.0,
		EBTypes.DodgeSide.RIGHT, {"clash_chance": 1.0, "stab_chance": 0.0}
	)
	var eng_c := EBCombatEngine.new(9)
	eng_c.start_battle(_base_player(), _dummy_enemy([[clash_move]]))
	_tick(eng_c, 1.30) # neutral 0.85 + 0.45 windup -> inside late parry window
	eng_c.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	t.expect(eng_c.phase == EBTypes.CombatPhase.CLASH_QTE, "Clash QTE triggered on parry")
	for _i in range(EBCombatEngine.CLASH_TAPS_NEEDED):
		eng_c.tap_clash()
	t.expect(eng_c.phase == EBTypes.CombatPhase.BREAK_WINDOW and eng_c.tap_stab() == 0, "Winning clash first pushes the opponent away")
	eng_c.step(EBCombatEngine.BLADE_RELEASE)
	var stab_dmg: int = eng_c.tap_stab()
	t.expect(stab_dmg == 160, "Stab deals 2x (50+30)=160")
	t.expect(eng_c.tap_stab() == 0 and eng_c.stab_targets_left == 1, "No double tap in one frame")
	eng_c.step(EBCombatEngine.CHAIN_STAB_DELAY)
	t.expect(eng_c.tap_stab() == 160 and eng_c.stats.stabs == 2 and eng_c.tap_stab() == 0, "A second target is a new timed contact")

	# 6. Super interrupt + Real-time Magic (hit interrupts draw, cast interrupts enemy, Shock 10-tick DoT)
	var eng_m := EBCombatEngine.new(11)
	eng_m.start_battle(_base_player({"hp": 700, "super_charge": 100.0, "magic_charge": 100.0}), _dummy_enemy([[slash_move]], {"max_hp": 10000}))
	_tick(eng_m, 0.95) # windup
	t.expect(eng_m.activate_super() and eng_m.phase == EBTypes.CombatPhase.BREAK_WINDOW and eng_m.break_kind == EBTypes.BreakKind.SUPER, "Super interrupts and stuns 4.8s")

	eng_m.begin_magic_draw()
	var shock_res: Dictionary = eng_m.cast_spell(EBTypes.SpellId.SHOCK)
	t.expect(bool(shock_res["cast"]) and eng_m.active_dots.size() == 1, "Shock spawns 10-tick sustained DoT")
	var hp_after_cast: int = eng_m.enemy_hp
	_tick(eng_m, 3.6) # all 10 ticks finish
	t.expect(eng_m.enemy_hp < hp_after_cast and eng_m.active_dots.is_empty(), "Shock DoT ticks 10 times and expires cleanly")

	# Verify taking a hit while drawing magic interrupts casting (IB1 real-time tension!)
	var eng_int := EBCombatEngine.new(13)
	eng_int.start_battle(_base_player({"magic_charge": 100.0}), _dummy_enemy([[slash_move]]))
	_tick(eng_int, 1.0)
	t.expect(eng_int.begin_magic_draw() and eng_int.magic_drawing, "Begin real-time magic drawing")
	_tick(eng_int, 0.7)
	t.expect(eng_int.magic_drawing and eng_int.stats.damage_taken == 0, "At 80% speed the edge is still 11 ms short")
	_tick(eng_int, 0.014)
	t.expect(not eng_int.magic_drawing and eng_int.stats.damage_taken > 0 and eng_int.enemy_rate() == 1.0,
		"Taking damage interrupts active magic drawing and restores enemy tempo")

	# 7. God King 3-phase offer (66%) -> Refuse -> outer arena shift (33%) -> Victory
	var gk: Dictionary = EBEnemyCatalog.build_enemy("the_god_king", 2, 1, 20)
	t.expect(int(gk["level"]) == 100 and gk["resistances"].has(EBTypes.Element.SPECTRUM), "God King Lv 100 after 1 kill & Spectrum on BL2")
	var eng_gk := EBCombatEngine.new(1)
	eng_gk.start_battle(_base_player({"attack": 4000, "element": EBTypes.Element.NONE, "super_charge": 100.0}), gk)
	eng_gk.activate_super()
	for _i in range(4):
		if eng_gk.phase == EBTypes.CombatPhase.GOD_KING_CHOICE:
			break
		eng_gk.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	t.expect(eng_gk.phase == EBTypes.CombatPhase.GOD_KING_CHOICE, "God King triggers Kneel/Fight offer at <=66% HP")
	eng_gk.choose_god_king_offer(false)
	t.expect(eng_gk.phase == EBTypes.CombatPhase.PHASE_TRANSITION, "Refusing resumes battle via phase transition")
	eng_gk.step(1.0)
	t.expect(eng_gk.super_spent() and eng_gk.super_charge == 0.0 and not eng_gk.activate_super(),
		"The king's offer cannot refund a spent super")
	eng_gk._enter_break(EBTypes.BreakKind.PARRY)
	for _i in range(6):
		if eng_gk.god_king_arena_shifted:
			break
		eng_gk.submit_slash(EBTypes.Dir8.LEFT, PI)
	t.expect(eng_gk.god_king_arena_shifted, "God King knocks player to outer arena at <=33% HP")

	# 8. Zero Mech -> seamless zero-heal Archarin follow-up + Restart Battle
	var zm: Dictionary = EBEnemyCatalog.build_enemy("zero_mech", 3, 2, 35, RandomNumberGenerator.new())
	var eng_z := EBCombatEngine.new(2)
	eng_z.start_battle(_base_player({"max_hp": 2000, "hp": 1400}), zm)
	eng_z.player_hp = 900
	var arch: Dictionary = EBEnemyCatalog.build_enemy("archarin", 3, 2, 35)
	t.expect(int(arch["level"]) == 35, "Archarin mirrors player level")
	eng_z.transition_follow_up_enemy(arch)
	t.expect(eng_z.player_hp == 900 and String(eng_z.enemy["id"]) == "archarin", "Zero Mech -> Archarin preserves exact player HP with zero healing break")
	eng_z.restart_battle()
	t.expect(eng_z.player_hp == 1400 and String(eng_z.enemy["id"]) == "zero_mech", "Restart Battle restores exact pre-battle snapshot")

	# 9. Regular & Giant enemies trigger 2/3 HP and 1/3 HP mid-battle cutscenes + >> fast-forward
	var eng_p := EBCombatEngine.new(5)
	eng_p.start_battle(_base_player({"attack": 400, "element": EBTypes.Element.NONE, "super_charge": 100.0}), _dummy_enemy([[slash_move]], {"max_hp": 1200, "archetype": EBTypes.EnemyArchetype.GIANT_TITAN}))
	eng_p.activate_super()
	eng_p.submit_slash(EBTypes.Dir8.RIGHT, 0.0) # 1200 -> 800 (66.67%) -> triggers Stage 2 roar cutscene!
	t.expect(eng_p.phase == EBTypes.CombatPhase.PHASE_TRANSITION and eng_p.enemy_stage == 2 and eng_p.active_cutscene_style == "roar", "Giant enemy triggers 2/3 HP roar cutscene")
	eng_p.fast_forward_cutscene(0.5)
	eng_p.step(0.02)
	t.expect(eng_p.phase == EBTypes.CombatPhase.NEUTRAL, ">> fast-forward advances mid-battle cutscene cleanly")
	t.expect(eng_p.super_spent() and eng_p.super_charge == 0.0, "A threshold cut earns no second super")
	eng_p._enter_break(EBTypes.BreakKind.PARRY)
	eng_p.submit_slash(EBTypes.Dir8.LEFT, PI) # 800 -> 400 (33.33%) -> triggers Stage 3 fury_roar cutscene!
	t.expect(eng_p.phase == EBTypes.CombatPhase.PHASE_TRANSITION and eng_p.enemy_stage == 3 and eng_p.active_cutscene_style == "fury_roar", "Giant enemy triggers 1/3 HP fury_roar cutscene")

	_test_timing(t, slash_move)
	_test_parry_feedback(t)
	_test_interrupts(t, slash_move, clash_move)
	_test_openings(t, slash_move)
	_test_rush(t)
	_test_damage_order(t)
	_test_rewards(t, slash_move)
	_test_spell_scaling(t)
	_test_spell_effects(t, slash_move)
	print("PASS: TestCombatEngine (combat, frame timing, interrupts, damage ordering and rewards)")
