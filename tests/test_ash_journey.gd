extends "res://tests/test_castle_cycle.gd"

## New character -> earned first crown -> west watercourse -> service
## tunnel -> belfry -> forge -> three seals -> relay -> NG+. Live touch
## targets and battle inputs. No XP, gold, damage, pose or position edits.
const FIRST := preload("res://src/main.tscn")
const WEST := [
	[-4.5, -10, "portal_well"], [-18, -21], [-24.9, -21], [-28, -21, "enc_sluice"],
	[-31, -26], [-31, -34, "enc_ossuary"], [-31, -41], [-31, -48, "enc_cistern"],
	[-31, -42], [-31, -31], [-31, -23], [-35, -16.5, "portal_postern"],
]
const EAST := [
	[0, -8, "enc_entry_guard"], [0, -17], [3, -22], [3, -24],
	[12.6, -23.7, "enc_balcony1"], [14, -27], [13.4, -31, "enc_bell_low"],
	[13.2, -37.5], [12.2, -47, "enc_bell_high"], [10.3, -52],
	[10.3, -57.0, "enc_balcony2"], [6, -60], [0, -60],
	[0, -71.5, "enc_elevator_golem"], [0, -81], [-5.3, -81, "portal_to_altar"],
]
const BELOW := [
	[-23.3, -72.1], [-23.3, -76], [-21, -79], [-21, -87.6, "enc_choir"], [-21, -93],
	[-33, -93], [-43.5, -93], [-43.5, -104, "enc_deep_kuero"], [-43.5, -93],
	[-28.5, -93], [-28.5, -104, "enc_deep_gortoel"], [-28.5, -93],
	[-13.5, -93], [-13.5, -104, "enc_deep_ealoseum"], [-13.5, -93],
	[1.5, -93], [1.5, -104, "enc_deep_zero_mech"],
]
var encounters := 0
var entered_relay := false

func _run() -> void:
	await _journey()
	if is_instance_valid(game):
		game.free()
	await process_frame
	print("Ash journey: %d checks, %d failed" % [checks, failed])
	quit(int(failed > 0))

func _rest(count := 3) -> void:
	for i in count:
		await process_frame

func _boot(first: bool) -> void:
	game = FIRST.instantiate()
	game.save_manager = saves
	game._settings.muted = true
	game.combat._rng.seed = 204
	root.add_child(game)
	await _rest(8)
	var flow := game.campaign
	_tap(flow.title._choices[0])
	await _rest()
	if first:
		_tap(flow.title._choices[0])
		await _rest()
		flow.title._editor.text = "守灯人"
		_tap(flow.title._choices[0])
		if not await _watch("intro"):
			return
		_tap(flow.lesson.panel.skip)
		await _rest(8)
	_check(game._can_explore() and game.progression.slot_name == "守灯人" and game.progression.prologue_completed,
		"Enter the world with a named hero")

func _journey() -> void:
	await _boot(true)
	if failed:
		return
	await _route(false, true)
	if failed:
		return
	_tap_label(game.hud.armory_menu._frame, "返回城堡")
	await _rest(46)
	if not await _walk_to(Vector2(0, -104.5)) or not await _walk_to(Vector2(0, -110)):
		return
	_tap(game.hud._interact_ring_btn)
	await _resolve("victory")
	var hero := game.progression
	if not _check(hero.god_king_kills == 1 and not hero.has_endless_blade() and game.campaign.film != null,
			"Only the recipe is available at the first crown"):
		return
	if not await _watch("crown"):
		return
	_tap_label(game.hud._victory_panel, "继续探索")
	await _rest(9)
	await _camp(false, [ARMOR])
	if failed or not await _follow(WEST + EAST):
		return
	if not await _walk_to(Vector2(-21.0, -72.0)) or not _check(game.hud._active_interact_id == "altar_endless_blade",
			"The altar can be used from the exit side"):
		return
	_tap(game.hud._interact_ring_btn)
	await _rest()
	_tap(game.hud._altar_action)
	if not await _watch("altar"):
		return
	await _rest(6)
	if not _check(hero.blade_forged and hero.has_endless_blade() and hero.castle_state.altar_unlocked
			and hero.gold < EBItemCatalog.get_item("wpn_endless_blade").cost, "Forge one sword from two earned relics"):
		return
	var menu := game.hud.armory_menu
	_tap(game.hud._btn_pause)
	await _rest()
	_tap(menu._owned_lists[EBTypes.EquipSlot.WEAPON].buttons.wpn_endless_blade)
	await _rest()
	_tap(menu._owned_equip)
	_tap_label(menu._frame, "返回城堡")
	await _rest()
	if not _check(hero.equipped[EBTypes.EquipSlot.WEAPON] == "wpn_endless_blade", "Equip the newly forged blade"):
		return
	if not await _follow(BELOW):
		return
	var earned := hero.to_dict()
	_check(entered_relay and hero.names_restored and hero.all_deathless_defeated() and hero.journal.wins == 5 + encounters
		and hero.owned_items.has("rng_dragoor_scale") and hero.owned_items.has("shd_dragoor_bone")
		and hero.owned_items.has("wpn_dragoor_blade"), "Three original relics and a single two-opponent receipt")
	print("Saved ending: level %d, %d G, %d wins, %d parries, %d dodges, %d supers" %
		[hero.level, hero.gold, hero.journal.wins, hero.journal.parries, hero.journal.dodges, hero.journal.supers_used])
	game.free()
	await process_frame
	await _boot(false)
	if not _check(game.progression.to_dict() == earned and game.castle.room_at(game.player.position) == "vault_zero_mech",
			"Continue at the machine, not back at the tutorial"):
		return
	menu = game.hud.armory_menu
	_tap(game.hud._btn_pause)
	await _rest()
	_tap(menu._tab_btns.journey)
	await _rest()
	var page := menu._other_page.get_child(0)
	_tap(page._choices.plus)
	await _rest()
	_tap(page._choices.commit)
	await _rest(8)
	hero = game.progression
	_check(game._can_explore() and hero.ng_plus_level == 1 and hero.level == earned.level and hero.gold == 0
		and not hero.gatekeeper_known and not hero.names_restored
		and hero.is_item_purchasable("wpn_obsidian") and hero.to_dict() == saves.load_slot(0).to_dict()
		and game.castle.room_at(game.player.position) == "entry_gate", "Confirmed NG+ returns to the gate")

func _follow(stops: Array) -> bool:
	for row in stops:
		if not await _walk_to(Vector2(row[0], row[1])):
			return false
		if row.size() < 3:
			continue
		var id: String = row[2]
		if game.hud._active_interact_id != id:
			await _turn_toward(id)
		var target := game._find_nearest_in_range()
		if not _check(target and game.hud._active_interact_id == id and target.interact_id == id,
				"%s: got '%s', yaw %.2f" % [id, game.hud._active_interact_id, game.cam_director.yaw]):
			return false
		_tap(game.hud._interact_ring_btn)
		if target.kind == EBInteractable.Kind.PORTAL:
			_check(game.campaign.journey.travelling and game.progression.castle_state.current_room == target.payload.room, id)
			continue
		if not _check(game._in_combat and game._active_encounter == target, "A live encounter: " + id):
			return false
		var before := saves.writes.size()
		var c := game.combat
		await _defend()
		var p := game.progression
		if not _check(not game._in_combat and c.phase == Phase.VICTORY and game.hud._victory_panel.visible
				and p.to_dict() == saves.slots[0] and saves.writes.size() == before + 1 and c.stats.supers_used <= 1,
				"%s: phase %d, player %d, foe %d" % [id, c.phase, c.player_hp, c.enemy_hp]):
			return false
		encounters += 1
		print("%s %s: %.1fs, %d HP, %d dealt, %d received" % [id, c.enemy.name_zh, c.battle_time,
			c.player_hp, c.stats.damage_dealt, c.stats.damage_taken])
		if id == "enc_deep_ealoseum" and not await _watch("vault_open"):
			return false
		if id == "enc_deep_zero_mech" and not await _watch("release"):
			return false
		await _rest()
		_tap_label(game.hud._victory_panel, "继续探索")
		await _rest(6)
	return true

func _turn_toward(id: String) -> void:
	# Side galleries are outside the forward spring camera. Perform an
	# ordinary right-side drag rather than bypassing the frustum check.
	for point in game.castle.interactables:
		if point.interact_id != id:
			continue
		var delta := point.global_position - game.player.global_position
		var turn := angle_difference(game.cam_director.yaw, atan2(-delta.x, -delta.z))
		var center := root.get_visible_rect().size * Vector2(0.71, 0.42)
		var drag := InputEventScreenDrag.new()
		drag.index = 1
		_touch(center, true)
		for step in range(1, 18):
			drag.position = center - Vector2.RIGHT * (turn / 0.0055 * step / 17)
			root.push_input(drag, true)
			await process_frame
		_touch(drag.position, false)
		await _rest(23)
		return

func _defend() -> void:
	var c := game.combat
	var h := game.hud
	var next := 0
	var right := true
	var shield := 0
	var hp := 0
	for frame in 26000:
		await process_frame
		if not game._in_combat:
			return
		if c.enemy.id == "zero_mech":
			hp = c.player_hp
			shield = c.player_shield_hp
		if game._relay and not entered_relay:
			entered_relay = true
			_check(c.enemy.id == "archarin" and hp == c.player_hp and shield == c.player_shield_hp,
				"Relay preserves exact wounds")
		if game._in_execution or frame < next or game._impact_frozen or game.campaign.busy():
			continue
		match c.phase:
			Phase.ENEMY_WINDUP:
				if c.phase_timer > 0.10:
					continue
				if c.current_move.parryable:
					_swipe(c.current_move.dir)
				else:
					_tap(h._btn_dodge_l if c.current_move.dodge_safe == EBTypes.DodgeSide.LEFT else h._btn_dodge_r)
				next = frame + 7
			Phase.CLASH_QTE:
				_tap(h._btn_clash)
				next = frame + 5
			Phase.BREAK_WINDOW:
				if h.stab_visible():
					_tap(h._btn_stab)
				else:
					_swipe(EBTypes.Dir8.RIGHT if right else EBTypes.Dir8.LEFT)
					right = not right
				next = frame + 11
			Phase.NEUTRAL:
				if c.super_charge == 100.0:
					_tap(h._btn_super)
					next = frame + 12
