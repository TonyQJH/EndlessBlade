extends SceneTree

## godot --headless --path . --script res://tests/test_chronicle.gd
## No main scene, save manager, or file-backed characters.
const Chronicle := preload("res://src/core/chronicle.gd")
const Page := preload("res://src/ui/chronicle_page.gd")
const BATTLE := {
	"damage_taken": 150, "damage_dealt": 650, "physical_dealt": 320, "elemental_dealt": 330,
	"elemental_taken": 60, "elemental_blocked": 70, "life_stolen": 110,
	"parries": 10, "clean_parries": 3, "dodges": 6, "blocks": 6, "stabs": 2,
	"clashes_won": 1, "combos": 3, "huge_hits": 1, "mega_hits": 1, "ultra_hits": 1,
	"supers_used": 1, "spells_cast": 2, "scratch_hits": 3, "shield_broken": true,
}
const EVASION := {"damage_taken": 0, "damage_dealt": 220, "dodges": 3, "parries": 0, "blocks": 0}
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func _run() -> void:
	_counters()
	_bad_data()
	_single_battle_goals()
	var full := _all_goals()
	await _page(full)
	print("战记：%d 项战绩，%d 项检查，%d 失败" % [Chronicle.entries(full).size(), checks, failed])
	quit(0 if failed == 0 else 1)

func _counters() -> void:
	var p := EBProgression.new()
	var book := {}
	_expect(Chronicle.record(book, p, {}, true).is_empty() and book.wins == 0 and book.losses == 0,
		"Empty telemetry is never a duel, even with a true outcome")
	var before := p.to_dict().duplicate(true)
	var loss := Chronicle.record(book, p, BATTLE)
	_expect(book.losses == 1 and book.wins == 0 and book.streak == 0 and book.shield_breaks == 1,
		"A loss counts, but cannot produce a victory")
	_expect(book.broken_win == 0 and book.three_combos == 0 and book.guard_styles == 0
		and book.best_clean == 3 and book.best_elemental == 330, "Personal bests can come from a lost duel")
	var restored: Dictionary = JSON.parse_string(JSON.stringify(book))
	_expect(Chronicle.entries(restored) == Chronicle.entries(book), "JSON round trip preserves every goal")
	var win := Chronicle.record(restored, p, BATTLE, true)
	_expect(win.has("破晓一战") and win.has("重整旗鼓") and win.has("盾碎人未退"), "Win after a defeat")
	_expect(not Array(win).any(func(title): return loss.has(title)), "No duplicate announcement after JSON reload")
	for key in BATTLE:
		if BATTLE[key] is int:
			_expect(restored[key] == 2 * BATTLE[key] and book[key] == BATTLE[key], "Both outcomes count " + key)
	_expect(restored.shield_breaks == 2 and restored.wins == 1 and restored.streak == 1
		and restored.flawless == 0 and restored.guard_styles == 3, "Outcome and shield totals")
	_expect(restored.best_clean == 3 and restored.best_stabs == 2 and restored.best_combos == 3
		and restored.best_blocks == 6 and restored.best_dodges == 6 and restored.best_spells == 2,
		"Single-battle records do not add across duels")
	var snapshot := restored.duplicate()
	_expect(Chronicle.record(restored, p).is_empty() and restored == snapshot, "Growth refresh is idempotent")
	_expect(p.to_dict() == before, "Recording never modifies the character")
	Chronicle.record(restored, p, EVASION, true)
	Chronicle.record(restored, p, {"damage_taken": 20})
	_expect(restored.streak == 0 and restored.best_streak == 2 and restored.flawless == 1,
		"Defeat ends the streak but preserves best and flawless wins")
	p.god_king_kills = 5
	p.bloodline = 12
	p.castle_state.defeated_rooms = ["enc_entry_guard", "gate_entry"]
	p.level = 10
	var legacy := {}
	var preview := Chronicle.counters(legacy, p)
	_expect(preview.level == 10 and preview.owned == 5 and preview.wins == 0 and legacy.is_empty(),
		"An untouched journal previews real growth without backfilling combat")
	var names := Chronicle.record(legacy, p)
	_expect(legacy.wins == 0 and legacy.losses == 0 and legacy.damage_dealt == 0
		and names.size() == 2 and legacy.level == 10, "An older character supplies facts, not inferred battles")

func _bad_data() -> void:
	var p := EBProgression.new()
	p.castle_state.opened_chests = ["first", "first", 3, null, ""]
	p.castle_state.picked_loot = "bad"
	p.mastered_items = {"unknown": true, "wpn_oathborn": "true"}
	var book := {"wins": -10, "losses": true, "streak": "3", "best_streak": NAN, "damage_dealt": INF,
		"blocks": 1.2, "huge_hits": [], "physical_dealt": {}, "gold": 1e30, "life_stolen": null}
	var invalid := {"damage_taken": -1, "stabs": 3.5, "parries": "20", "dodges": {}, "blocks": INF, "extra": 1}
	_expect(Chronicle.record(book, p, invalid, true).is_empty() and book.wins == 0 and book.losses == 0,
		"Unknown or entirely malformed telemetry cannot create a fight")
	_expect(book.chests == 1 and book.pickups == 0 and book.mastered == 0 and book.gold == p.gold,
		"Invalid, duplicate or stale character facts do not inflate progress")
	_expect(book.values().all(func(value): return value is int and value >= 0), "Journal repairs known counters")
	Chronicle.record(book, p, {"stabs": 1.0, "damage_taken": false, "shield_broken": 1, "wins": 99}, true)
	_expect(book.stabs == 1 and book.wins == 1 and book.shield_breaks == 0 and book.flawless == 0
		and book.clean_parries == 0 and book.elemental_taken == 0, "No forged totals or inferred zero-damage win")
	book.damage_dealt = Chronicle.MAX_COUNT - 1
	Chronicle.record(book, p, {"damage_dealt": 100})
	_expect(book.damage_dealt == Chronicle.MAX_COUNT, "Totals saturate without overflowing")

func _single_battle_goals() -> void:
	var book := {}
	var p := EBProgression.new()
	Chronicle.record(book, p, {"damage_taken": 0, "parries": 1, "blocks": 0, "dodges": 3,
		"clashes_won": 1, "stabs": 1, "mega_hits": 1, "spells_cast": 1}, true)
	Chronicle.record(book, p, {"damage_taken": 0, "parries": 0, "blocks": 1, "dodges": 3,
		"stabs": 1, "huge_hits": 1, "ultra_hits": 1, "supers_used": 1}, true)
	_expect(book.clash_stabs == 0 and book.footwork == 0 and book.three_combos == 0
		and book.both_charges == 0 and book.guard_styles == 2, "Do not combine conditions from different duels")
	var secret_count := 0
	for entry in Chronicle.entries(book):
		if entry.hidden:
			secret_count += 1
			_expect(not entry.earned and entry.title == "隐藏战绩" and entry.condition.begins_with("线索：")
				and entry.target == 0 and entry.progress == 0, "A locked secret reveals only its clue")
	_expect(secret_count == 7, "Exactly seven secrets")

func _all_goals() -> Dictionary:
	# Drive the full catalog through the public recorder, not a pre-filled journal.
	var p := EBProgression.new()
	p.gold = 1000000
	var book := {}
	var titles := Chronicle.record(book, p, {"damage_taken": 100})
	for id in p.owned_items:
		_expect(p.instant_master_item(id), "Master starter " + id)
	p.castle_state.opened_chests = ["chest_entry_tree", "chest_court_side", "chest_balcony1", "chest_balcony2", "chest_elevator"]
	p.castle_state.picked_loot = ["gold_entry_1", "pot_entry_1", "gold_court_1", "gold_bridge_1", "pot_bridge_1"]
	titles.append_array(Chronicle.record(book, p))
	_expect(book.old_friends == 0 and book.wins == 0 and book.chests == 5 and book.pickups == 5,
		"Growth-only events cannot claim a kit victory")
	for i in 5:
		titles.append_array(Chronicle.record(book, p, EVASION, true))
	_expect(book.old_friends == 1 and book.footwork == 1 and book.flawless == 5, "Starter and footwork wins")
	var kit := ["wpn_ember", "shd_osseous", "hlm_mana_crown", "arm_bronze", "rng_elements"]
	for id in kit + ["wpn_frostbite", "wpn_viper_fang", "wpn_broad_mace", "shd_grummun", "wpn_blood_drinker"]:
		_expect(p.buy_item(id) and p.instant_master_item(id), "Obtain and master store item " + id)
	for id in kit:
		_expect(p.equip_item(id), "Equip " + id)
	_expect(p.allocate_stats({"health": 5, "attack": 4, "shield": 8, "magic": 1}), "Use actual earned points")
	titles.append_array(Chronicle.record(book, p))
	_expect(book.points == 18 and book.breadth == 4 and book.focus == 8 and book.max_hp == 1500
		and book.attack == 40 and book.shield == 30 and book.magic == p.get_effective_stats().magic,
		"Committed points and equipment are measured separately")
	_expect(book.owned == 15 and book.mastered == 15 and book.mastered_weapons == 6
		and book.mastered_kit == 5 and book.replaced == 5 and book.weapon_elements == 4
		and book.spells == 3 and book.resists == 2, "Unique item, element and mastery counts")
	var elemental := BATTLE.duplicate()
	elemental.life_stolen = 0
	titles.append_array(Chronicle.record(book, p, elemental, true))
	_expect(book.attuned == 1 and book.life_stolen == 0, "Matching fire gear on a winning hit")
	_expect(p.equip_item("wpn_blood_drinker"), "Use a drain weapon")
	for i in 44:
		titles.append_array(Chronicle.record(book, p, BATTLE, true))
	_expect(p.equip_item("wpn_broad_mace") and p.equip_item("shd_grummun"), "Combine three distinct bonuses")
	titles.append_array(Chronicle.record(book, p))
	_expect(book.wins == 50 and book.best_streak == 50 and book.bonuses == 3, "Totals survive changes of kit")
	var entries := Chronicle.entries(book)
	_expect(entries.size() == 64 and titles.size() == 64, "All 64 awards announced exactly once")
	for entry in entries:
		_expect(entry.earned and entry.progress == entry.target and entry.target > 0
			and not entry.condition.begins_with("线索：") and titles.count(entry.title) == 1,
			"Unique title, complete progress and revealed condition: " + entry.title)
	var snapshot := book.duplicate()
	_expect(p.sell_item("wpn_frostbite") and p.redistribute_stats(), "Sell and refund")
	p.reset_castle_run()
	_expect(Chronicle.record(book, p).is_empty() and book == snapshot, "Sales, refunds and new runs preserve records")
	return book

func _touch(point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = down
	root.push_input(event, true)

func _tap(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_touch(point, true)
	_touch(point, false)

func _visible(page: Page) -> int:
	return page.rows.filter(func(row): return row.is_visible_in_tree()).size()

func _page(full: Dictionary) -> void:
	var menu := EBArmoryMenu.new()
	menu.theme = Theme.new()
	menu.theme.default_font = load("res://assets/ui/citadel-sc.ttf")
	root.add_child(menu)
	menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
	menu.show()
	var host := VBoxContainer.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu._page_host.add_child(host)
	var page := Page.new()
	host.add_child(page)
	var p := EBProgression.new()
	var before := p.to_dict().duplicate(true)
	var book := {}
	page.setup(menu, p, book)
	for area in [Vector2(1440, 1080), Vector2(2340, 1080), Vector2(1280, 720), Vector2(1780, 1040), Vector2(1920, 1080)]:
		menu.size = area
		await process_frame
		await process_frame
		var bounds := menu._page_host.get_global_rect().grow(1)
		var viewport := page.scroll.get_global_rect().grow(1)
		var outside := PackedStringArray()
		for control: Control in page.find_children("*", "Control", true, false):
			if not control.is_visible_in_tree():
				continue
			var rect := control.get_global_rect()
			if page.scroll.is_ancestor_of(control):
				if rect.position.x < viewport.position.x or rect.end.x > viewport.end.x:
					outside.append(control.name)
			elif not bounds.encloses(rect):
				outside.append(control.name)
		_expect(menu.size == area and outside.is_empty() and menu.get_global_rect().grow(1).encloses(bounds),
			"Controls stay below tabs and within %s: %s" % [area, outside])
	_expect(_visible(page) == 64 and page.categories.size() == 8, "All categories and targets on an empty book")
	_tap(page.filters[2])
	await process_frame
	_expect(page.empty.is_visible_in_tree() and _visible(page) == 0, "No earned entries on a new character")
	_tap(page.filters[1])
	_tap(page.categories["隐藏"])
	await process_frame
	_expect(_visible(page) == 7 and page.filters[1].button_pressed, "Category and state filters intersect")
	_expect(book.is_empty() and p.to_dict() == before, "Browsing even an empty journal never writes to it")
	Chronicle.record(book, p, {"damage_taken": 30, "damage_dealt": 220}, true)
	var snapshot := book.duplicate()
	page.setup(menu, p, book)
	await process_frame
	await process_frame
	var meter := page.rows[1].find_children("*", "ColorRect", true, false)
	_expect(meter.size() == 2 and meter[0].size.x > 0 and is_equal_approx(meter[1].size.x, meter[0].size.x / 10.0),
		"One victory fills one tenth of the ten-win meter")
	var point := page.scroll.get_global_rect().get_center()
	_touch(point, true)
	var drag := InputEventScreenDrag.new()
	drag.position = point + Vector2.UP * 180
	root.push_input(drag, true)
	_touch(drag.position, false)
	_expect(page.scroll.scroll_vertical > 100, "Touch drag scrolls the long list")
	_tap(page.filters[1])
	await process_frame
	_expect(_visible(page) == 63 and page.scroll.scroll_vertical == 0, "Show only omissions and reset scroll")
	_tap(page.filters[2])
	await process_frame
	_expect(_visible(page) == 1 and page.rows[0].visible and not page.empty.visible, "Only one earned target")
	_tap(page.categories["守势"])
	_expect(page.empty.visible and not page.scroll.visible, "Empty subgroup does not retain the last rows")
	_expect(book == snapshot and p.to_dict() == before, "Filtering, scrolling and switching categories are read-only")
	page.setup(menu, p, full)
	await process_frame
	await process_frame
	_tap(page.categories["隐藏"])
	_tap(page.filters[2])
	_expect(_visible(page) == 7, "Revealed secrets remain in the hidden category")
	_tap(page.filters[1])
	_expect(page.empty.visible and page.empty.text.contains("全部获得"), "Completion empty state")
	menu.free()
