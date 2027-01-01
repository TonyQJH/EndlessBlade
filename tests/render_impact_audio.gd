extends SceneTree

## Eight seconds through the real effects pool, without the score, dialogue
## or a save. Use a native viewport, --fixed-fps 60 and --write-movie.
const Hit := EBTypes.AttackKind
const E := EBTypes.Element
var sfx := EBSfxSynth.new()

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Audio capture needs a native viewport for MovieWriter")
		quit(1)
		return
	_run.call_deferred()

func _run() -> void:
	root.add_child(sfx)
	sfx.set_levels(0, 100, 0)
	for tick in 480:
		await process_frame
		match tick:
			# A short sequence of advancing cuts and a weighty finish.
			7, 28: sfx.play_swing(0.12, false)
			14: sfx.play_contact(0.55, "flesh", "slash", "ribs", false)
			35: sfx.play_contact(0.62, "plate", "slash", "shoulder", false)
			53: sfx.play("stab")
			59: sfx.play_contact(0.72, "flesh", "stab", "torso", false)
			78: sfx.play_swing(0.19, true)
			89: sfx.play_contact(0.99, "stone", "blunt", "torso", false)
			# A guard, two different parries, a bind and a broken shield.
			124, 161, 195: sfx.play_attack(Hit.SLASH, 0.4, 0.11)
			131: sfx.play_guard(0.84, 0.80)
			168: sfx.play_parry(false)
			202: sfx.play_parry(true)
			243: sfx.play("clash")
			254, 262, 270: sfx.play("clash_tap", -6.0, 0.07)
			287: sfx.play_attack(Hit.BASH, 0.75, 0.12)
			294: sfx.play("shield_crack")
			326: sfx.play_contact(0.90, "plate", "kick", "ribs", true)
			# The edge accent shares the contact tick, even in a fast chain.
			357, 373, 389: sfx.play_swing(0.115, false)
			364, 380, 396:
				sfx.play_contact(0.63, "plate", "slash", "torso", false)
				sfx.play_edge(E.ICE, false)
			406: sfx.play_swing(0.18, true)
			417:
				sfx.play_contact(1.0, "plate", "slash", "torso", false)
				sfx.play_edge(E.SHOCK, false)
			449: sfx.play("heavy_land", -8.0, 0.02, 0.87)
	sfx.free()
	print("Impact audition: 480 ticks, 60 fps")
	quit()
