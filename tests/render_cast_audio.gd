extends SceneTree

## Sixteen seconds of isolated vocals through the game's voice channel.
## Pass -- old to audition the previous routing, with its original gains.
const Voice := preload("res://src/audio/duel_voice.gd")
const Beat := Voice.Beat
const EVENTS := {
	6:   ["feral_troll", "call", "demon_roar"],
	204: ["iron_golem", "call", "demon_roar"],
	378: ["zero_mech", "call", "iron"],
	486: ["iron_guard", "second", "gate"],
	600: ["assassin", Beat.ATTACK, "exhale"],
	654: ["assassin", Beat.ATTACK, "exhale"],
	708: ["assassin", Beat.HURT, "effort"],
	749: ["assassin", Beat.HURT, "effort"],
	817: ["the_god_king", Beat.FALL, "hall_fall"],
}

var player := Voice.new()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var old := OS.get_cmdline_user_args().has("old")
	var actor := ""
	var enemy: Dictionary
	root.add_child(player)
	for frame in 960:
		await process_frame
		if not EVENTS.has(frame):
			continue
		var cue: Array = EVENTS[frame]
		if actor != cue[0]:
			actor = cue[0]
			enemy = EBEnemyCatalog.build_enemy(actor)
			player.assign(enemy, EBAssetRegistry.enemy_visual_profile(actor, enemy.archetype).model)
		if old:
			_legacy(enemy, cue[2])
		elif cue[1] is int:
			player.reaction(cue[1])
		elif cue[1] == "call":
			player.challenge()
		else:
			player.begin_scene(2, 2.38)
			player.advance(player._start, false)
		if not player.playing:
			push_error("Missing performance: %s" % actor)
			quit(1)
			return
	player.free()
	print("Voice audition: 960 ticks, %d cues, %s" % [EVENTS.size(), "old" if old else "new"])
	quit()

func _legacy(enemy: Dictionary, key: String) -> void:
	var pitch := 1.0 - 0.12 * float(enemy.get("weight", 0.0))
	if key == "demon_roar":
		player.stream = load("res://assets/audio/cc0/demon_roar.mp3")
		pitch *= 1.07 if enemy.id == "feral_troll" else 0.93
	else:
		player.stream = load("res://assets/audio/voices/%s.ogg" % key)
	player.volume_db = {
		"demon_roar": -10.5, "iron": -5.0, "gate": -3.0,
		"exhale": -11.5, "effort": -8.0, "hall_fall": -5.5,
	}[key]
	player.pitch_scale = 1.0 if key == "gate" else pitch
	player.play()
