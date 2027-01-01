extends SceneTree

## Full strikes, real scout and practice controls. No filesystem saves.
const Main := preload("res://src/main.gd")
const MemorySaves := preload("res://tests/test_duel_integration.gd").MemorySaves
const Setup := preload("res://src/ui/practice_setup.gd")
const Affinity := preload("res://src/ui/element_readout.gd")
const Slot := EBTypes.EquipSlot
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func _run() -> void:
	_selection()
	await _practice()
	print("Counter loadout: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _strike(gear: Dictionary, enemy: Dictionary, expected: int) -> void:
	var duel := EBCombatEngine.new()
	duel.start_battle(gear, enemy)
	duel._enter_break(EBTypes.BreakKind.PARRY, 4.0)
	duel.submit_slash(EBTypes.Dir8.RIGHT, 0.0)
	duel.step(3.5) # Let even a ten-pulse effect finish.
	_check(Affinity.counter_damage(gear, enemy) == expected and duel.stats.damage_dealt == expected
		and duel.active_dots.is_empty(), "%s: one complete counter deals %d" % [enemy.id, expected])

func _selection() -> void:
	var p := EBProgression.new()
	var fire := EBEnemyCatalog.build_enemy("inferno_paladin")
	var frost := EBEnemyCatalog.build_enemy("frost_paladin")
	var venom := EBEnemyCatalog.build_enemy("venom_paladin")
	var kuero := EBEnemyCatalog.build_enemy("kuero")
	_strike(p.preview_stats("wpn_colossus_blade"), fire, 90)
	_strike(p.preview_stats("wpn_frostbite"), fire, 70)
	_strike(p.preview_stats("wpn_storm_edge"), venom, 93)
	_strike(p.preview_stats("wpn_frostbite"), kuero, 42)
	_strike(p.preview_stats("wpn_viper_fang"), EBEnemyCatalog.build_enemy("gortoel"), 45)
	_check(Affinity.counter_item(p, kuero, Slot.WEAPON).is_empty(), "Resistance overrides a nominal weakness")
	_check(Affinity.counter_item(p, fire, Slot.WEAPON) == "wpn_frostbite"
		and Affinity.counter_item(p, fire, Slot.SHIELD) == "shd_ember_ward", "First open counters, even before saving enough gold")

	var kit := p.equipped.duplicate()
	kit[Slot.WEAPON] = "wpn_sunstorm"
	_check(Affinity.counter_item(p, frost, Slot.WEAPON, kit) == "wpn_inferno_katana",
		"Count the current blade's 110 delayed damage and skip the locked boss drop")
	p.unlocked_store_items.wpn_dragoor_blade = true
	_check(Affinity.counter_item(p, frost, Slot.WEAPON, kit) == "wpn_dragoor_blade", "Newly offered and cheaper upgrade")
	kit[Slot.WEAPON] = "wpn_dragoor_blade"
	_check(Affinity.counter_item(p, venom, Slot.WEAPON, kit).is_empty(), "305 immediate ties 170 + 135; NG+ is locked")
	p.ng_plus_gear_unlocked = true
	_check(Affinity.counter_item(p, venom, Slot.WEAPON, kit) == "wpn_aegis_breaker", "NG+ opens a strict improvement")
	kit[Slot.WEAPON] = "wpn_storm_edge"
	kit[Slot.SHIELD] = "shd_tempest"
	_check(Affinity.counter_item(p, fire, Slot.WEAPON, kit, 82) == "wpn_glacier",
		"A ward's +15 must not disguise a weaker weapon as an upgrade")
	_check(Affinity.counter_item(p, fire, Slot.SHIELD, kit).is_empty()
		and Affinity.counter_item(p, EBEnemyCatalog.build_enemy("blood_sentinel"), Slot.SHIELD, kit) == "shd_blood_barrier",
		"Spectrum covers fire but not drain")
	p.owned_items.append_array(["wpn_glacier", "shd_osseous"])
	_check(Affinity.counter_item(p, fire, Slot.WEAPON) == "wpn_glacier"
		and Affinity.counter_item(p, fire, Slot.SHIELD) == "shd_osseous", "Owned counters beat cheaper shop offers")

func _try_kit(panel: Setup, kit: Dictionary) -> void:
	for slot in kit:
		panel._select_gear(slot, kit[slot])
	panel._refresh()
	panel.counter.pressed.emit()

func _practice() -> void:
	var saves := MemorySaves.new()
	var game := Main.new()
	game.save_manager = saves
	game._settings.muted = true
	root.add_child(game)
	await process_frame
	var p := game.progression
	var fire := EBEnemyCatalog.build_enemy("inferno_paladin")
	p.owned_items.append_array(["wpn_colossus_blade", "wpn_frostbite", "shd_ember_ward"])
	p.equip_item("wpn_colossus_blade")
	game.hud.show_scout_info(fire, p)
	_check(game.hud.scout_item == "shd_ember_ward", "Scout prioritizes protection")
	p.equip_item("shd_ember_ward")
	var original := p.to_dict()
	game.hud.show_scout_info(fire, p)
	_check(game.hud.scout_item == "wpn_frost_king" and "物理 90" in game.hud._scout_matchup.text,
		"Scout skips owned 70 and offered 87 for the first improvement over 90")
	game.hud._scout_panel.hide()
	var menu := game.hud.armory_menu
	menu.open_menu(p, game._settings, "codex", fire.id)
	await process_frame
	var book := menu._codex
	book.practice.button_pressed = true
	var panel := book.setup_panel
	var kit := EBItemCatalog.starter_loadout()
	kit[Slot.WEAPON] = "wpn_frostbite"
	_try_kit(panel, kit)
	_check(panel.loadout()[Slot.WEAPON] == "wpn_frostbite" and "寒冰 30" in panel.offense.text
		and "抵消 32" in panel.defense.text, "Keep a manually selected counter while adding its ward")
	kit = EBItemCatalog.dark_gear_loadout()
	kit[Slot.WEAPON] = "wpn_void_reaper"
	kit[Slot.SHIELD] = "shd_helio_shield"
	_try_kit(panel, kit)
	_check(panel.loadout() == kit and "无需调整" in panel.defense.text, "Keep all five manual picks when already covered")
	kit[Slot.SHIELD] = "shd_valiant"
	_try_kit(panel, kit)
	_check(panel.loadout()[Slot.WEAPON] == "wpn_void_reaper" and "481 → 473" in panel.offense.text
		and "抵消 32" in panel.defense.text, "Show the real attack cost of switching only the shield")
	kit[Slot.WEAPON] = "wpn_viper_fang"
	_try_kit(panel, kit)
	kit[Slot.WEAPON] = "wpn_glacier"
	kit[Slot.SHIELD] = "shd_ember_ward"
	_check(panel.loadout() == kit and "148 → 162" in panel.offense.text, "Beat the original total, not just the weaker shield-only kit")
	panel.level.value = 20
	_check("→" not in panel.offense.text and "抵消 53" in panel.defense.text, "Changing level clears the old comparison")
	book.launch.pressed.emit()
	_check(game._in_combat and game.combat.player_attack == 124 and game.combat.player_element_power == 28,
		"Launch the chosen blade with the draft helm and ring bonuses")
	if game._in_combat:
		game._on_menu_toggled()
		game.hud.retreat_battle_pressed.emit()
		await process_frame
	_check(not game._in_combat and p.to_dict() == original and saves.writes.is_empty() and saves.deletes.is_empty(),
		"No campaign inventory, slot or reward changes")
	game.free()
	await process_frame
