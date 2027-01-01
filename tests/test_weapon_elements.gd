extends SceneTree

## godot --headless --path . --script res://tests/test_weapon_elements.gd
## In-memory loadouts and public combat inputs only. No scene, slot or save manager.
const E := EBTypes.Element
const D := EBTypes.Dir8
const K := EBTypes.AttackKind
const P := EBTypes.CombatPhase
const S := EBTypes.SpellId
const SIDE := EBTypes.DodgeSide
const DELAYED := [E.SHOCK, E.POISON, E.LIGHT]
const OPPOSITE := {E.FIRE: E.ICE, E.ICE: E.FIRE, E.SHOCK: E.POISON,
	E.POISON: E.SHOCK, E.LIGHT: E.DARK, E.DARK: E.LIGHT}
const WARD := {E.FIRE: "shd_ember_ward", E.ICE: "shd_frost_ward", E.SHOCK: "shd_odin_guard",
	E.POISON: "shd_dorn", E.LIGHT: "shd_dawn_guard", E.DARK: "shd_night_ward", E.DRAIN: "shd_blood_barrier"}
const SPELL := {E.FIRE: S.FIRE, E.ICE: S.ICE, E.SHOCK: S.SHOCK,
	E.POISON: S.POISON, E.LIGHT: S.LIGHT, E.DARK: S.DARK}

var checks := 0
var failed := 0
var hz := 60

func _initialize() -> void:
	_catalog()
	_field_openings()
	for rate in [30, 60, 120]:
		hz = rate
		_incoming()
		_defenses()
		_drain()
		_blades_and_spells()
		_schedules()
		_transitions()
		_lethal_ticks()
	var code := 1 if failed else 0
	print("双向武器元素：%d 项检查，%d 失败，退出码 %d" % [checks, failed, code])
	quit(code)

func _eq(actual: Variant, expected: Variant, label: String) -> void:
	checks += 1
	if actual != expected:
		failed += 1
		push_error("%d Hz %s：期望 %s，实得 %s" % [hz, label, expected, actual])

func _rows(c: EBCombatEngine, kind: String, keys: Array) -> Array:
	var rows := []
	for event in c.events:
		if event.type == kind:
			var row := []
			for key in keys:
				row.append(event.get(key))
			rows.append(row)
	return rows

func _advance(c: EBCombatEngine, seconds: float) -> void:
	while seconds > 1e-10:
		var dt := minf(seconds, 1.0 / hz)
		c.step(dt)
		seconds -= dt

func _battle(player: Dictionary, enemy: Dictionary = {}) -> EBCombatEngine:
	var c := EBCombatEngine.new(204)
	c.start_battle({"max_hp": 1000, "attack": 40, "shield": 25, "super_charge": 100.0}.merged(player, true),
		{"id": "target", "max_hp": 2000, "attack": 80}.merged(enemy, true))
	return c

# First impact at 0.85 + 0.54 + 0.2 × 55% = 1.50 s. Long recovery isolates all ten ticks.
func _move(el: int) -> Dictionary:
	return EBEnemyCatalog.make_move(D.RIGHT, K.SLASH, 0.54, 0.2, 4.0, 1.25, SIDE.RIGHT,
		{"element": el, "clash_chance": 0.0, "stab_chance": 0.0})

func _counter(c: EBCombatEngine) -> Dictionary:
	c.activate_super()
	return c.submit_slash(D.RIGHT, 0.0)

func _histogram(label: String, values: Array, count: int, expected: Array) -> void:
	var bins := []
	for el in [E.NONE, E.FIRE, E.ICE, E.SHOCK, E.POISON, E.LIGHT, E.DARK, E.DRAIN]:
		bins.append(values.count(el))
	_eq([values.size(), bins], [count, expected], label)
	print("%s %d（物理/火/冰/雷/毒/光/暗/吸血）%s" % [label, values.size(), bins])

func _catalog() -> void:
	var p := EBProgression.new()
	p.current_hp = 500
	var weapons := []
	for item in EBItemCatalog.items_by_slot(EBTypes.EquipSlot.WEAPON):
		# Grant even the locked weapons in this fixture; still equip through the real slot.
		if not p.owned_items.has(item.id):
			p.owned_items.append(item.id)
		var equipped := p.equip_item(item.id)
		var stats := p.get_effective_stats()
		_eq([equipped, stats.attack, stats.element, stats.element_power, item.element_power > 0],
			[true, 10 + item.attack, item.element, item.element_power, item.element != E.NONE], item.id)
		weapons.append(stats.element)
		_blade(stats, {}, item.element_power, false, false, item.id)
	_histogram("实装武器", weapons, 54, [17, 8, 4, 5, 5, 6, 6, 3])

	var rng := RandomNumberGenerator.new()
	rng.seed = 204
	var profiles := {}
	var moves := []
	for id in EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids():
		var foe := EBEnemyCatalog.build_enemy(id, 1, 0, 1, rng)
		_eq(foe.id, id, "档案不回退")
		profiles[id] = foe.element
		for chain: Array in foe.chains:
			if chain.size() > 1:
				var charge: Dictionary = EBEnemyCatalog.stage_chain(chain, 3, true)[0]
				_eq([charge.kind, charge.get("element")], [K.STEPBACK_CHARGE, E.NONE], id + " 追加后撤")
			for m: Dictionary in chain:
				# Natural weapon charges carry affinity. Kicks and bashes never inherit it.
				var el: int = E.NONE if m.kind in [K.KICK, K.BASH] else foe.element
				moves.append(m.get("element"))
				var tag := "%s %s ×%s" % [id, K.find_key(m.kind), m.damage_mult]
				var c := _battle({"max_hp": 20000, "shield": 19}, foe.merged({"chains": [[m]]}, true))
				c.step(0.85 + m.windup + m.active * 0.55)
				_eq([m.get("element"), _rows(c, "enemy_windup", ["element"])], [el, [[el]]], tag + " 来源")
				# Catalog multipliers are exact hundredths. Round only at the final division.
				var base100: int = foe.attack * roundi(100.0 * m.damage_mult)
				var bonus: int = foe.weapon_profile.bonus_pct if m.kind in [K.SLASH, K.THRUST, K.TITAN_SMASH] else 0
				var phys := roundi(base100 * (100 + bonus) / 12280.0)
				var extra := 0 if el == E.NONE else roundi(base100 * 35.0 / 10000.0)
				var initial := 20000 - c.player_hp
				c.activate_super()
				c.step(3.4)
				_eq([initial, c.stats.elemental_taken, c.stats.damage_taken, c.player_hp],
					[phys + (0 if el in DELAYED else extra), extra, phys + extra, 20000 - phys - extra], tag)
	# Six new elemental watches and one physical giant. Their seven
	# unarmed contacts stay physical irrespective of the held weapon.
	_histogram("敌人档案", profiles.values(), 42, [9, 5, 3, 6, 3, 5, 7, 4])
	_histogram("基础招式", moves, 255, [92, 25, 14, 31, 15, 24, 33, 21])

# Distinct elemental openings in test_field_run (seed 204), not a second map replay.
# Profile, chain, shield, fitted weapon after mitigation, direct affix, guard bleed.
func _field_openings() -> void:
	for row in [["assassin", 1, 19, 36, 0, 13], ["inferno_paladin", 0, 19, 74, 32, 35],
			["inferno_paladin", 1, 19, 74, 32, 38], ["inferno_paladin", 1, 20, 73, 32, 38],
			["iron_golem", 1, 19, 100, 39, 45], ["skeleton_knight", 1, 19, 44, 19, 23],
			["iron_warden", 0, 19, 116, 0, 48], ["iron_warden", 1, 19, 117, 46, 56],
			["iron_warden", 1, 20, 116, 46, 56], ["the_dark_knight", 0, 19, 124, 51, 57],
			["the_dark_knight", 1, 19, 124, 51, 62], ["the_dark_knight", 1, 20, 123, 51, 62],
			["the_dark_knight", 0, 20, 123, 51, 57]]:
		var foe := EBEnemyCatalog.build_enemy(row[0])
		var chain: Array = foe.chains[row[1]]
		foe.chains = [chain]
		var c := _battle({"shield": row[2]}, foe)
		c.step(0.85)
		for i in chain.size():
			var m: Dictionary = chain[i]
			c.step(m.windup)
			if i > 0:
				if m.blockable:
					c.set_block(true)
				else:
					c.press_dodge(SIDE.LEFT)
			c.step(m.active + m.recovery)
			if i > 0 and m.blockable:
				break
		c.activate_super()
		c.step(3.4)
		var split := [0, 0, 0]
		for hit in _rows(c, "player_damaged", ["reason", "physical", "element_damage"]):
			split[0] += hit[1]
			split[1 if hit[0] == "direct_hit" else 2] += hit[2]
		var tag := "%s #%d 盾%d" % [row[0], row[1], row[2]]
		var loss: int = row[3] + row[4] + row[5]
		_eq([split, c.stats.blocks, c.stats.damage_taken, c.player_hp], [row.slice(3), 1, loss, 1000 - loss], tag)
		print("%s 物理/直击附伤/穿盾 %s，失血 %d" % [tag, split, 1000 - c.player_hp])

func _incoming() -> void:
	var p := EBProgression.new()
	for el in WARD:
		for shield in ["shd_wooden", WARD[el], "shd_helio_shield"]:
			var loadout := p.preview_stats(shield)
			var resisted: bool = shield == WARD[el] or (shield == "shd_helio_shield" and el != E.DRAIN)
			# 80 × 1.25 = 100; passive mitigation applies only to the physical part.
			var bonus := 0 if resisted else 35
			var now := 0 if el in DELAYED else bonus
			for guard in [false, true]:
				var tag := "%s %s 举盾=%s" % [E.find_key(el), shield, guard]
				var c := _battle(loadout, {"element": E.NONE, "chains": [[_move(el)]]})
				var phys := 0 if guard else roundi(100000.0 / (1000 + 12 * loadout.shield))
				c.set_block(guard)
				_advance(c, 1.5)
				_eq(_rows(c, "enemy_element", ["element", "blocked", "resisted", "prevented", "physical", "instant", "sustained"]),
					[[el, guard, resisted, 35 - bonus, phys, now, bonus - now]], tag)
				var reason := "elemental_bleed" if guard else "direct_hit"
				_eq(_rows(c, "player_damaged", ["reason", "physical", "element_damage", "hp"]),
					[[reason, phys, now, loadout.hp - phys - now]] if phys + now else [], tag + " 碰撞")
				_advance(c, 3.4)
				_eq([c.player_hp, c.player_shield_hp, c.stats.blocks, c.stats.damage_taken, c.stats.elemental_taken,
						c.stats.elemental_blocked, c.incoming_dots.size()],
					[loadout.hp - phys - bonus, loadout.shield - int(guard), int(guard), phys + bonus, bonus, 35 - bonus, 0], tag)

func _defenses() -> void:
	var first := _move(E.FIRE)
	first.recovery = 0.26
	var c := _battle({"shield": 1}, {"chains": [[first, _move(E.FIRE)]]})
	c.set_block(true)
	_advance(c, 1.5)
	_eq([c.player_hp, c.player_shield_hp, c.stats.shield_broken, c.is_blocking], [965, 0, true, false], "末格挡物理")
	c.set_block(true)
	_advance(c, 1.0)
	_eq([c.player_hp, c.stats.blocks, c.stats.elemental_taken], [831, 1, 70], "破盾下一刀 99 + 35")

	var kick: Dictionary = EBEnemyCatalog.build_enemy("assassin").chains[0][2]
	c = _battle({"shield": 19}, {"attack": 40, "element": E.POISON, "chains": [[kick]]})
	c.set_block(true)
	_advance(c, 0.85 + kick.windup + kick.active)
	_eq([kick.kind, c.player_shield_hp, _rows(c, "player_damaged", ["element", "physical", "element_damage"]),
		c.incoming_dots.size(), _rows(c, "enemy_element", ["element"])], [K.KICK, 16, [[E.NONE, 37, 0]], 0, []], "踢击显式物理")
	var legacy := _move(E.NONE)
	legacy.erase("element")
	c = _battle({}, {"element": E.ICE, "chains": [[legacy]]})
	_advance(c, 1.5)
	_eq(_rows(c, "player_damaged", ["element", "physical", "element_damage"]), [[E.ICE, 77, 35]], "仅缺字段才继承")

	for parry in [false, true]:
		c = _battle({}, {"chains": [[_move(E.POISON)]]})
		_advance(c, 1.35)
		if parry:
			c.submit_slash(D.LEFT, PI)
		else:
			c.press_dodge(SIDE.RIGHT)
		_advance(c, 1.0)
		_eq([c.stats.parries, c.stats.dodges, c.player_hp, c.incoming_dots.size(), _rows(c, "enemy_element", ["element"])],
			[int(parry), int(not parry), 1000, 0, []], "招架/闪避无附伤")
	for resisted in [false, true]:
		var m := _move(E.ICE)
		m.clash_chance = 1.0
		c = _battle({"resistances": [E.ICE] if resisted else []}, {"attack": 90, "element": E.FIRE, "chains": [[m]]})
		_advance(c, 1.35)
		c.submit_slash(D.RIGHT, 0.0)
		_eq([c.phase, c.player_hp], [P.CLASH_QTE, 1000], "进入拼刀不结算")
		_advance(c, 2.6)
		# Lost clash uses 115%, not 125% or shield mitigation: 103.5 physical, 36.225 ice.
		_eq(_rows(c, "player_damaged", ["reason", "element", "physical", "element_damage"]),
			[["clash_lost", E.ICE, 104, 0 if resisted else 36]], "拼刀失败只结算一次")

func _drain() -> void:
	# Both sides start from 77 physical + 35 drain. Spectrum alone does not stop drain.
	for row: Array in [[40, 60], [82, 60], [300, 60], [300, 4], [300, 0], [300, 60, E.DRAIN]]:
		var hp: int = row[0]
		var wound: int = row[1]
		var resist := row.size() == 3
		var wards := [E.DRAIN if resist else E.SPECTRUM]
		var phys := mini(hp, 77)
		var extra := mini(hp - phys, 4 if resist else 35)
		var heal := 0 if resist else mini(wound, extra)
		var c := _battle({"hp": 1000 - wound, "attack": 77, "element": E.DRAIN, "element_power": 35},
			{"max_hp": hp, "resistances": wards})
		_counter(c)
		_eq([c.enemy_hp, c.player_hp, c.stats.physical_dealt, c.stats.elemental_dealt, c.stats.life_stolen,
				_rows(c, "player_strike", ["physical", "instant", "healed"])],
			[hp - phys - extra, 1000 - wound + heal, phys, extra, heal, [[phys, extra, heal]]], "玩家吸血 " + str(row))
		c = _battle({"hp": hp, "attack": wound * 5, "element": E.DRAIN, "element_power": 35, "resistances": wards},
			{"chains": [[_move(E.DRAIN)]]})
		_advance(c, 1.0)
		if wound:
			c.submit_slash(D.DOWN, PI / 2) # Scratch creates exactly the missing HP, never drains.
		_advance(c, 0.5)
		if resist:
			extra = 0
		_eq([c.player_hp, c.enemy_hp, c.stats.elemental_taken, c.stats.enemy_stolen, c.stats.life_stolen,
				_rows(c, "enemy_element", ["physical", "instant", "healed"]), _rows(c, "enemy_drained", ["amount"])],
			[hp - phys - extra, 2000 - wound + heal, extra, heal, 0, [[phys, extra, heal]], [[heal]] if heal else []],
			"敌人吸血 " + str(row))

func _blade(p: Dictionary, foe: Dictionary, amount: int, strong: bool, resisted: bool, tag: String) -> void:
	var c := _battle(p, foe)
	var now := 0 if p.element in DELAYED else amount
	var heal := amount if p.element == E.DRAIN else 0
	var hit := _counter(c)
	_eq([hit.damage, _rows(c, "player_strike", ["element", "strong", "resisted", "physical", "instant", "sustained", "healed"])],
		[p.attack + now, [[p.element, strong, resisted, p.attack, now, amount - now, heal]]], tag)
	_advance(c, 3.4)
	_eq([c.enemy_hp, c.stats.damage_dealt, c.stats.physical_dealt, c.stats.elemental_dealt, c.player_hp, c.stats.life_stolen,
			c.active_dots.size(), c.chilled_moves_left(), c.break_kind],
		[2000 - p.attack - amount, p.attack + amount, p.attack, amount, p.hp + heal, heal, 0, 0, EBTypes.BreakKind.SUPER], tag)

func _blades_and_spells() -> void:
	for el in OPPOSITE:
		var p := {"attack": 40, "hp": 500, "element": el, "element_power": 30,
			"magic": 10, "spells": [{"id": SPELL[el], "level": 1}]}
		for target in OPPOSITE:
			var strong: bool = OPPOSITE[el] == target
			_blade(p, {"element": target}, 41 if strong else 30, strong, false, "克制 %d→%d" % [el, target])
		for ward in [el, E.SPECTRUM]:
			_blade(p, {"element": OPPOSITE[el], "resistances": [ward]}, 3, false, true, "抗性优先 %d/%d" % [el, ward])
		for resist in [false, true]:
			var c := _battle(p, {"resistances": [el] if resist else []})
			var cast := c.cast_spell(SPELL[el])
			var now := 10 if resist else 100
			var ticks := 0 if resist else (60 if el == E.FIRE else (50 if el in DELAYED else 0))
			_eq([cast.damage, c.chilled_moves_left(), c.break_kind == EBTypes.BreakKind.SHOCK],
				[now, 2 if not resist and el == E.ICE else 0, not resist and el == E.SHOCK], "法术独有控制 " + str(el))
			_advance(c, 3.4)
			_eq([c.enemy_hp, c.stats.physical_dealt, c.stats.elemental_dealt, c.player_hp],
				[2000 - now - ticks, 0, now + ticks, 530 if not resist and el == E.DARK else 500], "法术非刀伤 " + str(el))

func _pulses(c: EBCombatEngine, incoming: bool, el: int, start: float, damage: int, count := 10, gap := 1.0 / 3) -> void:
	var actual := []
	var expected := []
	var kind := "player_damaged" if incoming else "enemy_damaged"
	for row in _rows(c, kind, ["reason" if incoming else "source", "element", "time", "damage"]):
		if row[0] == "dot" and row[1] == el:
			actual.append([roundi(row[2] * 1000000), row[3]])
	for i in count:
		expected.append([roundi((start + (i + 1) * gap) * 1000000), damage])
	_eq(actual, expected, "%s %s 逐跳时刻/实扣" % [kind, E.find_key(el)])

func _schedules() -> void:
	# 7 × 1.25 × 35% rounds to 3. Resisted weapon shock is also 3.
	var c := _battle({"element": E.SHOCK, "element_power": 30, "spells": [{"id": S.HEAL, "level": 1}]},
		{"attack": 7, "resistances": [E.SHOCK], "chains": [[_move(E.SHOCK)]]})
	c.set_block(true)
	_advance(c, 1.5)
	_counter(c)
	c.begin_magic_draw()
	_advance(c, 3.4)
	_pulses(c, true, E.SHOCK, 1.5, 1, 3)
	_pulses(c, false, E.SHOCK, 1.5, 1, 3)
	_eq([c.player_hp, c.enemy_hp, c.stats.elemental_taken, c.stats.elemental_dealt, c.magic_drawing, c.super_charge],
		[997, 1957, 3, 3, true, 0.0], "双方三点不膨胀，跳伤不打断画符，必杀后的攻击也不再充能")

	var first := _move(E.POISON)
	first.recovery = 0.16
	c = _battle({"element": E.SHOCK, "element_power": 20, "magic": 10, "spells": [{"id": S.FIRE, "level": 1}]},
		{"attack": 68, "chains": [[first, _move(E.LIGHT)]]})
	c.set_block(true)
	_advance(c, 2.4)
	_counter(c)
	_advance(c, 0.2)
	c.submit_slash(D.LEFT, PI) # Merge unpaid shock without postponing the first pulse.
	c.cast_spell(S.FIRE)
	_advance(c, 3.4)
	_pulses(c, true, E.POISON, 1.5, 3)
	_pulses(c, true, E.LIGHT, 2.4, 3)
	_pulses(c, false, E.SHOCK, 2.4, 4)
	_pulses(c, false, E.FIRE, 2.6, 20, 3, 0.5)
	_eq([c.player_hp, c.enemy_hp, c.incoming_dots.size(), c.active_dots.size()], [940, 1720, 0, 0], "四路独立到期")

func _transitions() -> void:
	for choice in [false, true]:
		var c := _battle({"element": E.POISON, "element_power": 20},
			{"max_hp": 120, "attack": 68, "has_three_phases": choice, "chains": [[_move(E.LIGHT)]]})
		c.set_block(true)
		_advance(c, 1.6) # 100 ms of the incoming interval already spent.
		_counter(c)
		if choice:
			c.step(12.0)
			_eq([c.phase, c.player_hp, c.enemy_hp, is_equal_approx(c.battle_time, 1.6)],
				[P.GOD_KING_CHOICE, 1000, 80, true], "选择期间双方时钟停止")
			c.choose_god_king_offer(false)
		else:
			c.fast_forward_cutscene(0.2) # 1.45 - 3.5 × 0.2 = 0.75, same as refusal.
		_eq([c.phase, c.enemy_stage], [P.PHASE_TRANSITION, 2], "跨过三分之二")
		_advance(c, 0.75 + 1.0 / 3 - 0.101)
		_eq([c.phase, c.player_hp, c.enemy_hp], [P.NEUTRAL, 1000, 76], "过场只冻结对玩家的持续伤害")
		c.step(0.001)
		_eq(c.player_hp, 997, "从原有余量恢复")
		if choice:
			c.transition_follow_up_enemy({"id": "next", "max_hp": 300})
			c.step(4.0)
			_eq([c.player_hp, c.enemy_hp], [997, 300], "换敌不回血、不继承旧跳伤")
		c.restart_battle()
		_eq([c.phase, c.battle_time, c.player_hp, c.enemy_hp, c.player_shield_hp, c.incoming_dots.size(),
				c.active_dots.size(), c.stats.damage_dealt, c.stats.damage_taken, c.stats.elemental_dealt, c.stats.elemental_taken],
			[P.NEUTRAL, 0.0, 1000, 120, 25, 0, 0, 0, 0, 0, 0], "重启清除双向状态与统计")

func _lethal_ticks() -> void:
	for delay in [0.0, 0.01]:
		var c := _battle({"hp": 1, "attack": 1, "element": E.POISON, "element_power": 50},
			{"max_hp": 5, "attack": 68, "has_three_phases": true, "chains": [[_move(E.LIGHT)]]})
		c.set_block(true)
		_advance(c, 1.5 + delay)
		_counter(c)
		_advance(c, 1.0)
		c.step(10.0)
		var won: bool = delay == 0.0 # Player's lethal tick wins exact ties only.
		_eq([c.phase, c.player_hp, c.enemy_hp, c.stats.elemental_taken, c.stats.elemental_dealt,
				c.incoming_dots.size(), c.active_dots.size(), is_equal_approx(c.battle_time, 1.5 + 1.0 / 3)],
			[P.VICTORY if won else P.DEFEAT, int(won), 0 if won else 4, int(not won), 4 if won else 0, 0, 0, true],
			"同帧致死/提前致死 " + str(delay))
		_eq([_rows(c, "battle_victory", []).size(), _rows(c, "battle_defeat", []).size(), _rows(c, "god_king_offer", [])],
			[int(won), int(not won), []], "只结算一次，无残余阶段事件")
