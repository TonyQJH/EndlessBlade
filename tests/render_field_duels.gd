extends "res://tests/test_veteran_run.gd"

const FitTest := preload("res://tests/test_equipment_fit.gd")

## Observe two complete seeded runs. Unlike render_m35, this never poses
## the actors or advances a separate clock. Read pixels after the normal
## render and let the shared touch driver continue without extra waits.
var output := ""
var captured := {}
var encounter := ""
var tick := 0
var contact := -1
var parry := -1

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty() or not args[0].is_absolute_path():
		push_error("A graphics device and -- /absolute/output/directory are required")
		quit(1)
		return
	output = args[0]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	for build: Dictionary in [LANCER, REAPER]:
		var bridge: bool = build == LANCER
		var result := await _play(bridge, build, SEEDS[0])
		_check(result.size() == (7 if bridge else 4), "Completed the observed route")
		game.free()
		await process_frame
	print("Metal: %d victories, %d saved frames, %d failures" % [wins, captured.size(), failed])
	quit(0 if failed == 0 else 1)

func _duel_at(point: EBInteractable, old: Dictionary, build: Dictionary) -> bool:
	encounter = ("lance-" if build == LANCER else "scythe-") + point.payload.enemy_id
	tick = 0
	contact = -1
	parry = -1
	RenderingServer.frame_post_draw.connect(_observe)
	var won := await super._duel_at(point, old, build)
	RenderingServer.frame_post_draw.disconnect(_observe)
	for label in ["ready", "rune", "guard", "contact", "release"]:
		_check(captured.has(encounter + "-" + label), encounter + " missing " + label)
	if game.combat.stats.parries:
		_check(captured.has(encounter + "-freeze") and captured.has(encounter + "-resume"),
			encounter + " did not capture both parry and release")
	return won

func _observe() -> void:
	tick += 1
	if not game._in_combat:
		return
	var c := game.combat
	if c.phase == Phase.NEUTRAL and c.battle_time > 0.72 and c.stats.spells_cast == 0:
		_save("ready")
	if c.magic_drawing and game.hud._rune_stroke.size() >= 12:
		_save("rune")
	if c.is_blocking and c.stats.blocks == 0:
		_save("guard")
	if c.stats.blocks > 0 and contact == -1:
		contact = tick
		var hero := game.player_rig
		var foe := game._active_enemy_rig
		var shield := hero.shield_contact()
		var point := Geometry3D.get_closest_point_to_segment(shield, FitTest._bind_start(foe), FitTest._bind_end(foe))
		var gap := shield.distance_to(point)
		print("%s guard: weapon axis to recoiling plate %.1f mm" % [encounter, gap * 1000])
		_check(gap < 0.06, encounter + ": blocked swing missed the raised plate")
		_check(hero._pose == "block_hit", encounter + " lost recoil on release")
		_save("contact")
	if contact != -1 and tick == contact + 9:
		_save("release")
	if c.stats.parries > 0 and parry == -1:
		parry = tick
		_save("parry")
	if parry != -1 and tick <= parry + 10 and game._impact_frozen and not captured.has(encounter + "-freeze"):
		var hero := game.player_rig
		var foe := game._active_enemy_rig
		var points := Geometry3D.get_closest_points_between_segments(
			FitTest._bind_start(hero), FitTest._bind_end(hero), FitTest._bind_start(foe), FitTest._bind_end(foe))
		var gap := points[0].distance_to(points[1])
		print("%s bind: %.2f mm" % [encounter, gap * 1000])
		_check(hero.binding_blades() and foe.binding_blades() and gap < 0.025, encounter + ": blades apart during hit stop")
		_save("freeze")
	if parry != -1 and tick == parry + 16:
		_save("resume")

func _save(label: String) -> void:
	var key := encounter + "-" + label
	if captured.has(key):
		return
	captured[key] = tick
	var image := root.get_texture().get_image()
	_check(image.save_png(output.path_join(key + ".png")) == OK, key)
	print("%s  frame=%d  t=%.3f  %s / %s  held=%s" % [key, tick, game.combat.battle_time,
		game.player_rig._pose, game._active_enemy_rig._pose, game._impact_frozen])
