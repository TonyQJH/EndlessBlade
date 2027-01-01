extends SceneTree

## Standalone: no castle, save manager, live rig or import step.
const Rules := preload("res://src/core/element_rules.gd")
const Practice := preload("res://src/core/practice_duel.gd")
const Trial := preload("res://src/core/trial_run.gd")
const Fit := preload("res://src/characters/gear_fit.gd")
const Affinity := preload("res://src/ui/element_readout.gd")
const Choice := preload("res://src/ui/gear_choice.gd")
const K := EBTypes.AttackKind
const A := EBTypes.EnemyArchetype
const E := EBTypes.Element
const S := EBTypes.EquipSlot
const LABELS := ["I 普通", "II 精良", "III 稀有", "IV 史诗", "V 传说"]
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(label)

func _run() -> void:
	var player := EBProgression.new()
	var original := player.to_dict().duplicate(true)
	_catalog(player)
	_opponents()
	_comparison(player)
	_defenses()
	await _presentation(player)
	_check(player.to_dict() == original, "Preview and practice must leave the player save unchanged")
	print("武器品级与持械物理：%d 项检查，%d 失败" % [checks, failed])
	quit(1 if failed else 0)

func _catalog(player: EBProgression) -> void:
	var counts := [0, 0, 0, 0, 0]
	for item: Dictionary in EBItemCatalog.all_items().values():
		if item.slot != S.WEAPON:
			_check(not item.has("rarity"), item.id + ": no weapon tier on other slots")
			continue
		var tier: int = item.rarity
		counts[tier - 1] += 1
		_check(item.rarity_label == LABELS[tier - 1], item.id + ": numeral and text agree")
		if item.unlock != "store":
			_check(tier == (1 if item.unlock == "starter" else 5), item.id + ": acquisition tier")
		var stats := player.preview_stats(item.id)
		_check(stats.attack == 10 + item.attack and stats.element == item.element
			and stats.element_power == item.element_power, item.id + ": no hidden hero multiplier")
	_check(counts == [7, 7, 12, 17, 11], "54 weapons, five tiers: " + str(counts))
	_check(not player.is_item_purchasable("wpn_endless_blade") and player.is_item_purchasable("wpn_imperial_glory"),
		"Two legendary weapons retain their different unlock rules")
	print("玩家武器 I–V：", counts)

func _opponents() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 204
	var ids := EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids()
	var attacks := 0
	var armed := 0
	for id in ids:
		var enemy := EBEnemyCatalog.build_enemy(id, 1, 0, 1, rng)
		var profile: Dictionary = enemy.weapon_profile
		var style := EBAssetRegistry.enemy_visual_profile(id, enemy.archetype)
		var mesh: Dictionary = EBAssetRegistry.WEAPONS[style.weapon]
		var height: float = EBAssetRegistry.CHARACTERS[style.model].height * style.scale
		var paired: bool = enemy.archetype == A.DUAL_BLADE
		var staff: bool = enemy.archetype == A.POLEARM
		var length := height * (minf(0.48, mesh.ratio) if paired else float(mesh.ratio))
		# Use the real socket-space transform as an independent check of the projection.
		var tip: Vector3 = Fit.weapon(mesh, length, 0.025) * mesh.tip
		var reach := tip.y - (0.174 * length if staff else 0.0)
		_check(profile.mesh_key == style.weapon and profile.name_zh == EBAssetRegistry.ARMAMENTS[style.weapon]
			and is_equal_approx(profile.height_m, height) and is_equal_approx(profile.length_m, length)
			and is_equal_approx(profile.reach_m, reach) and profile.grip == ("双持" if paired else ("双手" if staff else "单手")),
			id + ": visual loadout, scale, grip and effective length agree")
		_check(profile.bonus_pct == profile.family_pct + profile.reach_pct and profile.bonus_pct <= 12
			and profile.reach_pct == clampi(floori((reach * 100.0 - 90.0) / 15.0), 0, 4)
			and profile.name_zh in Affinity.enemy_weapon(enemy),
			id + ": bounded, readable profile")
		var legacy := enemy.duplicate(true)
		legacy.erase("weapon_profile")
		for chain: Array in enemy.chains:
			for move: Dictionary in chain:
				attacks += 1
				var blade: bool = move.kind in [K.SLASH, K.THRUST, K.TITAN_SMASH]
				armed += int(blade)
				var pct: int = profile.bonus_pct if blade else 0
				var base100: int = enemy.attack * roundi(move.damage_mult * 100.0)
				var old := Rules.incoming(legacy, move, 19, [], false)
				_check(old.physical == roundi(base100 * 10.0 / 1228.0), id + ": legacy snapshot with real id")
				# Only the physical part may change. Compare every other field, including DoT.
				old.physical = roundi(base100 * (100 + pct) / 12280.0)
				var hit := Rules.incoming(enemy, move, 19, [], false)
				var guard := Rules.incoming(enemy, move, 19, [], true)
				_check(hit == old and Rules.weapon_bonus_pct(enemy, move) == pct
					and guard.physical == (0 if move.blockable else hit.physical), id + ": contact only, rounded once")
				var duel := EBCombatEngine.new(204)
				duel.start_battle({"max_hp": 20000, "shield": 19}, enemy.merged({"chains": [[move]]}, true))
				duel.step(0.85 + move.windup + move.active * EBCombatEngine.IMPACT_FRACTION)
				var pending: int = 0 if duel.incoming_dots.is_empty() else duel.incoming_dots[0].remaining
				_check(duel.stats.damage_taken == hit.physical + hit.instant and pending == hit.sustained,
					id + ": preview vs actual impact")
	_check(ids.size() == 42 and attacks == 255 and armed == 204, "All catalog chains and body attacks")
	print("敌方 %d 人，%d 招：兵刃 %d，非兵刃 %d" % [ids.size(), attacks, armed, attacks - armed])

func _comparison(player: EBProgression) -> void:
	var sword := EBEnemyCatalog.build_enemy("iron_guard", 1, 0, 1, null, 10)
	var hammer := EBEnemyCatalog.build_enemy("brute", 1, 0, 1, null, 10)
	var cut := EBEnemyCatalog.make_move(EBTypes.Dir8.RIGHT, K.SLASH, 0.5)
	var results := []
	for enemy: Dictionary in [sword, hammer]:
		var equal := enemy.merged({"attack": 100}, true)
		results.append([enemy.attack, enemy.weapon_profile.bonus_pct,
			Rules.incoming(enemy, cut, 19, [], false).physical, Rules.incoming(equal, cut, 19, [], false).physical])
	_check(results == [[56, 0, 46, 81], [76, 8, 67, 88]], "Base growth separated from equipment: " + str(results))
	print("同等级 10，盾防 19，1 倍兵刃（面板 / 加成% / 实伤 / 面板统一 100）：", results)
	var sizes := []
	for id in ["brute", "iron_warden", "iron_golem", "gortoel"]:
		sizes.append(EBEnemyCatalog.build_enemy(id).weapon_profile.bonus_pct)
	_check(sizes == [8, 9, 10, 12], "Hammer reach and upper limit: " + str(sizes))
	var practice := Practice.new()
	practice.configure(player, EBEnemyCatalog.build_enemy("brute"),
		{"level": 10, "chain_index": 1, "stage": 3, "stepback": true, "kit": {}})
	practice.step(0.85)
	_check(practice.enemy == hammer.merged({"has_three_phases": false}, true)
		and Rules.weapon_bonus_pct(practice.enemy, practice.current_move) == 0
		and Affinity.physical_range(player.get_effective_stats(), practice.enemy, practice.current_chain) == "80–97",
		"Practice rebuild, no shoulder bonus and no bash or rush in the selected weapon range")
	var trial := Trial.new()
	trial.wins = 2 # Brute: 25% finisher, 25% stoke, plus the fitted hammer.
	trial.set_stoked(true)
	var quote := trial.preview()
	_check(quote.enemy.attack == 51 and quote.direct.physical == 81 and quote.direct.sustained == 32
		and quote.guard.physical == 0 and quote.guard.sustained == 32 and trial.begin_duel().enemy == quote.enemy,
		"Trial: 51 × 1.8125, +8% only on physical, shield 20")

func _defenses() -> void:
	var enemy := EBEnemyCatalog.build_enemy("iron_golem")
	var cut := EBEnemyCatalog.make_move(EBTypes.Dir8.RIGHT, K.SLASH, 0.5, 0.2, 0.3, 1.25,
		EBTypes.DodgeSide.RIGHT, {"element": E.FIRE})
	var direct := Rules.incoming(enemy, cut, 25, [], false)
	var ward := Rules.incoming(enemy, cut, 25, [E.FIRE], false)
	var guard := Rules.incoming(enemy, cut, 25, [], true)
	var clash := Rules.incoming(enemy, cut, 25, [], true, true)
	_check([direct.physical, direct.instant, ward.physical, ward.prevented, guard.physical, guard.instant,
		clash.physical, clash.instant, Rules.tell_power(enemy, cut)] == [85, 35, 85, 35, 0, 35, 101, 32, 35],
		"Passive shield, active guard, resistance, lost bind and elemental tell")
	enemy.weapon_profile.bonus_pct = 900
	_check(Rules.incoming(enemy, cut, 25, [], false).physical == 86, "Clamp out-of-range bonuses at 12%")
	enemy.weapon_profile.bonus_pct = -8
	_check(Rules.incoming(enemy, cut, 25, [], false).physical == 77, "Never nerf below the panel baseline")

func _presentation(player: EBProgression) -> void:
	var item := EBItemCatalog.get_item("wpn_dark_xsc2")
	var tile := Choice.new(item)
	tile.theme = Choice.UI.theme()
	root.add_child(tile)
	tile.update_state(player, item.id, false, true)
	for listed in [false, true]:
		var area := Vector2(446, 94) if listed else Vector2(140, 122)
		tile.set_view(listed, area.y)
		tile.size = area
		await process_frame
		var grade := tile._rarity.get_rect()
		_check(item.rarity_label in tile.accessibility_name and tile._rarity.text == item.rarity_label
			and tile._marks.visible and not grade.intersects(tile._marks.get_rect())
			and not grade.intersects(tile._ticket.get_rect()) and Rect2(Vector2.ZERO, area).encloses(grade),
			"Independent grade, glyph and price in gallery/list: " + str(listed))
	tile.free()
	var panel := Choice.Readout.new()
	panel.theme = Choice.UI.theme()
	root.add_child(panel)
	panel.size = Vector2(484, 720)
	for id in ["wpn_oathborn", "wpn_ember", "wpn_executioner_blade", "wpn_endless_blade", "wpn_dark_xsc2", "shd_wooden"]:
		panel.display(player, id)
		await process_frame
		var entry := EBItemCatalog.get_item(id)
		_check(panel.rarity.visible == (entry.slot == S.WEAPON) and panel.title.text == entry.name_zh
			and (not panel.rarity.visible or (entry.rarity_label in panel.rarity.text and panel.rarity.get_rect().end.x <= 484)),
			id + ": detail heading fits alongside the inscription")
	panel.free()
