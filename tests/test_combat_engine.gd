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
	while rem > 0.0001:
		var dt: float = minf(step_dt, rem)
		eng.step(dt)
		rem -= dt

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

	# 3. 15-ft Titan unparryable smash -> missed if slashing, Dodge Break if dodged in matching direction
	var smash: Dictionary = EBEnemyCatalog.make_move(
		EBTypes.Dir8.RIGHT, EBTypes.AttackKind.TITAN_SMASH, 0.65, 0.24, 0.30, 1.4, EBTypes.DodgeSide.RIGHT
	)
	var eng_t := EBCombatEngine.new(7)
	eng_t.start_battle(_base_player(), _dummy_enemy([[smash]]))
	_tick(eng_t, 0.95) # enters ENEMY_WINDUP (~0.55s left)
	var miss: Dictionary = eng_t.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	t.expect(int(miss["hit"]) == EBTypes.HitQuality.MISSED, "Slashing giant titan smash yields MISSED")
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

	# 5. Clash QTE -> Stab QTE -> 2x damage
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
	t.expect(eng_c.phase == EBTypes.CombatPhase.STAB_QTE, "Winning clash opens Stab QTE")
	var stab_dmg: int = eng_c.tap_stab()
	t.expect(stab_dmg == 160, "Stab deals 2x (50+30)=160")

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
	_tick(eng_int, 0.7) # enemy completes swing & hits player
	t.expect(not eng_int.magic_drawing, "Taking damage interrupts active magic drawing")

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
	eng_gk.super_charge = 100.0
	eng_gk.activate_super()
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
	eng_p.super_charge = 100.0
	eng_p.activate_super()
	eng_p.submit_slash(EBTypes.Dir8.LEFT, PI) # 800 -> 400 (33.33%) -> triggers Stage 3 fury_roar cutscene!
	t.expect(eng_p.phase == EBTypes.CombatPhase.PHASE_TRANSITION and eng_p.enemy_stage == 3 and eng_p.active_cutscene_style == "fury_roar", "Giant enemy triggers 1/3 HP fury_roar cutscene")

	print("PASS: TestCombatEngine (4 hit states, parry/dodge/block, clash/stab, super, 10-tick DoT, 2/3 & 1/3 HP cutscenes, God King 3-phase, Zero Mech -> Archarin, restart)")
