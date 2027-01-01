extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://tests/test_ui_audio.gd
## No main scene or save manager. Check the imported PCM and the actual HUD.
const Synth := preload("res://src/audio/sfx_synth.gd")
const UI := preload("res://src/ui/citadel_style.gd")
const CUES := ["focus", "tap", "back", "select", "page", "confirm", "buy", "sell",
	"buy_equip", "equip", "mastery", "deny", "open", "travel_start", "travel_arrive"]
var sfx: Synth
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
	seed(795134)
	var expected := randi()
	seed(795134)
	sfx = Synth.new()
	root.add_child(sfx)
	_test_bank()
	if failed == 0:
		_test_routing()
		_expect(randi() == expected, "UI setup, playback and take selection leave game RNG untouched")
		await _test_binding()
		await _test_hud()
		await _test_levels()
	sfx.free()
	await process_frame
	print("UI audio: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)

func _current() -> String:
	return sfx._ui.stream.resource_name if sfx._ui.stream else ""

func _mono(clip: AudioStreamWAV) -> PackedFloat32Array:
	var data := clip.data
	var samples := PackedFloat32Array()
	samples.resize(data.size() / 4)
	var mid := 0.0
	var side := 0.0
	var peak := 0.0
	for i in samples.size():
		var a := data.decode_s16(i * 4) / 32768.0
		var b := data.decode_s16(i * 4 + 2) / 32768.0
		samples[i] = (a + b) * .5
		mid += (a + b) * (a + b)
		side += (a - b) * (a - b)
		peak = maxf(peak, maxf(absf(a), absf(b)))
	_expect(data.decode_u32(0) == 0 and data.decode_u32(data.size() - 4) == 0
		and peak > .035 and peak < .5 and side > mid * .0001 and side < mid * .10,
		"Taper, headroom and centred attack with stereo reflections: " + clip.resource_name)
	return samples

func _rms(x: PackedFloat32Array, start_ms: int, end_ms: int) -> float:
	var power := 0.0
	for i in range(48 * start_ms, 48 * end_ms):
		power += x[i] * x[i]
	return sqrt(power / (48 * (end_ms - start_ms)))

func _test_bank() -> void:
	var unique := {}
	var mono := {}
	var bytes := 0
	for cue in CUES:
		var takes: Array = sfx._ui._bank.takes.get(cue, [])
		_expect(not takes.is_empty(), "Missing UI cue: " + cue)
		if takes.is_empty():
			return
		for clip: AudioStreamWAV in takes:
			_expect(clip.mix_rate == 48000 and clip.stereo and clip.format == AudioStreamWAV.FORMAT_16_BITS
				and clip.get_length() < .56 and clip.loop_mode == AudioStreamWAV.LOOP_DISABLED,
				"Short stereo PCM: " + cue)
			unique[hash(clip.data)] = true
			bytes += clip.data.size()
			mono[cue] = _mono(clip)
	_expect(unique.size() == 24 and bytes < 1200000, "Distinct takes in a compact bank")
	_expect(_rms(mono.focus, 0, 18) < .6 * _rms(mono.tap, 0, 18), "Focus stays below a committed tap")
	_expect(_rms(mono.buy, 190, 235) > 2 * _rms(mono.sell, 190, 235), "Coins ring out on buy but land in a purse on sell")
	_expect(_rms(mono.equip, 65, 94) > 2 * _rms(mono.equip, 5, 34)
		and _rms(mono.buy_equip, 190, 220) > 4 * _rms(mono.equip, 190, 220), "Buckle catches after sliding, later on purchase")
	_expect(_rms(mono.mastery, 135, 182) > 5 * _rms(mono.deny, 135, 182), "Mastery rings while the locked bolt stops dry")
	_expect(_rms(mono.travel_start, 246, 313) > 3 * _rms(mono.travel_arrive, 246, 313), "Travel gust rises on departure and recedes on arrival")
	print("UI bank: %d cues, %d takes, %d PCM bytes" % [mono.size(), unique.size(), bytes])

func _test_routing() -> void:
	var rng := sfx._rng.state
	for cue: String in CUES:
		sfx._ui._clear()
		sfx.play_ui(cue)
		_expect(_current() == cue and sfx._ui.playing, "Direct playback: " + cue)
	sfx._ui._clear()
	sfx.play_ui("select")
	var first := sfx._ui.stream
	for i in 20:
		sfx.play_ui("select")
		sfx.play_ui("tap")
		sfx.play_ui("focus")
	_expect(sfx._ui.stream == first and sfx._ui.max_polyphony == 1, "A burst of navigation doesn't stack or rotate takes")
	sfx._ui._clear()
	sfx.play_ui("select")
	_expect(sfx._ui.stream != first, "Separate selections use a different take")
	sfx.play_ui("deny")
	sfx.play_ui("focus")
	sfx.play_ui("unknown")
	_expect(_current() == "deny", "Result preempts a selection and survives incidental focus")
	_expect(sfx._players.size() == 12 and sfx._next_player == 0 and sfx._bank._turn.is_empty()
		and sfx._rng.state == rng and sfx._duck_db == 0, "Duel pool, takes, scatter and ducking are untouched")

func _test_binding() -> void:
	var panel := Control.new()
	var early := UI.button("First", Vector2.ONE, UI.PRIMARY)
	early.pressed.connect(sfx.play_ui.bind("buy"))
	panel.add_child(early)
	root.add_child(panel)
	sfx.bind_ui(panel)
	sfx.bind_ui(panel)
	var page := VBoxContainer.new()
	var late := Button.new()
	page.add_child(late)
	panel.add_child(page)
	late.pressed.connect(sfx.play_ui.bind("deny"))
	for button: Button in [early, late]:
		sfx._ui._clear()
		button.pressed.emit()
		var playback := sfx._ui.get_stream_playback()
		await process_frame
		_expect(_current() == ("buy" if button == early else "deny") and playback == sfx._ui.get_stream_playback(),
			"One explicit result, whichever listener runs first")
	_expect(early.pressed.get_connections().size() == 2 and late.pressed.get_connections().size() == 2,
		"Idempotent binding of existing controls and late subtrees")
	var option := OptionButton.new()
	page.add_child(option)
	option.add_item("A")
	option.add_item("B")
	sfx._ui._clear()
	option.select(1)
	await process_frame
	_expect(_current().is_empty(), "Programmatic option refresh is silent")
	option.item_selected.emit(0)
	await process_frame
	_expect(_current() == "select", "An option picked by the player is audible")
	sfx._ui._clear()
	var plain := Button.new()
	page.add_child(plain)
	plain.focus_entered.emit()
	plain.button_down.emit()
	await process_frame
	_expect(_current().is_empty(), "Press focus does not click before release")
	plain.pressed.emit()
	await process_frame
	_expect(_current() == "tap", "Generic late button taps once")
	sfx._ui._clear()
	plain.disabled = true
	plain.mouse_entered.emit()
	plain.pressed.emit()
	await process_frame
	_expect(_current().is_empty(), "Disabled controls cannot sound successful")
	panel.free()

func _test_hud() -> void:
	var hud := EBGameHud.new()
	root.add_child(hud)
	sfx.bind_ui(hud)
	sfx._ui._clear()
	for icon in [hud._btn_dodge_l, hud._btn_shield, hud._btn_super, hud._btn_magic, hud._btn_clash, hud._btn_stab]:
		icon.icon_pressed.emit()
	await process_frame
	_expect(_current().is_empty(), "Live combat controls never enter the menu voice")
	hud._btn_pause.icon_pressed.emit()
	await process_frame
	_expect(_current() == "open", "Pause icon opens a menu")
	var profile := EBProgression.new()
	profile.gold = 2000000
	var menu := hud.armory_menu
	menu.open_menu(profile, {}, "options")
	sfx._ui._clear()
	menu._tab_btns.store.grab_focus()
	await process_frame
	_expect(_current() == "focus", "Keyboard focus has a quiet detent")
	sfx._ui._clear()
	menu._tab_btns.store.pressed.emit()
	await process_frame
	_expect(_current() == "page", "Workshop tab turns a page")
	sfx._ui._clear()
	var shelf: EBArmoryMenu.GearList = menu._store_lists[EBTypes.EquipSlot.WEAPON]
	shelf.buttons[menu._selected_store_id].pressed.emit()
	await process_frame
	_expect(_current() == "select", "The touch list's dynamically created tile is audible")
	sfx._ui._clear()
	menu.buy_requested.connect(func(_id: String, _wear: bool): sfx.play_ui("buy"))
	menu._store_buy.pressed.emit()
	await process_frame
	_expect(_current() == "buy", "Shop result supersedes the button")
	menu.hide()
	sfx._ui._clear()
	paused = true
	hud._cp_resume.pressed.emit()
	await process_frame
	_expect(_current() == "back" and sfx._ui.can_process() and not sfx._ui.stream_paused,
		"Menu works during a paused duel")
	paused = false
	hud.free()

func _test_levels() -> void:
	sfx.set_levels(0, 40, 0)
	sfx.play_ui("mastery")
	_expect(sfx._ui.playing and is_equal_approx(sfx._ui.volume_db, linear_to_db(.4)), "Effects only")
	sfx.set_levels(100, 65, 100)
	_expect(is_equal_approx(sfx._ui.volume_db, linear_to_db(.65)), "Gain changes during the tail")
	sfx.set_levels(100, 0, 100)
	sfx.play_ui("sell")
	_expect(not sfx._ui.playing, "Zero effects stops current and future UI sounds")
	sfx.muted = true
	sfx.set_levels(100, 100, 100)
	sfx.play_ui("travel_start")
	_expect(not sfx._ui.playing, "Changing levels cannot bypass global mute")
	sfx.muted = false
	sfx.play_ui("travel_arrive")
	_expect(_current() == "travel_arrive" and sfx._ui.playing, "The next cue after unmute is audible")
	await sfx.drain_for_close()
	_expect(not sfx._ui.playing and sfx._ui.stream == null, "Shutdown drains UI along with the existing pool")
