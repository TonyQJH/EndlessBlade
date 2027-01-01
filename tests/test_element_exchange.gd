extends "res://tests/test_practice.gd"

## Eight actual practice openings, cast-free. First repeat the same fire
## weapon with and without an appropriate shield, then exercise each edge.
const E := EBTypes.Element
const PAIRS := [
	["fire", "inferno_paladin", "wpn_frostbite", E.FIRE, E.ICE],
	["ward", "inferno_paladin", "wpn_frostbite", E.FIRE, E.ICE],
	["ice", "frost_paladin", "wpn_ember", E.ICE, E.FIRE],
	["shock", "storm_paladin", "wpn_viper_fang", E.SHOCK, E.POISON],
	["poison", "venom_paladin", "wpn_storm_edge", E.POISON, E.SHOCK],
	["light", "sun_champion", "wpn_shadow_fang", E.LIGHT, E.DARK],
	["dark", "rogue_knight", "wpn_dawn_blade", E.DARK, E.LIGHT],
	["drain", "blood_sentinel", "wpn_blood_drinker", E.DRAIN, E.DRAIN],
]
var recording := false
var captured := {}

func _run() -> void:
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = not recording
	root.add_child(game)
	await physics_frame
	var profile := game.progression.to_dict()
	var menu := game.hud.armory_menu
	menu.open_menu(game.progression, game._settings, "codex", PAIRS[0][1])
	await _frame()
	book = menu._codex
	_tap(book.practice)
	await _frame()
	for pair: Array in PAIRS:
		await _exchange(pair[0], pair[1], pair[2], pair[3], pair[4])
		if failed:
			break
	_expect(profile == game.progression.to_dict() and saves.writes.is_empty(), "Practice is not a source of gear, achievements or character XP")
	game.sfx.muted = true
	game.free()
	await process_frame
	print("Live elements: %d views, %d checks, %d failed" % [captured.size(), checks, failed])
	quit(0 if failed == 0 else 1)

func _frame() -> void:
	await process_frame

func _snap(name: String) -> void:
	captured[name] = game.combat.battle_time

func _sweep() -> void:
	var start := root.get_visible_rect().get_center() - Vector2(140, 0)
	_touch(6, start, true)
	var event := InputEventScreenDrag.new()
	event.index = 6
	event.position = start + Vector2(280, 0)
	event.relative = Vector2(280, 0)
	root.push_input(event, true)
	_touch(6, event.position, false)

func _exchange(key: String, enemy: String, blade: String, incoming: int, outgoing: int) -> void:
	book.select_enemy(enemy, true)
	book.setup_panel._reset()
	_pick(Slot.ARMOR, "arm_iron")
	_pick(Slot.WEAPON, blade)
	var ward := key == "ward"
	if ward:
		_tap(book.setup_panel.counter)
	for i in 3:
		await _frame()
	var hint := book.setup_panel.defense.text
	_tap(book.launch)
	var c := game.combat
	var hud := game.hud
	if not game._in_combat:
		_expect(false, "No practice duel: " + key)
		return
	_expect(c.enemy.id == enemy and c.player_element == outgoing and c.player_resistances.has(incoming) == ward,
		key + ": the trial and planned items agree")
	var first_hp := c.player_hp
	var shield := hud.get_shield_rect().get_center()
	var guarding := false
	var cut := false
	var landed := -1
	var opening := -1
	var first_loss := -1
	var first_time := -1
	var counter_hp := 0
	var primed := false
	var frames_per_beat := 1.0 / (60.0 * root.get_process_delta_time())
	for frame in ceili((520 + 60.0 * c.arrival_left) * frames_per_beat):
		await _frame()
		if frame == 0:
			_snap(key + "-start")
		if c.phase == Phase.ENEMY_WINDUP and not guarding:
			primed = primed or (game.enemy_trail._primed and not game.enemy_trail.emitting)
			if not captured.has(key + "-tell"):
				_snap(key + "-tell")
				_expect(EBTypes.element_name_zh(incoming) in hud._e_stun_lbl.text and hud._incoming_icon.visible
					and hud._incoming_icon.accessibility_name == EBTypes.element_name_zh(incoming),
					key + ": the active weapon is identified before the strike")
				var anticipated := roundi(c.enemy.attack * roundi(c.current_move.damage_mult * 100) * 35.0 / 10000.0)
				_expect(hud._e_stun_lbl.text.ends_with(str(anticipated))
					and hud._e_stun_lbl.text.contains("抵消" if ward else "穿盾"),
					key + ": exact amount and ward outcome are readable before contact")
				if incoming == E.DRAIN:
					_sweep() # Wound the full-health opponent so its drain has somewhere to go.
			if c.phase_timer < 0.24:
				_touch(2, shield, true)
				guarding = true
		if c.phase == Phase.ENEMY_ACTIVE and c.stats.blocks == 0 and not c.move_resolved and not captured.has(key + "-edge"):
			if c.phase_timer < c.current_move.active * 0.70:
				_snap(key + "-edge")
				_expect(game.enemy_trail.trail_color == EBGameHud.Glyph.COLORS[incoming]
					and game._active_enemy_rig.edge_element == incoming, key + ": visible attacking hand and trail")
		if c.stats.blocks == 1 and first_time < 0:
			first_time = frame
			first_loss = first_hp - c.player_hp
			_snap(key + "-guard")
			_expect(primed and not game.enemy_trail._primed and not hud._incoming_icon.is_visible_in_tree(),
				key + ": one tell attached to the blade, cleared on release")
			var fx: Dictionary = game.vfx._active_fx.back()
			_expect(fx.element == incoming and fx.resisted == ward and c.player_shield_hp < c.player_shield_max,
				key + ": ward ripple and ordinary elemental contact are different")
			_expect(("抵消" in hint) == ward and ("抵消" in hud._hit_result.text) == ward,
				key + ": predicted shield outcome matches feedback")
			if incoming == E.FIRE:
				_expect(first_loss == (0 if ward else 32) and c.stats.elemental_blocked == (32 if ward else 0),
					"Same first blow costs exactly 32 HP without the fire ward and 0 with it")
			if EBTypes.element_is_sustained(incoming):
				_expect(first_loss == 0 and c.incoming_dots.size() == 1 and hud._p_dot_lbl.visible,
					key + ": an unpaid status is not an immediate HP loss")
			if incoming == E.DRAIN:
				_expect(c.stats.enemy_stolen > 0 and c.enemy_hp == c.enemy_max_hp and fx.drain_to.is_finite(),
					"Drain back to the enemy only restores its actual wound")
		if first_time >= 0 and frame == first_time + roundi(3 * frames_per_beat):
			_snap(key + "-burst")
		if first_time >= 0 and frame == first_time + roundi(22 * frames_per_beat):
			_snap(key + "-tick")
			if EBTypes.element_is_sustained(incoming):
				_expect(c.player_hp < first_hp and c.is_blocking and c.stats.blocks == 1,
					key + ": a tick hurts without ejecting the player from guard")
		if c.phase == Phase.BREAK_WINDOW and opening == -1:
			_touch(2, shield, false)
			opening = frame
		if opening >= 0 and frame - opening == roundi(12 * frames_per_beat):
			counter_hp = c.enemy_hp
			_sweep()
			cut = true
		if cut and game._impact_frozen and landed < 0:
			landed = frame
			_snap(key + "-counter")
			var fx: Dictionary = game.vfx._active_fx.back()
			_expect(fx.element == outgoing and game.player_trail.trail_color == EBGameHud.Glyph.COLORS[outgoing]
				and not fx.resisted and c.stats.spells_cast == 0, key + ": actual weapon, not a ring animation")
			if incoming == E.DRAIN:
				_expect(fx.drain_to.is_finite() and c.stats.life_stolen == 28 and "吸血" in hud._hit_result.text,
					"Return path reverses when the player attacks")
			else:
				_expect("克制" in hud._hit_result.text, key + ": the paired counter is effective")
			if outgoing == E.ICE:
				_expect(counter_hp - c.enemy_hp == 70 and c.chilled_moves_left() == 0,
					"40 physical + 30 ice; no spell slow from the blade")
			if EBTypes.element_is_sustained(outgoing):
				_expect(c.active_dots.size() == 1 and hud._e_dot_lbl.visible and counter_hp - c.enemy_hp == c.player_attack,
					key + ": deal the initial physical hit, reserve the elemental budget")
		if landed >= 0 and frame == landed + roundi(9 * frames_per_beat):
			_snap(key + "-follow")
		# The lightning school's fast return can finish the exchange in
		# under 4.8 seconds. Keep playing through the end of the clip;
		# never pad it with the previous menu or slow the opponent.
		if landed >= 0 and frame >= roundi(289 * frames_per_beat) and frame >= landed + roundi(38 * frames_per_beat):
			_snap(key + "-end")
			break
	_expect(first_time > 0 and landed > first_time and captured.has(key + "-end") and c.stats.blocks == 3
		and c.stats.damage_taken == c.stats.elemental_taken, key + ": three real shield contacts and one counter")
	var owed := 0
	for effect in c.incoming_dots:
		owed += int(effect.remaining)
	var budget := 0
	for move in c.enemy.chains[0]:
		budget += roundi(c.enemy.attack * roundi(move.damage_mult * 100) * 35.0 / 10000.0)
	_expect(c.stats.elemental_taken + owed + c.stats.elemental_blocked == budget and c.player_shield_max - c.player_shield_hp == 3,
		key + ": entire chain accounted for, including all outstanding pulses")
	print(key, " first loss=", first_loss, " guard total=", c.stats.elemental_taken + owed, " prevented=", c.stats.elemental_blocked,
		" physical=", c.stats.physical_dealt, " element paid=", c.stats.elemental_dealt)
	game._on_menu_toggled()
	hud.retreat_battle_pressed.emit()
	await _frame()
