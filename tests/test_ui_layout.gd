extends "res://tests/test_play_loop.gd"

## Inspect the actual theme, containers and input paths. No player files.
const UI := preload("res://src/ui/citadel_style.gd")
const Guide := preload("res://src/ui/field_guide.gd")
const Opponent := preload("res://src/ui/enemy_preview_3d.gd")
const D := EBTypes.Dir8
const SIZES := [Vector2(1920, 1080), Vector2(1920, 1440), Vector2(2340, 1080), Vector2(1280, 720)]

var menu: EBArmoryMenu

func _run() -> void:
	await _start()
	game.set_physics_process(false)
	menu = game.hud.armory_menu
	await _controls()
	await _layouts()
	menu.hide()
	await _duel_readout()
	game.free()
	await process_frame
	print("Native UI: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)

func _settle() -> void:
	for i in 3:
		await process_frame

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func _click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	var hover := InputEventMouseMotion.new()
	hover.position = point
	root.push_input(hover, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		root.push_input(click, true)

func _controls() -> void:
	var original := game.progression.to_dict().duplicate(true)
	_key(KEY_ESCAPE)
	await _settle()
	if not _check(menu.visible and menu._active_tab == "character", "Esc opens equipment"):
		menu.open_menu(game.progression, game._settings)
		await _settle()
	_check(menu._slots.vertical and menu._slots.get_child_count() == 5 and not menu._filter_row.visible,
		"A new wardrobe shows the five worn items without listing the same sword twice")
	_key(KEY_TAB)
	var focus := root.gui_get_focus_owner()
	_check(focus == menu._tab_btns.character, "Tab enters the active page, not the hidden world controls")
	_key(KEY_TAB)
	_check(menu._tab_btns.store.has_focus(), "The next Tab traverses the normal focus order")
	_click(menu._tab_btns.store)
	await _settle()
	_check(menu._active_tab == "store" and menu._tab_btns.store.button_pressed, "Mouse selects the shop tab")
	var shelf: EBArmoryMenu.GearList = menu._store_lists[EBTypes.EquipSlot.WEAPON]
	var grid := shelf.column as GridContainer
	var first: Button = shelf.buttons.wpn_rusted_blade
	var second: Button = shelf.buttons.wpn_iron_claw
	_check(not menu._slots.vertical and grid.columns == 3 and first.position.y == second.position.y
		and first.get_rect().end.x < second.position.x, "One independent hit target per gallery silhouette")
	_tap(second)
	_tap(menu._format)
	await _settle()
	_check(grid.columns == 1 and first.position.y < second.position.y and menu._selected_store_id == "wpn_iron_claw"
		and second.button_pressed and menu._store_preview._id == "wpn_iron_claw", "Text view keeps the selected model and button")
	_click(menu._format)
	await _settle()
	_check(grid.columns == 3 and menu._selected_store_id == "wpn_iron_claw" and second.button_pressed,
		"Return to the gallery without reselecting or buying")
	_tap(menu._filter_buttons[1])
	await _settle()
	_check(menu._empty_choice.is_visible_in_tree() and "10 G" in menu._empty.text
		and not menu._store_actions.is_visible_in_tree(), "Fresh character: 10 G short, no stale trade")
	_tap(menu._empty_choice)
	await _settle()
	_check(menu._selected_store_id == "wpn_rusted_blade" and menu._mode_buttons["try"].button_pressed
		and menu._filter_buttons[0].button_pressed and menu._store_equip.disabled, "Empty result leads to a real, unpaid preview")
	_click(menu._store_equip)
	var preview := menu._char_preview
	preview.grab_focus()
	var initial := preview._turntable.rotation.y
	_key(KEY_RIGHT)
	_check(preview._turntable.rotation.y > initial and not preview._auto_spin, "Keyboard turns the focused model")
	_key(KEY_LEFT)
	_check(is_equal_approx(preview._turntable.rotation.y, initial), "The opposite key restores the initial angle")
	var width := preview.size.x
	_tap(menu._full_view)
	await _settle()
	_check(menu._expanded and not menu._nav.visible and not menu._list_pane.visible
		and not menu._store_actions.is_visible_in_tree() and preview.size.x > 1.8 * width,
		"Inspection expands the same viewport, with no shop controls underneath")
	preview.grab_focus()
	_key(KEY_RIGHT)
	var facing := preview._turntable.rotation.y
	_key(KEY_ESCAPE)
	await _settle()
	_check(menu.is_visible_in_tree() and not menu._expanded and menu._nav.visible
		and menu._selected_store_id == "wpn_rusted_blade" and menu._store_actions.is_visible_in_tree()
		and is_equal_approx(facing, preview._turntable.rotation.y), "Esc exits only inspection and keeps yaw and SKU")
	_click(menu._full_view)
	await _settle()
	_tap(menu._full_view)
	await _settle()
	_check(not menu._expanded and menu._list_pane.visible and menu._store_equip.disabled,
		"Mouse and touch can enter and leave inspection without a keyboard")
	_check(game.progression.to_dict() == original and saves.writes.is_empty(), "Preview and disabled purchase never debit a slot")
	_tap(menu._tab_btns.options)
	await _settle()
	var toggle := menu._setting_buttons.large_dodge
	var enabled := toggle.button_pressed
	toggle.grab_focus()
	_key(KEY_ENTER)
	await _settle()
	_check(is_instance_valid(toggle) and toggle.has_focus() and toggle.button_pressed != enabled
		and toggle.button_pressed == game.progression.preferences.large_dodge, "A saved toggle keeps keyboard focus and reports its value")
	var volume: Button = menu._levels.effects[50]
	_click(volume)
	_click(volume)
	_check(volume.button_pressed and not menu._levels.effects[100].button_pressed
		and game.progression.preferences.effects == 50 and saves.writes.size() == 2,
		"Clicking the active sound level again neither clears it nor saves twice")
	_tap(menu._setting_buttons.camera_shake)
	_tap(menu._setting_buttons.blood)
	var settings := saves.load_slot(game._active_slot).preferences
	game.cam_director.strike_kick(1.0, Vector2.RIGHT)
	_check(not settings.camera_shake and not settings.blood and not game.vfx.blood_enabled
		and game.cam_director._contact_zoom == 0.0 and game.cam_director.camera.h_offset == 0.0,
		"The slot remembers both switches, with no strike zoom or kick when shake is off")
	_click(menu._setting_buttons.camera_shake)
	_check(game.cam_director.shake_enabled and not game.vfx.blood_enabled, "Shake and blood are independent")
	_click(menu._setting_buttons.blood)
	_check(game.vfx.blood_enabled, "Restore fallback and equipped-character effects")
	var cinema := menu._setting_buttons.cinematic_camera
	_click(cinema)
	_check(not saves.load_slot(game._active_slot).preferences.cinematic_camera and not game.cam_director.cinematic_camera
		and game.cam_director.shake_enabled, "The close-up preference saves independently of impact shake")
	_tap(cinema)
	_check(game.cam_director.cinematic_camera and cinema.button_pressed, "Touch re-enables action shots")
	_key(KEY_ESCAPE)
	_check(not menu.visible and game._can_explore(), "Esc returns controls to exploration")
	var hud := game.hud
	var foe: Dictionary = game.castle.encounter_snapshot().inferno_paladin.enemy
	hud.show_scout_info(foe, game.progression)
	_check(foe.weapon_profile.name_zh in hud._scout_body.text
		and Main.Affinity.physical_range(game.progression.get_effective_stats(), foe) in hud._scout_matchup.text,
		"Scouting shows the real blade and the damage range against this loadout")
	_key(KEY_TAB)
	_check(hud._scout_inspect.has_focus() and not hud._btn_pause.is_visible_in_tree(), "Scouting focuses the move viewer")
	hud._scout_panel.hide()
	hud.set_combat_pause_visible(true)
	paused = true
	_key(KEY_TAB)
	_check(hud._cp_resume.has_focus(), "While paused, Tab starts on resume")
	paused = false
	hud.set_combat_pause_visible(false)

func _overflows(page: Control) -> PackedStringArray:
	var outside := PackedStringArray()
	var frame := menu.get_global_rect().grow(2)
	for control: Control in page.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree() or not (control is Label or control is BaseButton):
			continue
		var rect := control.get_global_rect()
		var scrolling := false
		var parent := control.get_parent()
		while parent and parent != page:
			if parent is ScrollContainer:
				scrolling = true
				break
			parent = parent.get_parent()
		# Off-screen rows are normal, but their contents must fit horizontally.
		var bad := rect.position.x < frame.position.x or rect.end.x > frame.end.x \
			or (not scrolling and not frame.encloses(rect))
		if control is Label:
			bad = bad or not control.get_parent().get_global_rect().grow(2).encloses(rect)
			if control.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
				var font := control.get_theme_font(&"font")
				var px := control.get_theme_font_size(&"font_size")
				bad = bad or font.get_string_size(control.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > control.size.x + 1
		if bad and not outside.has(control.text):
			outside.append(control.text)
	return outside

func _on_stone(view: Opponent) -> bool:
	# Compare the actual projected contact with the full-screen painting,
	# not just the local preview. The paving starts at 76% of the screen.
	var floor_px := view._cam.unproject_position(view._plinth.global_position).y
	var rect := view.get_global_rect()
	var y := rect.position.y + rect.size.y * floor_px / view._viewport.size.y
	var fraction := (y - menu.global_position.y) / menu.get_global_rect().size.y
	return fraction >= 0.765 and fraction <= 0.94

func _layouts() -> void:
	var profile := EBProgression.new()
	profile.slot_name = "云间走笔刻下十二字的名字"
	profile.level = 126
	profile.skill_points = 123
	profile.gold = 9999999
	profile.buy_item("wpn_ember")
	profile.equip_item("wpn_ember")
	profile.buy_item("rng_elements")
	profile.equip_item("rng_elements")
	var original := profile.to_dict().duplicate(true)
	menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
	menu.open_menu(profile, {}, "store")
	_check(menu._readout.title.get_theme_font("font").get_font_name() == "Citadel Serif SC"
		and menu._readout.mastery.get_theme_font("font").get_font_name() == "Citadel UI SC", "Bundled heading and body faces")
	var longest := {}
	for item in EBItemCatalog.all_items().values():
		if not longest.has(item.slot) or item.name_zh.length() > longest[item.slot].name_zh.length():
			longest[item.slot] = item
	for area in SIZES:
		menu.size = area
		for item in longest.values():
			menu.preview_alternative(item.id)
			await _settle()
			var outside := _overflows(menu._frame)
			_check(outside.is_empty(), "%s %s: clipped controls %s" % [area, item.id, outside])
		menu.preview_alternative("wpn_crusher_mace")
		await _settle()
		var text := menu._readout.effects.get_parsed_text()
		_check("获得" in text and "失去" in text and menu._readout.effects.get_content_height() <= menu._readout.effects.size.y + 1
			and menu._store_equip.theme_type_variation == UI.PRIMARY, "Visible gain, loss and primary action at %s" % area)
		var report := menu._readout
		_check(report.rows.attack[0].is_visible_in_tree() and not report.rows.max_hp[0].is_visible_in_tree()
			and report._values.max_hp.text == str(profile.get_max_hp()) and report._values.attack.text == report.rows.attack[2].text,
			"Unchanged totals remain visible without duplicate comparison rows at %s" % area)
		menu.preview_alternative("rng_thorne")
		await _settle()
		menu._toggle_format()
		await _settle()
		var shelf: EBArmoryMenu.GearList = menu._store_lists[EBTypes.EquipSlot.RING]
		var selected: Button = shelf.buttons.rng_thorne
		_check(shelf.get_global_rect().grow(1.0).encloses(selected.get_global_rect()) and selected.button_pressed
			and not menu._price.get_global_rect().intersects(menu._quote.get_global_rect()) and _overflows(menu._frame).is_empty(),
			"Reflow reveals a distant selection and fits a seven-digit quote at %s" % area)
		menu._toggle_format()
		menu.preview_alternative("wpn_winged_lance")
		await _settle()
		var actor := menu._char_preview
		var fits := actor._rig.armory_stance and not game.player_rig.armory_stance
		var yaw := actor._turntable.rotation.y
		for i in 24:
			actor._turntable.rotation.y = yaw + TAU * i / 24
			for socket in [actor._rig.blade_tip, actor._rig.socket_helmet, actor._rig.socket_shield_l]:
				fits = fits and actor._cam.is_position_in_frustum(socket.global_position)
		actor._turntable.rotation.y = yaw
		_check(fits, "Private portrait pose and lance tip stay framed for a full rotation at %s" % area)
		for key in ["stats", "codex", "trial", "journal", "journey", "guide", "options"]:
			menu._change_tab(key)
			await _settle()
			if key == "codex":
				var book := menu._codex
				book.select_enemy("assassin", true)
				var move: Dictionary = book.moves.back()
				book.strikes.back().pressed.emit()
				book.preview._process(move.windup + move.active * 0.5)
				book.preview._process(move.active * 0.5 + move.recovery + EBEnemyCatalog.Motion.RECOIL + 0.05)
				_check(book.preview._opening.visible and _on_stone(book.preview),
					"The assassin stays on the road when a wide move exposes the stab target at %s" % area)
				menu._codex.select_enemy("inferno_paladin", true)
				menu._codex.practice.button_pressed = true
				await _settle()
			elif key == "trial":
				_check(_on_stone(menu._trial_page._preview), "The narrow trial preview reaches the road at %s" % area)
			elif key == "guide":
				menu._other_page.get_child(0)._open("反击与连招")
				await _settle()
			elif key == "journey":
				var road := menu._other_page.get_child(0)
				_check(_overflows(menu._frame).is_empty() and road._choices.plus.disabled, "A new character sees the route and the NG+ lock")
				road._choices.shadow.pressed.emit()
				await _settle()
			var outside := _overflows(menu._frame)
			_check(outside.is_empty(), "%s %s: clipped controls %s" % [area, key, outside])
	_check(profile.to_dict() == original, "Opening every menu leaves the profile unchanged")

func _duel_readout() -> void:
	var hud := game.hud
	var atlas_ok := true
	for index in EBIbIconButton.Relief.values():
		var image := EBIbIconButton.relief(index)
		atlas_ok = atlas_ok and Rect2(Vector2.ZERO, image.atlas.get_size()).encloses(image.region)
	_check(atlas_ok, "Each battle relief fits its imported atlas")
	var combat := EBCombatEngine.new()
	combat.enemy = {"name_zh": "炼狱圣骑", "level": 9999}
	combat.enemy_max_hp = 125000
	combat.enemy_hp = combat.enemy_max_hp
	combat.player_max_hp = 5000
	combat.player_hp = combat.player_max_hp
	combat._enter_break(EBTypes.BreakKind.PARRY)
	hud.set_mode_combat(true)
	hud.update_combat_status(combat, game.progression)
	await _settle()
	for strip in [hud._player_frame, hud._enemy_frame]:
		_check(not strip.caption.get_global_rect().intersects(strip.value.get_global_rect())
			and not strip.value.get_global_rect().intersects(strip.fill.get_global_rect()),
			"Health, name and number have distinct bounds")
	var shield := hud.get_shield_rect()
	combat.player_shield_hp -= 1
	combat.player_hp -= 150
	combat.enemy_hp -= 200
	hud.update_combat_status(combat, game.progression, {"damage": 200})
	_check(hud._player_frame.loss.size.x > hud._player_frame.fill.size.x and hud._e_hp_loss.size.x == 0
		and hud._e_hp_lbl.text == "125000 / 125000", "A pending cut cannot paint enemy loss early")
	_check(hud._btn_shield._contact > 0.0 and hud.get_shield_rect() == shield, "Wear moves only the shield artwork")
	hud.update_combat_health(combat)
	_check(hud._e_hp_loss.size.x > hud._e_hp_fill.size.x and is_equal_approx(hud._e_hp_loss.get_rect().end.x,
		hud._e_hp_fill.get_rect().end.x), "Enemy loss and fill share the right endpoint")
	combat.phase_timer = 1.5
	for combo in Guide.EXAMPLES:
		combat.combo_tracker.reset()
		for direction in Guide.EXAMPLES[combo]:
			combat.combo_tracker.push_slash(direction)
			hud.update_combat_status(combat, game.progression)
		_check(combat.combo_tracker.history.is_empty() and hud._counter_steps._directions == Guide.EXAMPLES[combo]
			and hud._counter_steps.is_visible_in_tree(), "Actual completed stroke sequence: " + combo)
	_check(is_equal_approx(hud._counter_time.anchor_left, 0.5), "The parry timer is half spent")
	combat.combo_tracker.push_slash(D.DOWN_LEFT)
	hud.update_combat_status(combat, game.progression)
	_check(hud._counter_steps._directions == [D.DOWN_LEFT], "New input retires the previous finisher")
	hud.set_cutscene_active(true)
	_check(not hud._counter_rail.visible and not hud._counter_steps.visible and hud._e_hp_loss.size.x == 0,
		"No obsolete prompt or damage survives a cutaway")
