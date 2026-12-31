extends "res://tests/test_play_loop.gd"

## Native inspection, --fixed-fps 60 --script res://tests/render_spells.gd
## -- /absolute/directory [tour] [motion] or -- /absolute/directory timing.
## The test save and encounters are
## staged; the pad, gestures, spell events, actors and camera run normally.
const P := EBTypes.SpellId
const RINGS := [
	"rng_elements", "rng_elements", "rng_elements", "rng_toxic_band",
	"rng_rusty", "rng_ward_ring", "rng_gridiron", "rng_shadow_band",
]
const TOUR := [
	"iron_golem", "feral_troll", "horned_guardian", "skeleton_knight",
	"assassin", "horned_guardian", "iron_warden", "inferno_paladin",
]
var output: String
var motion := false
var timing := false
var normal_move := {}
var captured := 0

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty() or not args[0].is_absolute_path():
		push_error("Expected a graphics device and -- /absolute/output/directory")
		quit(1)
		return
	output = args[0]
	motion = args.has("motion")
	timing = args.has("timing")
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	var p := EBProgression.new()
	p.bloodline = 3
	p.level = 9
	p.gold = 150000
	for item in ["wpn_ember", "shd_osseous", "arm_plate", "hlm_warden"] + RINGS:
		if not p.owned_items.has(item):
			_check(p.buy_item(item) and p.equip_item(item), "Fixture gear: " + item)
	p.current_hp = p.get_max_hp() - 240
	saves.save_slot(0, p)
	await _start()
	var opponents := {}
	for point in game.castle.interactables:
		if point.kind == EBInteractable.Kind.ENEMY:
			opponents[point.payload.enemy_id] = point
	for i in (2 if timing else RINGS.size()):
		if timing:
			game.combat._rng.seed = 204
		var foe: EBInteractable = opponents[TOUR[i] if args.has("tour") and not timing else "iron_guard"]
		_check(game.progression.equip_item(RINGS[i]), "Equip the real ring")
		game.player.global_position = foe.global_position + (Vector3.LEFT if foe.interact_id.begins_with("enc_balcony") else Vector3.BACK) * 2.6
		game._begin_duel(foe)
		if not _check(game._in_combat, "Could not stage " + foe.interact_id):
			break
		await _cast(i + P.FIRE)
		game._end_combat_to_explore()
		await process_frame
	game.free()
	await process_frame
	print("Spell replay: %d frames, %d failures" % [captured, failed])
	quit(0 if failed == 0 else 1)

func _cast(id: int) -> void:
	var c := game.combat
	# A damaged shield makes the amount repaired visible in the sample.
	if id == P.SHIELD:
		c.player_shield_hp -= 6
	for frame in 85:
		await process_frame
		if c.phase == Phase.ENEMY_WINDUP:
			break
	var points := game.rune_recognizer.guide_stroke(id)
	var center := root.get_visible_rect().get_center()
	_tap(game.hud._btn_magic)
	_check(c.magic_drawing and game.spell_fx._drawing, "Input reached the caster")
	_touch(center + points[0], true)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = center + points[0]
	for i in range(1, points.size()):
		var next := center + points[i]
		drag.relative = next - drag.position
		drag.position = next
		root.push_input(drag, true)
		if i % 3 == 0:
			await RenderingServer.frame_post_draw
			if not timing and ((motion and i % 6 == 3) or i == 57):
				_save(id, floori(i / 3.0))
	_touch(drag.position, false)
	_check(c.stats.spells_cast == 1 and not c.magic_drawing and c.move_resolved, "Gesture interrupted the windup")
	if timing:
		await _followup(id)
		return
	for frame in range(1, 57):
		await RenderingServer.frame_post_draw
		if frame == 2:
			_check(game.spell_fx.spell == id and not game.spell_fx._trace.is_empty(), "Release kept the user's stroke")
		if (motion and frame % 2 == 0) or (not motion and frame in [3, 9, 15, 25, 35, 44, 55]):
			_save(id, 21 + frame)
	_check(game.spell_fx.spell == P.NONE and not game.spell_fx._light.visible, "No lingering cast light into the next windup")

## Same ring, seed, enemy and interruption. Frame zero is the next windup,
## not the end of the spell animation. Let the blow actually land.
func _followup(id: int) -> void:
	var c := game.combat
	for frame in 60:
		await RenderingServer.frame_post_draw
		if c.phase == Phase.ENEMY_WINDUP:
			break
	if not _check(c.phase == Phase.ENEMY_WINDUP, "Expected the next attack"):
		return
	var move := c.current_move
	if id == P.FIRE:
		normal_move = move
	else:
		_check(move.kind == normal_move.kind and move.dir == normal_move.dir
			and is_equal_approx(move.windup, normal_move.windup / EBCombatEngine.CHILL_SPEED), "Same follow-up under chill")
	var initial_hp := c.player_hp
	var impact := -1
	for frame in 91:
		if frame > 0:
			await RenderingServer.frame_post_draw
		if impact < 0 and c.player_hp < initial_hp:
			impact = frame
		if frame % 2 == 0:
			_save(id, frame)
	var expected: float = move.windup + move.active * EBCombatEngine.IMPACT_FRACTION
	_check(impact > 0 and absf(impact / 60.0 - expected) <= 1.0 / 60, "Rendered damage frame matches the move")
	print("Spell %d, kind %d, direction %d: impact frame %d / 60 Hz (%.3f s expected)" % [id, move.kind, move.dir, impact, expected])

func _save(id: int, frame: int) -> void:
	var image := root.get_texture().get_image()
	var path := output.path_join("%d-%02d.png" % [id, frame])
	_check(image.save_png(path) == OK, path)
	captured += 1
